#!/usr/bin/env bash
# Tests that scripts/build-site.sh stops before it writes a repository when it
# can't read what belongs in it, or when a package isn't fit to publish. gh, gpg
# and the packaging tools are stand-ins: no key, network or Linux needed.
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { echo "build-site.test.sh: FAIL: $*" >&2; exit 1; }

mkdir "$work/bin"
cat >"$work/bin/gpg" <<'GPG'
#!/bin/sh
echo fpr:::::::::0000000000000000000000000000000000000000:
GPG
cat >"$work/bin/gh" <<'GH'
#!/bin/sh
case "$1 $2" in
  'attestation trusted-root') echo '{}' ;;
  'release list') if [ "$CASE" = no-list ]; then exit 1; fi; echo v1.0.0 ;;
  'release view') echo tool.deb ;;
  'release download')
    while [ "$1" != --dir ]; do shift; done
    cd "$2" && echo package >tool.deb
    case $CASE in
      one-file) sha256sum tool.deb >SHA256SUMS ;;
      not-listed) sha256sum tool.deb | sed 's/tool/other/' >SHA256SUMS ;;
      changed) sha256sum tool.deb >SHA256SUMS && echo changed >tool.deb ;;
      no-checksum) ;;
      *) sha256sum tool.deb >tool.deb.sha256 ;;
    esac
    ;;
  'attestation verify')
    case "$*" in
      *'--repo tyldra/tool '*'--signer-workflow tyldra/tool/.github/workflows/release.yml --source-ref refs/tags/v1.0.0 '*) ;;
      *) exit 1 ;;
    esac
    if [ "$CASE" = not-attested ]; then exit 1; fi
    ;;
esac
GH
cat >"$work/bin/dpkg-deb" <<'DEB'
#!/bin/sh
case $3 in
  Maintainer) if [ "$CASE" = other-maintainer ]; then echo Someone; else echo 'Tyldra <tyldra@example.invalid>'; fi ;;
  *) echo tool ;;
esac
DEB
# The first step after the packages: reaching it means they were accepted.
cat >"$work/bin/apt-ftparchive" <<'APT'
#!/bin/sh
touch "$REACHED"
exit 1
APT
chmod +x "$work"/bin/*
touch "$work/key"
echo '[{ "repository": "tyldra/tool" }]' >"$work/sources.json"
echo 'not JSON' >"$work/broken.json"

# accepts <case> [sources]
accepts() {
  rm -f "$work/reached"
  if CASE=$1 SOURCES="$work/${2:-sources}.json" REACHED="$work/reached" APK_KEY="$work/key" \
    PATH="$work/bin:$PATH" "$root/scripts/build-site.sh" "$work/site" >"$work/log" 2>&1; then
    fail "the stand-in for apt-ftparchive should have ended the build"
  fi
  [ -e "$work/reached" ]
}

accepts good || fail "a good release is refused: $(cat "$work/log")"
accepts one-file || fail "a release with one SHA256SUMS is refused: $(cat "$work/log")"
if accepts not-listed; then fail "it takes a package SHA256SUMS doesn't list"; fi
if accepts changed; then fail "it takes a package that doesn't match SHA256SUMS"; fi
if accepts no-checksum; then fail "it takes a package without a checksum"; fi
if accepts no-list; then fail "it builds a site without a tool whose releases it couldn't list"; fi
if accepts good broken; then fail "it builds a site from a sources file it couldn't read"; fi
if accepts not-attested; then fail "it takes a package without an attestation"; fi
if accepts other-maintainer; then fail "it takes a package that doesn't name Tyldra"; fi
echo "build-site.test.sh: nothing is built from sources or packages that fail a check"
