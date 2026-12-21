#!/bin/sh
# Checks the GoReleaser output in ./dist against upstream.env and overrides.txt:
#   - the archives and SHA256SUMS have the published names and checksums, each archive holds the binary
#     prometheus-libvirt-exporter (at its root, mode 0755), LICENSE and README.md;
#   - every linux binary (from `go version -m`): built with go<GO_VERSION>, static (CGO_ENABLED=0), -trimpath, the
#     release version string in it, every module of overrides.txt at its version or newer;
#   - one binary that runs on this machine (default: the dist binary of `go env GOOS GOARCH`, or the argument):
#     `--version` shows the release version and Go version, `--help` lists --web.config.file, and a run with a web
#     config (TLS + basic auth of exporter-toolkit) answers 401 without and 200 with the test credentials over HTTPS.
# Needs go, openssl, curl. Usage: ./test-dist.sh [binary to run]
set -eu
export LC_ALL=C
cd "$(dirname "$0")"
# shellcheck source=upstream.env
. ./upstream.env
version=$(./release-tag.sh | cut -c2-)
name=prometheus-libvirt-exporter
arches='amd64 arm64'
fail() { echo "FAIL: $*" >&2; exit 1; }

# archives and checksums
(cd dist && { sha256sum -c SHA256SUMS 2>/dev/null || shasum -a 256 -c SHA256SUMS; }) >/dev/null ||
  fail "dist/SHA256SUMS does not match the archives"
for arch in $arches; do
  a="${name}_${version}_linux_$arch.tar.gz"
  grep -qF "  $a" dist/SHA256SUMS || fail "$a is not in dist/SHA256SUMS"
  listing=$(tar -tvzf "dist/$a")
  test "$(printf '%s\n' "$listing" | awk '{ print $NF }' | sort | tr '\n' ' ')" = "LICENSE README.md $name " ||
    fail "$a holds: $(printf '%s\n' "$listing" | awk '{ print $NF }' | tr '\n' ' ')"
  printf '%s\n' "$listing" | grep -qE "^-rwxr-xr-x .* $name\$" || fail "$a: $name is not mode 0755"
done
echo "ok: archives ${name}_${version}_linux_{$(echo "$arches" | tr ' ' ,)}.tar.gz and SHA256SUMS"

# build info of every linux binary
overrides=$(./apply-overrides.sh --list)
n=0
for b in dist/*_linux_*/"$name"; do
  [ -f "$b" ] || fail "no linux binaries in dist/"
  info=$(go version -m "$b")
  printf '%s\n' "$info" | head -n 1 | grep -qE ": go$GO_VERSION\$" || fail "$b: $(printf '%s\n' "$info" | head -n 1)"
  for want in 'CGO_ENABLED=0' '-trimpath=true' 'GOOS=linux'; do
    printf '%s\n' "$info" | grep -qE "^[[:space:]]+build[[:space:]]+$want\$" || fail "$b: no build $want"
  done
  # -trimpath keeps the ldflags out of the build info: look for the version string (-X main.version) itself
  grep -aqF "$version" "$b" || fail "$b: no version string $version"
  [ -z "$overrides" ] || printf '%s\n' "$overrides" | while read -r mod want; do
    got=$(printf '%s\n' "$info" | awk -v m="$mod" '$1 == "dep" && $2 == m { print $3 }')
    [ -n "$got" ] && [ "$(printf '%s\n%s\n' "$want" "$got" | sort -V | head -n 1)" = "$want" ] ||
      fail "$b: $mod is '${got:-missing}', expected $want or newer"
  done
  n=$((n + 1))
done
[ "$n" = "$(echo "$arches" | wc -w | tr -d ' ')" ] || fail "$n linux binaries in dist/, expected one per arch ($arches)"
echo "ok: $n binaries built with go$GO_VERSION, static, trimmed, version $version, overrides in place"

# run one binary
bin=${1:-}
if [ -z "$bin" ]; then
  for b in dist/*_"$(go env GOOS)"_"$(go env GOARCH)"*/"$name"; do bin=$b; done
fi
[ -n "$bin" ] && [ -x "$bin" ] || fail "no binary for $(go env GOOS)/$(go env GOARCH) in dist/: pass one to run"
out=$("$bin" --version 2>&1)
printf '%s\n' "$out" | grep -qF "version $version " || fail "--version: $out"
printf '%s\n' "$out" | grep -qE "go version:[[:space:]]+go$GO_VERSION\$" || fail "--version: $out"
"$bin" --help 2>&1 | grep -qF -- '--web.config.file=' || fail "--help does not list --web.config.file"
echo "ok: $bin --version ($version, go$GO_VERSION), --help lists --web.config.file"

tmp=$(mktemp -d)
pid=''
cleanup() {
  [ -z "$pid" ] || kill "$pid" 2>/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT INT TERM
port=${TEST_PORT:-19177}
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 1 -subj /CN=localhost \
  -addext subjectAltName=DNS:localhost -keyout "$tmp/key.pem" -out "$tmp/cert.pem" 2>/dev/null
# bcrypt hash of the throw-away test password below (not used anywhere else)
cat > "$tmp/web.yml" <<WEB
tls_server_config:
  cert_file: $tmp/cert.pem
  key_file: $tmp/key.pem
basic_auth_users:
  probe: \$2y\$05\$GJ.V8e19osxqDiX.NumXY.Nkb7iap2ZIQp7iFtoXhhlX7xczKVLJq
WEB
"$bin" --web.listen-address="127.0.0.1:$port" --web.config.file="$tmp/web.yml" \
  --libvirt.uri="$tmp/no-libvirt.sock" > "$tmp/log" 2>&1 &
pid=$!
code() { curl -s -o /dev/null -w '%{http_code}' --max-time 2 --cacert "$tmp/cert.pem" "$@" "https://localhost:$port/" || true; }
i=0
until [ "$(code)" = 401 ]; do
  i=$((i + 1))
  if [ "$i" -gt 50 ] || ! kill -0 "$pid" 2>/dev/null; then
    cat "$tmp/log" >&2
    fail "the exporter did not answer 401 over HTTPS on 127.0.0.1:$port"
  fi
  sleep 0.2
done
got=$(code -u probe:test-only-not-a-secret)
[ "$got" = 200 ] || { cat "$tmp/log" >&2; fail "with the test credentials: HTTP $got, expected 200"; }
got=$(code -u probe:wrong)
[ "$got" = 401 ] || fail "with a wrong password: HTTP $got, expected 401"
echo "ok: web config: HTTPS, 401 without / with wrong credentials, 200 with the right ones"
