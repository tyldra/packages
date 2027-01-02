#!/bin/sh
# test-site.sh runs this in a container after installing keynook from the
# repository: keynook uninstall must remove the package, the repository and its
# key. Keynook's releases test its updates. The containers have no Secret
# Service, so it reports that it couldn't reach the keys; there are none.
set -eu
fail() { echo "tests/keynook.sh: FAIL: $*" >&2; exit 1; }
# check there|gone <what> <command that succeeds when it is there>
check() {
  want=$1 what=$2
  shift 2
  if "$@" >/dev/null 2>&1; then is=there; else is=gone; fi
  [ "$is" = "$want" ] || fail "$what is $is, not $want"
}
# Asked before the uninstall too: a wrong path or a failing query would
# otherwise look like something that was removed.
repository() {
  case $KIND in
    deb)
      check "$1" "the repository" test -e /etc/apt/sources.list.d/tyldra.sources
      check "$1" "its key" test -e /etc/apt/keyrings/tyldra.asc
      ;;
    rpm)
      check "$1" "the repository" test -e /etc/yum.repos.d/tyldra.repo
      check "$1" "the key in the RPM database" \
        sh -c "rpm --query gpg-pubkey --queryformat '%{SUMMARY}\n' | grep Tyldra"
      ;;
    apk)
      check "$1" "its key" test -e /etc/apk/keys/tyldra.rsa.pub
      # It removes the line people add, with the live site's address.
      case $BASE in
        https://tyldra.github.io/*) check "$1" "the repository" grep -F tyldra.github.io /etc/apk/repositories ;;
      esac
      ;;
    pacman)
      check "$1" "the repository's database" test -e /var/lib/pacman/sync/tyldra.db
      check "$1" "the repository in pacman.conf" grep -xF '[tyldra]' /etc/pacman.conf
      # The program knows the real key only, so a throwaway one stays.
      case $BASE in
        https://tyldra.github.io/*) check "$1" "its key" pacman-key --list-keys F550290DB0509814E00CA76DA6A710A98814BB40 ;;
      esac
      ;;
  esac
}
keynook --version >/dev/null || fail "keynook doesn't run"
repository there
keynook uninstall --yes
# Not command -v: the shell remembers where it found keynook.
if [ -e /usr/bin/keynook ]; then fail "uninstall left the program"; fi
repository gone
echo "tests/keynook.sh: keynook uninstall removes the package and the repository"
