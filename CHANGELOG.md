# Changelog

## 1.0.1

- Memory limit of the segment download (init container and update CronJob) raised from 64Mi to 256Mi: the page cache of the file being written counts against the limit, and the init container was OOM-killed on a fast download

## 1.0.0

Rewrite of the chart (see "Upgrading from 0.x" in the README).

- BRouter v1.7.10 from the new image `ghcr.io/joe-akeem/brouter`, built in this repository from the upstream sources (amd64, arm64, cosign-signed); upstream has no release images after v1.7.8
- Segments on a volume (`existingClaim`, NFS or a created PVC) instead of a download on every start; init container only fetches missing tiles, optional CronJob refreshes them (If-Modified-Since, atomic replace). `emptyDir` remains as fallback
- Shipped profiles and `lookups.dat` come from the image; own profiles are mounted file by file (`profiles.extra`, `profiles.existingConfigMap`) with a checksum rollout. Bundled `profiles2/` (v1.7.9) removed
- Profile uploads off by default; Ingress/HTTPRoute publish only `/brouter` (`Exact`); optional `customProfiles.*` with volume, exposure and cleanup job
- Hardened defaults (non-root uid 1000, read-only root filesystem, no capabilities, seccomp, no service account token), resources, `brouter.maxThreads` and `brouter.javaOpts` (was a fixed 128 MiB heap and one thread)
- Startup/readiness probes compute a route (`probeRoute`), liveness checks the port; `helm test` computes a route
- `values.schema.json`, PodDisruptionBudget, NetworkPolicy, corrected HTTPRoute defaults, pinned images (no `latest`)
- CI (lint on Helm 3/4, helm-unittest, kubeconform, shellcheck, kind install with a real segment) and OCI release to GHCR; GitHub Pages release removed

## 0.7.0

Last release published to GitHub Pages (`joeakeem/brouter` v1.7.9, profiles bundled in the chart).
