**English** | [Українська](README.uk.md) | [Русский](README.ru.md)

# libvirt-exporter-rebuild

[![release](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/release.yml/badge.svg)](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/release.yml)
[![release scan](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/scan.yml/badge.svg)](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/scan.yml)
[![checks](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/checks.yml/badge.svg)](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/checks.yml)
[![upstream](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/upstream.yml/badge.svg)](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/upstream.yml)
[![license](https://img.shields.io/github/license/extoor/libvirt-exporter-rebuild)](LICENSE)

[prometheus-libvirt-exporter](https://github.com/inovex/prometheus-libvirt-exporter) (Prometheus metrics of libvirt
hosts and their VMs), built from the upstream release without known HIGH / CRITICAL vulnerabilities: release
binaries for linux/amd64 and linux/arm64, no container image.

## Why

The upstream release binary 2.7.0 has 8 HIGH findings (trivy): it is built with Go 1.27.4 (6 CVEs of the standard
library, fixed in 1.27.5) and uses `golang.org/x/net` v0.63.0 (2 CVEs, fixed in v0.64.0).

## What differs from upstream

| | upstream 2.7.0 | this build |
|---|---|---|
| Sources | tag v2.7.0 | the same commit, pinned in `upstream.env` |
| Go | 1.27.4 | `GO_VERSION` of `upstream.env` (1.27.5) |
| Dependencies | upstream `go.mod` | upstream `go.mod` with the overrides of [overrides.txt](overrides.txt) (`golang.org/x/net` v0.64.0) |
| Build | static, `netgo`, `-s -w`, version in ldflags | the same, plus `-trimpath` and the commit time as file time (reproducible) |
| Platforms | Linux, FreeBSD, macOS; several architectures; deb / rpm; images | Linux amd64 and arm64, archives only |
| Version (`--version`) | `2.7.0` | `2.7.0-sec` (`2.7.0-sec-r<n>` for later builds) |

Flags, metrics and the web configuration (`--web.config.file`: TLS, basic auth of the Prometheus exporter-toolkit)
are upstream's: see the [upstream README](https://github.com/inovex/prometheus-libvirt-exporter#readme).

## Downloads

Release `v<version>` (e.g. `v2.7.0-sec`) on the [releases page](https://github.com/extoor/libvirt-exporter-rebuild/releases):

```
https://github.com/extoor/libvirt-exporter-rebuild/releases/download/v2.7.0-sec/prometheus-libvirt-exporter_2.7.0-sec_linux_amd64.tar.gz
https://github.com/extoor/libvirt-exporter-rebuild/releases/download/v2.7.0-sec/prometheus-libvirt-exporter_2.7.0-sec_linux_arm64.tar.gz
https://github.com/extoor/libvirt-exporter-rebuild/releases/download/v2.7.0-sec/SHA256SUMS
```

Each archive holds, at its root: `prometheus-libvirt-exporter` (static binary, mode 0755), `LICENSE`, `README.md`.
`SHA256SUMS` has one `<sha256>  <archive>` line per archive. Check a download:

```sh
sha256sum -c --ignore-missing SHA256SUMS
gh attestation verify prometheus-libvirt-exporter_2.7.0-sec_linux_amd64.tar.gz -R extoor/libvirt-exporter-rebuild
```

## Usage (systemd)

```sh
tar -xzf prometheus-libvirt-exporter_2.7.0-sec_linux_amd64.tar.gz -C /tmp prometheus-libvirt-exporter
install -m 0755 /tmp/prometheus-libvirt-exporter /usr/local/bin/
```

An example unit, not running as root (libvirtd's read-only socket `/var/run/libvirt/libvirt-sock-ro` is open to
all users by default, `unix_sock_ro_perms = "0777"`); check it on your host:

```ini
# /etc/systemd/system/prometheus-libvirt-exporter.service
[Unit]
Description=Prometheus libvirt exporter
After=network-online.target libvirtd.service
Wants=network-online.target

[Service]
ExecStart=/usr/local/bin/prometheus-libvirt-exporter --web.listen-address=:9177 \
  --web.config.file=/etc/prometheus-libvirt-exporter/web.yml
DynamicUser=yes
NoNewPrivileges=yes
CapabilityBoundingSet=
RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6
MemoryMax=128M
TasksMax=64
Restart=on-failure

[Install]
WantedBy=multi-user.target
```

`web.yml` (TLS and basic auth; the password as a bcrypt hash, e.g. `htpasswd -nBC 12 prometheus`):

```yaml
tls_server_config:
  cert_file: /etc/prometheus-libvirt-exporter/tls.crt
  key_file: /etc/prometheus-libvirt-exporter/tls.key
basic_auth_users:
  prometheus: <bcrypt hash>
```

The files must be readable by the service user (with `DynamicUser=yes`: world-readable directory, or use
`LoadCredential=` / a fixed user and group).

## Versions

- release `<upstream-version>-sec` (git tag `v2.7.0-sec`), `<upstream-version>-sec-r<n>` for a rebuild of the same
  upstream version with changes here (Go patch release, overrides, build config); see [CHANGELOG.md](CHANGELOG.md);
- a release tag is created once and never moved.

## How it is built and checked

- `upstream.env` pins the release, its commit, the Go version and the revision; `fetch-upstream.sh` clones it into
  `./src`, checks the commit and stops when upstream's license, GoReleaser config or systemd unit changed (`LICENSE`
  and the copies in `upstream/`).
- `apply-overrides.sh` (GoReleaser `before.hooks`) runs `go get` for every line of `overrides.txt`, `go mod tidy`,
  `go mod verify` in `./src` and sets the Go `toolchain` there; it reports overrides upstream has caught up with.
- `.goreleaser.yaml` builds the binaries, archives and `SHA256SUMS`; publishing is done by the workflow after the
  checks.
- `test-dist.sh`: archive names and layout, checksums, build info of both binaries (Go version, static, `-trimpath`,
  release version, override versions), `--version`, `--help` lists `--web.config.file`, and a run with a web config:
  HTTPS answers 401 without and 200 with the test credentials.
- `release.yml`: on every pull request and push a snapshot build with `test-dist.sh`, `govulncheck` (module and
  binaries) and trivy over `dist/` (any HIGH / CRITICAL fails); on `main`, when the release tag does not exist yet,
  the release build with the same checks, provenance attestation, then the GitHub Release (notes from the CHANGELOG
  entry). Weekly: test only. Dependabot pull requests (actions) are merged when green, major updates are left for a
  person.
- `scan.yml`: daily trivy scan of the latest release's binaries (Security tab, red badge on a new CVE);
  `upstream.yml`: daily check for a new upstream release and a new Go patch release (red badge, then the bump is
  done by hand); `checks.yml`: gitleaks, shellcheck, actionlint, `goreleaser check`, CHANGELOG version.

Local build (needs Go and GoReleaser; Go older than `GO_VERSION` switches to it by itself):

```sh
./fetch-upstream.sh
RELEASE_VERSION=$(./release-tag.sh | cut -c2-) goreleaser release --snapshot --clean
./test-dist.sh <binary for this machine>   # on linux/amd64 without argument
```

New upstream release: read its notes, set `LIBVIRT_EXPORTER_VERSION`, `LIBVIRT_EXPORTER_COMMIT` and `REVISION=1` in
`upstream.env`, run `./fetch-upstream.sh` and `./apply-overrides.sh` (drop the overrides it reports as not needed),
add a CHANGELOG entry, push. New Go patch release: set `GO_VERSION`, raise `REVISION`, CHANGELOG entry, push.

## License

MIT ([LICENSE](LICENSE), upstream's license, shipped in every archive): prometheus-libvirt-exporter and the files of
this repository.
