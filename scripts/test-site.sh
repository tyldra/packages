#!/bin/sh
# Tests the site at <base-url> the way someone following its install steps
# uses it, in fresh Ubuntu, Debian, Fedora, Alpine and Arch containers. Needs
# Docker; the containers share the host's network, so a site served on
# 127.0.0.1 works. Arch runs as x86_64, the only one it has.
#
#   ./scripts/test-site.sh <base-url> [image...]
#
# In each container it adds the repository as the install steps do, checks
# that the package manager accepts its signatures, then installs every
# package the repository has for the architecture and removes it: with
# tests/<package>.sh when there is one (a tool's runs its own uninstall and
# checks that the package, the repository's files and its key are gone; the
# repository is added again before the next package), else with the package
# manager. EXPECT names packages that must be there. It is
# plain sh because Alpine has no bash.
set -eu

if [ "${1:-}" = --inside ]; then
  kind=$2 base=$3
  fail() { echo "test-site: FAIL: $*" >&2; exit 1; }
  ok() { echo "test-site: ok: $*"; }
  export CI=true
  case $kind in
    deb)
      export DEBIAN_FRONTEND=noninteractive
      apt-get update -qq >/dev/null
      apt-get install -y -qq curl ca-certificates >/dev/null 2>&1
      add_repository() {
        install -d -m 0755 /etc/apt/keyrings
        curl -fsSL "$base/tyldra.asc" >/etc/apt/keyrings/tyldra.asc
        curl -fsSL "$base/tyldra.sources" >/etc/apt/sources.list.d/tyldra.sources
      }
      refresh() { apt-get update -qq >/dev/null; }
      add_repository
      # apt-get update only warns about a repository it can't verify, so any
      # warning or error fails the test.
      log=$(apt-get update 2>&1) || fail "apt-get update: $log"
      if echo "$log" | grep -E '^(W|E|Err):'; then fail "apt-get update didn't accept the repository"; fi
      # The site's package lists, which APT may keep compressed. The format's
      # $(...) is apt's, not the shell's.
      # shellcheck disable=SC2016
      names=$(
        apt-get indextargets --format '$(REPO_URI) $(FILENAME)' 'Identifier: Packages' |
          awk -v repo="$base/apt/" '$1 == repo { print $2 }' |
          while read -r list; do if [ -e "$list" ]; then /usr/lib/apt/apt-helper cat-file "$list"; fi; done |
          sed -n 's/^Package: //p' | sort -u
      )
      add() { apt-get install -y -qq "$1" >/dev/null 2>&1; }
      remove() { apt-get remove -y -qq "$1" >/dev/null; }
      installed() { dpkg-query --show --showformat '${Status}' "$1" 2>/dev/null | grep -q 'ok installed'; }
      ;;
    rpm)
      add_repository() { curl -fsSLo /etc/yum.repos.d/tyldra.repo "$base/tyldra.repo"; }
      refresh() { dnf makecache -y -q --repo tyldra >/dev/null 2>&1; }
      add_repository
      # repo_gpgcheck: DNF checks the index's signature, importing the key. By
      # itself dnf only skips a repository it can't verify, and succeeds.
      log=$(dnf makecache -y --repo tyldra --setopt=tyldra.skip_if_unavailable=False 2>&1) ||
        fail "dnf makecache didn't accept the repository: $log"
      names=$(dnf repoquery -q --repo tyldra --queryformat '%{name}\n' 2>/dev/null | sort -u)
      add() { dnf install -y -q "$1" >/dev/null 2>&1; }
      remove() { dnf remove -y -q "$1" >/dev/null 2>&1; }
      installed() { rpm --query --quiet "$1"; }
      ;;
    apk)
      add_repository() {
        wget -qO /etc/apk/keys/tyldra.rsa.pub "$base/tyldra.rsa.pub"
        grep -qxF "$base/apk" /etc/apk/repositories || echo "$base/apk" >>/etc/apk/repositories
      }
      refresh() { apk update -q; }
      add_repository
      log=$(apk update 2>&1) || fail "apk update didn't accept the repository: $log"
      if echo "$log" | grep -E 'WARNING|ERROR|UNTRUSTED'; then fail "apk update didn't accept the repository"; fi
      names=$(wget -qO - "$base/apk/$(apk --print-arch)/APKINDEX.tar.gz" | tar -xzO APKINDEX 2>/dev/null | sed -n 's/^P://p' | sort -u)
      add() { apk add -q "$1"; }
      remove() { apk del -q "$1"; }
      installed() { apk info -e -q "$1"; }
      ;;
    pacman)
      pacman-key --init >/dev/null 2>&1
      pacman-key --populate archlinux >/dev/null 2>&1
      add_repository() {
        curl -fsSL "$base/tyldra.asc" >/tmp/tyldra.asc
        pacman-key --add /tmp/tyldra.asc >/dev/null 2>&1
        fingerprint=$(gpg --show-keys --with-colons /tmp/tyldra.asc | awk -F: '/^fpr/ { print $10; exit }')
        pacman-key --lsign-key "$fingerprint" >/dev/null 2>&1
        grep -qxF '[tyldra]' /etc/pacman.conf || curl -fsSL "$base/tyldra.conf" >>/etc/pacman.conf
      }
      refresh() { pacman -Sy --disable-sandbox >/dev/null; }
      add_repository
      # The sandbox needs kernel features a container may not have.
      log=$(pacman -Sy --disable-sandbox 2>&1) || fail "pacman -Sy didn't accept the repository: $log"
      names=$(pacman -Slq tyldra | sort -u)
      add() { pacman -S --noconfirm --disable-sandbox "$1" >/dev/null; }
      remove() { pacman -Rns --noconfirm "$1" >/dev/null; }
      installed() { pacman -Q "$1" >/dev/null 2>&1; }
      ;;
  esac
  ok "$kind accepts the repository's signatures"
  for name in ${EXPECT:-}; do
    echo "$names" | grep -qxF "$name" || fail "the repository has no $name"
  done
  if [ -z "$names" ]; then
    ok "the repository has no packages for $(uname -m) yet"
    exit 0
  fi
  for name in $names; do
    # The uninstall of the one before may have taken the repository away.
    add_repository
    refresh || fail "the repository can't be added again"
    add "$name" || fail "$name doesn't install"
    installed "$name" || fail "$name isn't installed"
    ok "$name installs"
    if [ -e "/tests/$name.sh" ]; then
      KIND=$kind BASE=$base sh "/tests/$name.sh" || fail "tests/$name.sh"
    else
      remove "$name"
    fi
    if installed "$name"; then fail "$name is still installed"; fi
    ok "$name is removed"
  done
  exit 0
