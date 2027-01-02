#!/bin/sh
# test-site.sh runs this in a container after installing markyn from the
# repository: markyn --uninstall --yes, which opens no window, must remove the
# package, the repository and its key. Markyn comes as .deb and .rpm only, and
# its releases test the app itself.
set -eu
fail() { echo "tests/markyn.sh: FAIL: $*" >&2; exit 1; }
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
    *) fail "markyn has no $KIND package" ;;
  esac
}
repository there
markyn --uninstall --yes
if [ -e /usr/bin/markyn ]; then fail "uninstall left the program"; fi
repository gone
echo "tests/markyn.sh: markyn --uninstall removes the package and the repository"
