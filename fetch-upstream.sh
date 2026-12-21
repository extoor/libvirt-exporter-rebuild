#!/bin/sh
# Fetches the upstream sources of upstream.env into ./src (git-ignored), checks the pinned commit and that the upstream
# files this build depends on are still the ones it was made from: the license (./LICENSE, shipped in the archives),
# upstream's GoReleaser config (build flags, ldflags) and systemd unit (copies in upstream/).
# Usage: ./fetch-upstream.sh
set -eu
cd "$(dirname "$0")"
# shellcheck source=upstream.env
. ./upstream.env
case "$LIBVIRT_EXPORTER_VERSION" in *[!0-9.]* | '') echo "bad LIBVIRT_EXPORTER_VERSION '$LIBVIRT_EXPORTER_VERSION'" >&2; exit 1 ;; esac
case "$LIBVIRT_EXPORTER_COMMIT" in *[!0-9a-f]* | '') echo "bad LIBVIRT_EXPORTER_COMMIT '$LIBVIRT_EXPORTER_COMMIT'" >&2; exit 1 ;; esac
rm -rf src
git -c advice.detachedHead=false clone --quiet --depth 1 --branch "v$LIBVIRT_EXPORTER_VERSION" \
  https://github.com/inovex/prometheus-libvirt-exporter.git src
got=$(git -C src rev-parse HEAD)
if [ "$got" != "$LIBVIRT_EXPORTER_COMMIT" ]; then
  echo "tag v$LIBVIRT_EXPORTER_VERSION is commit $got, expected $LIBVIRT_EXPORTER_COMMIT (upstream.env)" >&2
  exit 1
fi
rc=0
# upstream file : the copy here
for pair in LICENSE:LICENSE .goreleaser.yml:upstream/.goreleaser.yml \
  contrib/prometheus-libvirt-exporter.service:upstream/prometheus-libvirt-exporter.service; do
  f=${pair%%:*} copy=${pair#*:}
  if ! cmp -s "src/$f" "$copy"; then
    echo "upstream $f of $LIBVIRT_EXPORTER_VERSION differs from $copy: compare, port the change into" >&2
    echo ".goreleaser.yaml / the README, then copy it: cp src/$f $copy" >&2
    diff -u "$copy" "src/$f" >&2 || true
    rc=1
  fi
done
[ "$rc" = 0 ] || exit 1
echo "upstream prometheus-libvirt-exporter $LIBVIRT_EXPORTER_VERSION ($LIBVIRT_EXPORTER_COMMIT) in ./src"
