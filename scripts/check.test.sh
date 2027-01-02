#!/usr/bin/env bash
# Tests that scripts/check.sh fails when any part of the site stage fails, not
# only the last one. The scripts and tools the stage calls are stand-ins, so it
# builds nothing and needs no Docker.
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { echo "check.test.sh: FAIL: $*" >&2; exit 1; }

mkdir -p "$work/repo/scripts" "$work/bin"
cp "$root/scripts/check.sh" "$work/repo/scripts/"
for tool in nfpm gh jq gpg gpgconf openssl dpkg-deb apt-ftparchive createrepo_c rpm rpmsign repo-add bsdtar docker python3 sleep; do
  printf '#!/bin/sh\nexit 0\n' >"$work/bin/$tool"
done
# Stands in for build-site.sh, test-site.sh and fixtures.sh.
cat >"$work/stand-in" <<'SCRIPT'
#!/bin/sh
name=$(basename "$0")
# shellcheck disable=SC2254 # FAILS is a pattern.
case "$name $*" in $FAILS) echo "stand-in fails: $name $*"; exit 1 ;; esac
if [ "$name" = build-site.sh ]; then
  mkdir -p "$1/apt/dists/stable" "$1/rpm/x86_64/repodata" "$1/pacman/x86_64"
  touch "$1/apt/dists/stable/InRelease" "$1/rpm/x86_64/repodata/repomd.xml" "$1/pacman/x86_64/tyldra.db"
  touch "$1/tyldra.sources" "$1/tyldra.repo" "$1/tyldra.conf"
fi
SCRIPT
for script in build-site test-site fixtures; do cp "$work/stand-in" "$work/repo/scripts/$script.sh"; done
chmod +x "$work"/bin/* "$work"/repo/scripts/*

site_passes() { FAILS=$1 PATH="$work/bin:$PATH" "$work/repo/scripts/check.sh" --all site >"$work/log" 2>&1; }

site_passes nothing || fail "the stage fails though nothing in it does: $(cat "$work/log")"
for part in 'fixtures.sh *' 'build-site.sh *:8000' 'build-site.sh *:8001' \
  'test-site.sh *:8000' 'test-site.sh *:8001' 'test-site.sh *:8002'; do
  if site_passes "$part"; then fail "the stage passes though $part fails"; fi
  grep -q '^stand-in fails: ' "$work/log" || fail "the stage failed before $part: $(cat "$work/log")"
done
echo "check.test.sh: the site stage fails when any part of it does"
