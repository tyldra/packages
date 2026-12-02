#!/bin/sh
# test-site.sh runs this in a container after installing tyldra-test-cli
# (scripts/fixtures.sh) from the repository: an older version must update to
# the newest the way the system updates, then remove cleanly. A pacman
# repository holds only the newest version, so there is nothing to update from.
set -eu
fail() { echo "tests/tyldra-test-cli.sh: FAIL: $*" >&2; exit 1; }
version() { tyldra-test-cli; }
[ "$(version)" = 1.1.0 ] || fail "installed $(version), not the newest, 1.1.0"
case $KIND in
  deb)
    apt-get install -y -qq --allow-downgrades tyldra-test-cli=1.0.0-1 >/dev/null
    [ "$(version)" = 1.0.0 ] || fail "1.0.0 didn't install"
    apt-get install -y -qq --only-upgrade tyldra-test-cli >/dev/null
    ;;
  rpm)
    dnf downgrade -y -q tyldra-test-cli-1.0.0 >/dev/null 2>&1
    [ "$(version)" = 1.0.0 ] || fail "1.0.0 didn't install"
    dnf upgrade -y -q tyldra-test-cli >/dev/null 2>&1
    ;;
  apk)
    apk add -q tyldra-test-cli=1.0.0-r1
    [ "$(version)" = 1.0.0 ] || fail "1.0.0 didn't install"
    apk add -q --upgrade tyldra-test-cli
    ;;
esac
[ "$(version)" = 1.1.0 ] || fail "didn't update to 1.1.0"
case $KIND in
  deb) apt-get remove -y -qq tyldra-test-cli >/dev/null ;;
  rpm) dnf remove -y -q tyldra-test-cli >/dev/null 2>&1 ;;
  apk) apk del -q tyldra-test-cli ;;
  pacman) pacman -Rns --noconfirm tyldra-test-cli >/dev/null ;;
esac
if command -v tyldra-test-cli >/dev/null; then fail "still there after removing it"; fi
echo "tests/tyldra-test-cli.sh: installs, updates and is removed"