fi

if [ $# -lt 1 ]; then
  echo 'Usage: test-site.sh <base-url> [image...]' >&2
  exit 2
fi
base=${1%/}
shift
root="$(cd "$(dirname "$0")/.." && pwd)"
[ $# -gt 0 ] || set -- ubuntu:24.04 debian:13 fedora:43 alpine:3.24 archlinux:latest
logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT
# Every image at the same time, each with a log of its own to print in order.
for image in "$@"; do
  platform=linux/$(docker version --format '{{.Server.Arch}}')
  case $image in
    ubuntu:* | debian:*) kind=deb ;;
    fedora:*) kind=rpm ;;
    alpine:*) kind=apk ;;
    archlinux:*) kind=pacman platform=linux/amd64 ;;
    *) echo "test-site.sh: which package manager does $image have?" >&2; exit 2 ;;
  esac
  log="$logs/$(echo "$image" | tr ':/' '__')"
  {
    # Written last, so a container that never ran counts as a failure too.
    code=0
    docker run --rm --platform "$platform" --network host --env EXPECT \
      -v "$root/scripts/test-site.sh:/test-site.sh:ro" -v "$root/tests:/tests:ro" \
      "$image" sh /test-site.sh --inside "$kind" "$base" >"$log" 2>&1 </dev/null || code=$?
    echo "$code" >"$log.code"
  } &
done
wait
failed=0
for image in "$@"; do
  log="$logs/$(echo "$image" | tr ':/' '__')"
  echo "test-site: $image"
  cat "$log"
  if [ "$(cat "$log.code" 2>/dev/null)" != 0 ]; then
    echo "test-site: FAIL: $image" >&2
    failed=1
  fi
done
exit "$failed"
