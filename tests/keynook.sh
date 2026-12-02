#!/bin/sh
# test-site.sh runs this in a container after installing keynook from the
# repository: keynook uninstall must remove the package, the repository and its
# key. Keynook's releases test its updates. The containers have no Secret
# Service, so it reports that it couldn't reach the keys; there are none.
set -eu
fail() { echo "tests/keynook.sh: FAIL: $*" >&2; exit 1; }
keynook --version >/dev/null || fail "keynook doesn't run"
keynook uninstall --yes
# Not command -v: the shell remembers where it found keynook.
if [ -e /usr/bin/keynook ]; then fail "uninstall left the program"; fi
case $KIND in
  deb) files="/etc/apt/sources.list.d/tyldra.sources /etc/apt/keyrings/tyldra.asc" ;;
  rpm)
    files=/etc/yum.repos.d/tyldra.repo
    if rpm --query gpg-pubkey --queryformat '%{SUMMARY}\n' 2>/dev/null | grep -q Tyldra; then fail "uninstall left the key in the RPM database"; fi
    ;;
  apk)
    files=/etc/apk/keys/tyldra.rsa.pub
    # It removes the line people add, with the live site's address.
    if grep -q 'tyldra\.github\.io' /etc/apk/repositories; then fail "uninstall left the repository"; fi
    ;;
  pacman)
    files=/var/lib/pacman/sync/tyldra.db
    if grep -qxF '[tyldra]' /etc/pacman.conf; then fail "uninstall left the repository in pacman.conf"; fi
    if pacman-key --list-keys F550290DB0509814E00CA76DA6A710A98814BB40 >/dev/null 2>&1; then fail "uninstall left the key"; fi
    ;;
esac
for file in $files; do
  if [ -e "$file" ]; then fail "uninstall left $file"; fi
done
echo "tests/keynook.sh: keynook uninstall removes the package and the repository"
