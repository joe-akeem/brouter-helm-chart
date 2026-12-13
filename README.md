# BRouter Helm chart

A Helm chart for [BRouter](https://github.com/abrensch/brouter), the configurable OSM-based routing engine (bicycle, MTB, hiking, ...), plus the container image it runs.

- Routing segments (`.rd5`) are downloaded from [brouter.de](https://brouter.de/brouter/segments4/) (or your own mirror) onto a volume and **kept up to date by a CronJob**; BRouter mounts them read-only
- The profiles shipped with BRouter come from the image and always match its `lookups.dat`; your own profiles are added file by file
- Profile uploads (unauthenticated in BRouter) are **off by default**; Ingress/HTTPRoute only publish the routing endpoint
- Hardened by default: non-root (uid 1000), read-only root filesystem, no capabilities, seccomp `RuntimeDefault`, no service account token
- Startup/readiness probes compute a real route, so a pod only gets traffic once segments and profiles work
- Optional Ingress, Gateway API `HTTPRoute`, HPA, PodDisruptionBudget, NetworkPolicy
- Unit tests (helm-unittest), kubeconform, `helm test` that computes a route, and a CI that installs the chart in kind with a real segment
- Published as a cosign-signed OCI artifact, no Helm repository needed

| Chart | BRouter | Image | Kubernetes |
|---|---|---|---|
| 1.0.0 | v1.7.10 | `ghcr.io/joe-akeem/brouter:v1.7.10` | >= 1.27 |

## Install

```sh
helm install brouter oci://ghcr.io/joe-akeem/charts/brouter --version 1.0.0
kubectl port-forward svc/brouter 17777:17777
curl "http://localhost:17777/brouter?lonlats=8.5310,47.3660%7C8.5390,47.3700&profile=trekking&format=geojson"
```

With the defaults, every pod downloads the tile `E5_N45` (5–10° E, 45–50° N: most of Switzerland, the western Alps) into an `emptyDir` on start. For anything beyond a test, use a volume (next section).

## Routing segments

BRouter needs the segment files covering your routing area: 5×5° tiles named after their south-west corner, e.g. `E5_N45` covers 5–10° E, 45–50° N. List them in `segments.tiles` and keep `probeRoute` inside them, with both points on a routable way (a point next to a railway or river yields `400 no track found`, and the pod never becomes ready).

```yaml
segments:
  tiles: [E5_N45, E10_N45]          # all of Switzerland
  volume:
    create:
      enabled: true                 # or existingClaim: my-pvc, or nfs: {server: ..., path: ...}
      size: 2Gi
  update:
    enabled: true                   # weekly refresh, Mondays 03:17
    timeZone: Europe/Zurich
```

- **Init container** (`segments.download.enabled`, default on): downloads tiles that are missing on the volume, so the first start on an empty volume works. Existing tiles are not touched, pod restarts download nothing.
- **CronJob** (`segments.update.enabled`): refreshes all tiles. Requests send `If-Modified-Since`, so unchanged files are not transferred. A new file is downloaded next to the old one, checked (`segments.minBytes`) and renamed into place. BRouter opens the segment files per request, so running pods use the new data without a restart.
- **Volume:** one of `existingClaim`, `nfs` or `create` (PVC kept on uninstall). The download runs as uid 1000; the chart sets `fsGroup: 1000`, but on NFS the exported directory itself must be writable for uid 1000. BRouter pods mount it read-only. For several replicas on different nodes use `ReadWriteMany` (or NFS).
- **Without a volume**, an `emptyDir` is used and the CronJob is not available.
- **Own segment pipeline:** write the files into the same volume and set `segments.update.enabled: false` (and `segments.download.enabled: false` once the volume is filled). Self-built segments with a custom lookup table also need that `lookups.dat` (see below).
- The download runs in `curlimages/curl` (`segments.image`); `segments.baseUrl` points to any server with the same layout.

## Profiles

The profiles shipped with BRouter (`trekking`, `fastbike`, `mtb`, `hiking-mountain`, ...) and `lookups.dat` come from the image. Add your own with `profiles.extra` (file name → content):

```yaml
profiles:
  extra:
    my-mtb.brf: |
      ---context:global
      ...
```

or from an existing ConfigMap (`profiles.existingConfigMap` plus the keys in `profiles.existingConfigMapKeys`). Each file is mounted into `/profiles2` on its own, next to the shipped ones; use it as `profile=my-mtb`. A file named like a shipped one replaces it, which is how you bring a different `lookups.dat`. Pods are restarted when the profiles change.

Profiles written for an older `lookups.dat` may reference tags or values that are no longer primary; check them after every BRouter update (the startup probe only tests `probeRoute.profile`).

## Profile uploads (off by default)

BRouter's `POST /brouter/profile` (used by [brouter-web](https://github.com/nrenner/brouter-web)) stores a profile and returns an id for `profile=custom_<id>`. It has no authentication, never deletes uploads and lets anyone overwrite an upload by its id. The chart therefore:

- publishes only `/brouter` (`pathType: Exact`) through the Ingress/HTTPRoute, so `/brouter/profile` and `/brouter/suspects` stay cluster-internal;
- has no writable profile directory by default, so uploads fail even inside the cluster.

`customProfiles.enabled: true` mounts a writable directory at `/profiles2/customprofiles` (`existingClaim`, otherwise an `emptyDir` that only works with one replica). `customProfiles.expose: true` also publishes `/brouter/profile`, `customProfiles.cleanup` deletes old uploads.

## Sizing

`brouter.maxThreads` (default 4) requests run in parallel, further requests wait. The heap follows the memory limit (`-XX:MaxRAMPercentage=75`). Measured in kind with `E5_N45`: three long routes across Switzerland in parallel (Geneva–St. Moritz with `mtb` and `trekking`, Bern–Lugano with `fastbike`) peaked at about 560 MiB with a 768 MiB limit, the longest took 39 s. The default (512 MiB request, 1 GiB limit) leaves room for four such requests. `-DmaxRunningTime` (seconds, in `brouter.javaOpts`, default 60) cuts off slower requests.

Segment files are large (`E5_N45` about 250 MB, `E10_N45` about 200 MB, December 2026); a refresh briefly needs space for one extra tile.

## Exposing the service

```yaml
ingress:
  enabled: true
  className: traefik
  hosts:
    - host: brouter.example.com
      paths:
        - path: /brouter
          pathType: Exact
```

Or `httpRoute.enabled: true` with your `parentRefs` and `hostnames`.

## Image

BRouter has not published release images since v1.7.8, so this repository builds `ghcr.io/joe-akeem/brouter` from the sources of a release tag ([`image/Dockerfile`](image/Dockerfile), amd64 and arm64, signed with cosign). It follows the upstream `Dockerfile` on `master`: Temurin 17 JRE, user `brouter` (uid/gid 1000), profiles in `/profiles2`, and a `server.sh` that reads `JAVA_OPTS`, `MAXTHREADS` and `PORT` from the environment. The chart will switch back to `ghcr.io/abrensch/brouter` once upstream publishes release images again.

## Verifying signatures

```sh
cosign verify ghcr.io/joe-akeem/charts/brouter:1.0.0 \
  --certificate-identity-regexp '^https://github.com/joe-akeem/brouter-helm-chart/' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
cosign verify ghcr.io/joe-akeem/brouter:v1.7.10 \
  --certificate-identity-regexp '^https://github.com/joe-akeem/brouter-helm-chart/' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

## Upgrading from 0.x

Chart 1.0.0 is a rewrite:
- The chart lives in `charts/brouter` and is published as an OCI artifact instead of a GitHub Pages repository.
- Image `ghcr.io/joe-akeem/brouter` (was `joeakeem/brouter` on Docker Hub), BRouter v1.7.10 (was v1.7.9).
- The chart no longer bundles profiles and no longer replaces `/profiles2`: the shipped profiles and `lookups.dat` come from the image. `profiles2.existingConfigMap` becomes `profiles.existingConfigMap` plus `profiles.existingConfigMapKeys` (do not include an old `lookups.dat`).
- Segments: `initContainers` with `wget` is replaced by `segments.*`. `volumes`/`volumeMounts`/`initContainers` are now empty escape hatches.
- Uploads are off; the old `emptyDir` at `/profiles2/customprofiles` is gone (`customProfiles.*`).
- Hardened security context, resources and JVM options by default; `strategy` is empty (no `maxSurge: 0` needed with a volume).

## Development

```sh
helm plugin install https://github.com/helm-unittest/helm-unittest --verify=false   # needs Helm 4
helm unittest charts/brouter
helm lint charts/brouter -f charts/brouter/ci/full-values.yaml
helm template t charts/brouter -f charts/brouter/ci/full-values.yaml
shellcheck --shell=sh charts/brouter/files/sync-segments.sh image/server.sh
docker build -t brouter-ci:ci image
```

CI (`.github/workflows/ci.yaml`) lints and renders on Helm 3 and Helm 4, runs the unit tests, validates the manifests with kubeconform and shellcheck, builds the image and installs the chart in kind with the real `E5_N45` segment (fetched from brouter.de once a week and served from the runner): `emptyDir` with download on start, a PVC with the update CronJob (expects "unchanged") and an extra profile from a ConfigMap, a blocked upload, and uploads enabled. `helm test` computes a route each time. NFS, Ingress and HTTPRoute are covered by unit tests and schema validation only.

### Releasing

- **Image:** bump `BROUTER_VERSION` and `BROUTER_COMMIT` in `image/Dockerfile` and merge. The `Image` workflow pushes `<version>` and `<version>-<commit>`. New packages on GHCR are private until made public.
- **Chart:** bump `version` (and `appVersion` to the new image tag) in `charts/brouter/Chart.yaml`, update `CHANGELOG.md`, merge, then push the tag `v<version>`. The `Release` workflow checks the tag, runs lint and unit tests, pushes `oci://ghcr.io/<owner>/charts/brouter`, signs it and creates a GitHub release.

Renovate proposes new BRouter tags and image versions (`renovate.json`), Dependabot updates GitHub Actions.

## License

The chart and the image build files are licensed under the Apache License 2.0 (see [LICENSE](LICENSE)). BRouter is licensed under the MIT License; `image/server.sh` is taken from BRouter.
