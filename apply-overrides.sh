#!/bin/sh
# Applies overrides.txt to the upstream module in ./src (fetch-upstream.sh): `go get module@version` for every line in
# one call, then `go mod tidy` and `go mod verify`; sets the `toolchain` of src/go.mod to GO_VERSION of upstream.env,
# so a local Go older than that switches to it (GOTOOLCHAIN=auto). Run by GoReleaser (before.hooks), works by hand
# too, and can run again (nothing changes the second time).
# Usage: ./apply-overrides.sh          apply
#        ./apply-overrides.sh --list   print the checked `module version` lines only (test-dist.sh)
set -eu
export LC_ALL=C
cd "$(dirname "$0")"

# overrides.txt without comments and blank lines; stops on a line that is not `module vX.Y.Z[...]`
list() {
  sed -e 's/#.*//' overrides.txt | awk '
    NF == 0 { next }
    NF != 2 || $1 !~ /^[A-Za-z0-9._~\/-]+$/ || $2 !~ /^v[0-9]+\.[0-9]+\.[0-9]+[A-Za-z0-9.+-]*$/ {
      print "overrides.txt line " NR ": expected `module vX.Y.Z`, got: " $0 > "/dev/stderr"; bad = 1; next
    }
    { print $1, $2 }
    END { exit bad }'
}

if [ "${1-}" = --list ]; then
  list
  exit 0
fi

# shellcheck source=upstream.env
. ./upstream.env
case "$GO_VERSION" in *[!0-9.]* | '') echo "bad GO_VERSION '$GO_VERSION'" >&2; exit 1 ;; esac
[ -f src/go.mod ] || { echo "no src/go.mod: run ./fetch-upstream.sh first" >&2; exit 1; }
overrides=$(list)

go -C src mod edit -toolchain="go$GO_VERSION"
if [ -n "$overrides" ]; then
  set -f # one word per module@version, checked by list()
  # shellcheck disable=SC2046
  go -C src get $(printf '%s\n' "$overrides" | tr ' ' '@')
  set +f
fi
go -C src mod tidy
go -C src mod verify >/dev/null

# every module at least at its override version (tidy may have raised it further); compared with upstream's own
# go.mod of the checked-out commit, so a second run reports the same
[ -z "$overrides" ] || printf '%s\n' "$overrides" | while read -r mod want; do
  was=$(git -C src show HEAD:go.mod | awk -v m="$mod" '$1 == m { print $2 } $1 == "require" && $2 == m { print $3 }')
  now=$(go -C src list -m -f '{{.Version}}' "$mod")
  if [ "$(printf '%s\n%s\n' "$want" "$now" | sort -V | head -n 1)" != "$want" ]; then
    echo "$mod is $now after go get, expected $want or newer" >&2
    exit 1
  fi
  note=''
  [ "$(printf '%s\n%s\n' "$want" "$was" | sort -V | head -n 1)" != "$want" ] || note=' (upstream has it already: drop the line)'
  echo "override $mod: ${was:-not in upstream go.mod} -> $now$note"
done
echo "src/go.mod: toolchain go$GO_VERSION, $(printf '%s\n' "$overrides" | grep -c . || true) override(s) applied"
