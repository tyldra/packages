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
# manager. EXPECT names packages that must be there. With REFUSE=true the
# site's indexes were changed after they were signed, and each package manager
# has to refuse them. It is plain sh because Alpine has no bash.
set -eu

if [ "${1:-}" = --inside ]; then
  kind=$2 base=$3
  fail() { echo "test-site: FAIL: $*" >&2; exit 1; }
  ok() { echo "test-site: ok: $*"; }
  export CI=true
  work=$(mktemp -d)
  trap 'rm -rf "$work"' EXIT
  # Each package manager below has
  #   add_repository  what the install steps do
  #   read_index      reads the repository and fails when its signature is wrong
  #   list_names      the names of its packages; fails when it can't read them
  #   refresh, add, remove, installed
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
      # apt-get update only warns about a repository it can't verify, so any
      # warning or error counts as a refusal.
      read_index() { apt-get update >"$work/log" 2>&1 && ! grep -qE '^(W|E|Err):' "$work/log"; }
      # The site's package lists, which APT may keep compressed. The format's
      # $(...) is apt's, not the shell's.
      list_names() {
        # shellcheck disable=SC2016
        apt-get indextargets --format '$(REPO_URI) $(FILENAME)' 'Identifier: Packages' >"$work/targets" || return 1
        awk -v repo="$base/apt/" '$1 == repo { print $2 }' "$work/targets" >"$work/lists"
        [ -s "$work/lists" ] || return 1
        : >"$work/packages"
        while read -r list; do
          if [ -e "$list" ]; then /usr/lib/apt/apt-helper cat-file "$list" >>"$work/packages" || return 1; fi
        done <"$work/lists"
        sed -n 's/^Package: //p' "$work/packages"
      }
      add() { apt-get install -y -qq "$1" >/dev/null 2>&1; }
      remove() { apt-get remove -y -qq "$1" >/dev/null; }
      installed() { dpkg-query --show --showformat '${Status}' "$1" 2>/dev/null | grep -q 'ok installed'; }
      ;;
    rpm)
      add_repository() { curl -fsSLo /etc/yum.repos.d/tyldra.repo "$base/tyldra.repo"; }
      refresh() { dnf makecache -y -q --repo tyldra >/dev/null 2>&1; }
      # repo_gpgcheck: DNF checks the index's signature, importing the key. By
      # itself dnf only skips a repository it can't verify, and succeeds.
      read_index() { dnf makecache -y --repo tyldra --setopt=tyldra.skip_if_unavailable=False >"$work/log" 2>&1; }
      list_names() { dnf repoquery -q --repo tyldra --queryformat '%{name}\n' 2>/dev/null; }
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
      read_index() { apk update >"$work/log" 2>&1 && ! grep -qE 'WARNING|ERROR|UNTRUSTED' "$work/log"; }
      list_names() {
        wget -qO "$work/index.tar.gz" "$base/apk/$(apk --print-arch)/APKINDEX.tar.gz" || return 1
        # tar may complain about the signature in front of the index, so what
        # counts is that the index came out.
        tar -xzf "$work/index.tar.gz" -C "$work" APKINDEX 2>/dev/null || true
        [ -e "$work/APKINDEX" ] || return 1
        sed -n 's/^P://p' "$work/APKINDEX"
      }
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
      # The sandbox needs kernel features a container may not have.
      read_index() { pacman -Sy --disable-sandbox >"$work/log" 2>&1; }
      list_names() { pacman -Slq tyldra; }
      add() { pacman -S --noconfirm --disable-sandbox "$1" >/dev/null; }
      remove() { pacman -Rns --noconfirm "$1" >/dev/null; }
      installed() { pacman -Q "$1" >/dev/null 2>&1; }
      ;;
  esac
  add_repository
  if [ "${REFUSE:-}" = true ]; then
    if read_index; then fail "$kind accepts an index that was changed after it was signed"; fi
    grep -qi signature "$work/log" || fail "$kind refuses the repository, but not for its signature: $(cat "$work/log")"
    ok "$kind refuses an index that was changed after it was signed"
    exit 0
  fi
  read_index || fail "$kind doesn't accept the repository: $(cat "$work/log")"
  ok "$kind accepts the repository's signatures"
  # Unreadable is not the same as empty, which passes below.
  names=$(list_names) || fail "$kind can't list the repository's packages"
  names=$(echo "$names" | sort -u)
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
[ $# -gt 0 ] || set -- ubuntu:24.04 ubuntu:26.04 debian:13 fedora:45 alpine:3.24 archlinux:latest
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
    docker run --rm --platform "$platform" --network host --env EXPECT --env REFUSE \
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
