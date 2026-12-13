# CLAUDE.md

Guidance for Claude Code in this repository.

## What this is

A Helm chart for [BRouter](https://github.com/abrensch/brouter) (`charts/brouter`) and the build of its container image (`image/`). Released as OCI artifacts to GHCR: chart `ghcr.io/joe-akeem/charts/brouter`, image `ghcr.io/joe-akeem/brouter`. See `README.md` for the user-facing documentation.

## Commands

```sh
helm lint charts/brouter -f charts/brouter/ci/full-values.yaml
helm unittest charts/brouter                    # helm-unittest plugin, Helm 4
helm template t charts/brouter -f charts/brouter/ci/full-values.yaml
shellcheck --shell=sh charts/brouter/files/sync-segments.sh image/server.sh
docker build -t brouter-ci:ci image
```

## Layout and design

- `image/Dockerfile`: builds the jar from the upstream tag `BROUTER_VERSION` (checked against `BROUTER_COMMIT`), runtime on Temurin 17 JRE as uid 1000. `image/server.sh` is upstream's `master` version (reads `JAVA_OPTS`, `MAXTHREADS`, `PORT`); the v1.7.10 script hard-codes them.
- `charts/brouter/files/sync-segments.sh`: segment download (modes `missing` for the init container, `update` for the CronJob). Runs in `curlimages/curl` under BusyBox `sh`: keep it POSIX, no `hostname`, no bashisms.
- Profiles from the image stay in `/profiles2`; extra profiles are mounted with `subPath` per file. Never mount a volume over `/profiles2`.
- BRouter resolves uploaded profiles to `<PROFILESPATH>/<CUSTOMPROFILESPATH>` for upload and routing, whether the latter is absolute or relative; the chart mounts `/profiles2/customprofiles` only with `customProfiles.enabled`.
- BRouter has no health endpoint: startup/readiness use `probeRoute` (a real route), liveness TCP.
- Ingress/HTTPRoute publish only `/brouter` (`Exact`) unless `customProfiles.expose`.

## Rules

- Pin every image and tool version; no `latest`.
- Every behaviour change gets a unit test in `charts/brouter/tests/` and a CHANGELOG entry; bump the chart version.
- A BRouter update needs `BROUTER_VERSION` + `BROUTER_COMMIT` (image), then `appVersion`, and a check that custom profiles still load with the new `lookups.dat`.
