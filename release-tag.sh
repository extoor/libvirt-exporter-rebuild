#!/bin/sh
# Prints the release git tag of upstream.env: v<LIBVIRT_EXPORTER_VERSION>-sec, or -sec-r<REVISION> from REVISION 2 on.
# The release version (archive names, --version) is the tag without the leading v.
# Usage: ./release-tag.sh
set -eu
cd "$(dirname "$0")"
# shellcheck source=upstream.env
. ./upstream.env
case "$LIBVIRT_EXPORTER_VERSION" in *[!0-9.]* | '') echo "bad LIBVIRT_EXPORTER_VERSION '$LIBVIRT_EXPORTER_VERSION'" >&2; exit 1 ;; esac
case "$REVISION" in *[!0-9]* | '' | 0*) echo "bad REVISION '$REVISION'" >&2; exit 1 ;; esac
tag="v$LIBVIRT_EXPORTER_VERSION-sec"
[ "$REVISION" = 1 ] || tag="$tag-r$REVISION"
echo "$tag"
