# Changelog

One entry per release (`<upstream-version>-sec[-r<n>]`, git tag with a leading `v`, see upstream.env); the top one
must match upstream.env (checked by the checks workflow). The entry of a release is its GitHub Release notes.

## 2.7.0-sec

2026-12-21

- First build: prometheus-libvirt-exporter 2.7.0 (inovex/prometheus-libvirt-exporter, commit 5e2f586) with Go 1.27.5
  and `golang.org/x/net` v0.64.0 (upstream: v0.63.0), static (CGO off, `netgo`), `-trimpath`, ldflags as upstream.
  Upstream release binary 2.7.0: 8 HIGH by trivy (6 Go standard library 1.27.4, 2 `golang.org/x/net` v0.63.0);
  this build: none.
- Release binaries only, linux/amd64 and linux/arm64: `prometheus-libvirt-exporter_<version>_linux_<arch>.tar.gz`
  (binary at the archive root, LICENSE, README.md), `SHA256SUMS`, build provenance attestation. No packages, no
  container image.
