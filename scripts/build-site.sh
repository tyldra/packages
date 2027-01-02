#!/usr/bin/env bash
# Builds the site GitHub Pages serves at https://tyldra.github.io/packages/:
# APT, DNF, APK and pacman repositories with the Linux packages of the newest
# releases of each repository sources.json lists, for x86_64 and aarch64,
# signed with the keys whose public halves are tyldra.asc (APT, DNF, pacman)
# and tyldra.rsa.pub (APK), plus the files people's install steps fetch.
#
#   ./scripts/build-site.sh <out-dir> [base-url]
#
# base-url is where the site is served, https://tyldra.github.io/packages by
# default. A release picks its channels by what it attaches: any of .deb,
# .rpm, .apk and .pkg.tar.zst. Every package is checked against its published
# checksum before it goes in, and against its attestation, which must say that
# release.yml built it for that release's tag. Releases without packages are
# skipped, and a site with none yet still has valid, signed metadata. A release
# list that can't be read stops the build: the site would lose that tool.
#
# Needs gh (with GH_TOKEN), jq, gpg holding the signing key, APK_KEY naming
# the APK private key's file, dpkg-deb, apt-ftparchive (apt-utils),
# createrepo_c, rpm and rpmsign, repo-add (pacman-package-manager and makepkg), bsdtar
# (libarchive-tools) and Docker, for Alpine's own apk and abuild-sign. For
# tests: PUBLIC_KEY and APK_PUBLIC_KEY name public keys in place of tyldra.asc
# and tyldra.rsa.pub, for throwaway signing keys; SOURCES another list in
# place of sources.json; LOCAL_PACKAGES a folder of packages to add.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ $# -lt 1 || $# -gt 2 ]]; then
  echo 'Usage: build-site.sh <out-dir> [base-url]' >&2
  exit 2
fi
out=$1
base=${2:-https://tyldra.github.io/packages}
public_key=${PUBLIC_KEY:-$root/tyldra.asc}
apk_public_key=${APK_PUBLIC_KEY:-$root/tyldra.rsa.pub}
sources=${SOURCES:-$root/sources.json}
if [ ! -r "${APK_KEY:-}" ]; then
  echo 'build-site.sh: APK_KEY must name the APK private key' >&2
  exit 1
fi
fingerprint=$(gpg --show-keys --with-colons "$public_key" | awk -F: '/^fpr/ { print $10; exit }')
if ! gpg --list-secret-keys "$fingerprint" >/dev/null 2>&1; then
  echo "build-site.sh: gpg has no secret key for $fingerprint" >&2
  exit 1
fi
sign() { gpg --batch --yes --quiet --local-user "$fingerprint" "$@"; }

arches=(x86_64 aarch64)
rm -rf "$out"
mkdir -p "$out/apt/pool/main" "$out"/{rpm,apk,pacman}/{x86_64,aarch64}
out=$(cd "$out" && pwd)
downloads=$(mktemp -d)
trap 'rm -rf "$downloads"' EXIT
shopt -s nullglob
fail() { echo "build-site.sh: $*" >&2; exit 1; }

# A .deb goes in the pool under Debian's name for it, name_version_arch.deb,
# which apt-ftparchive reads the architecture from. The tools' uninstalls look
# for Tyldra as maintainer, or as vendor of an .rpm, to tell whether the
# repository is still in use.
add_deb() {
  local field maintainer name=""
  maintainer=$(dpkg-deb --field "$1" Maintainer)
  [[ $maintainer == *Tyldra* ]] || fail "$(basename "$1") doesn't name Tyldra as its maintainer"
  for field in Package Version Architecture; do name+="$(dpkg-deb --field "$1" "$field")_"; done
  name=${name%_}.deb
  mkdir -p "$out/apt/pool/main/${name:0:1}"
  cp "$1" "$out/apt/pool/main/${name:0:1}/$name"
}

# Copies package $1 as $4 into repository $2, for architecture $3 or for
# every one when it fits them all.
add_for_arch() {
  local arch
  case $3 in
    x86_64 | aarch64) cp "$1" "$out/$2/$3/$4" ;;
    noarch | any | all) for arch in "${arches[@]}"; do cp "$1" "$out/$2/$arch/$4"; done ;;
    *) fail "$(basename "$1") is for $3, not x86_64 or aarch64" ;;
  esac
}

add_rpm() {
  local vendor
  vendor=$(rpm --query --package --nosignature --queryformat '%{VENDOR}' "$1")
  [[ $vendor == *Tyldra* ]] || fail "$(basename "$1") doesn't name Tyldra as its vendor"
  add_for_arch "$1" rpm "$(rpm --query --package --nosignature --queryformat '%{ARCH}' "$1")" "$(basename "$1")"
}

# The field $2 of the .PKGINFO an .apk or .pkg.tar.zst carries.
pkginfo() { bsdtar -xOqf "$1" .PKGINFO | sed -n "s/^$2 = //p" | head -n 1; }

# apk fetches <name>-<version>.apk, whatever the release called the file.
add_apk() { add_for_arch "$1" apk "$(pkginfo "$1" arch)" "$(pkginfo "$1" pkgname)-$(pkginfo "$1" pkgver).apk"; }

# A pacman database holds one version of each package, the newest.
add_pacman() {
  local name version arch
  name=$(pkginfo "$1" pkgname) version=$(pkginfo "$1" pkgver) arch=$(pkginfo "$1" arch)
  if grep -qxF "$name $arch" "$downloads/pacman-names" 2>/dev/null; then return; fi
  echo "$name $arch" >>"$downloads/pacman-names"
  add_for_arch "$1" pacman "$arch" "$name-$version-$arch.pkg.tar.zst"
}

add() {
  case $1 in
    *.deb) add_deb "$1" ;;
    *.rpm) add_rpm "$1" ;;
    *.apk) add_apk "$1" ;;
    *.pkg.tar.zst) add_pacman "$1" ;;
  esac
}

# The keys attestations are checked with, fetched once: when every check fetches
# them itself, one that can't stops the whole build.
trusted_root="$downloads/trusted-root.jsonl"
for try in 1 2 3; do
  if gh attestation trusted-root >"$trusted_root" && [ -s "$trusted_root" ]; then break; fi
  [ "$try" -lt 3 ] || fail "couldn't fetch the keys to check attestations with"
  sleep $((try * 5))
done

# The packages: the newest `keep` releases (3 by default) of each source that
# have any, newest first. Each list is read before its loop, where a failure to
# read it stops the script.
listed=$(jq -r '.[] | "\(.repository) \(.keep // 3)"' "$sources")
while read -r repository keep; do
  [ -n "$repository" ] || continue
  count=0
  tags=$(gh release list --repo "$repository" --exclude-drafts --exclude-pre-releases \
    --limit 30 --json tagName --jq '.[].tagName')
  for tag in $tags; do
    dir="$downloads/$repository/$tag"
    mkdir -p "$dir"
    names=$(gh release view "$tag" --repo "$repository" --json assets \
      --jq '.assets[].name | select(test("\\.(deb|rpm|apk|pkg\\.tar\\.zst)$"))')
    [ -n "$names" ] || continue
    patterns=(--pattern SHA256SUMS)
    while read -r name; do patterns+=(--pattern "$name" --pattern "$name.sha256"); done <<<"$names"
    gh release download "$tag" --repo "$repository" --dir "$dir" "${patterns[@]}"
    while read -r name; do
      [ -e "$dir/$name" ] || fail "$repository $tag didn't download $name"
      # One SHA256SUMS for the whole release; older releases have a .sha256 beside each file.
      sums="$dir/SHA256SUMS"
      [ -e "$sums" ] || sums="$dir/$name.sha256"
      sum=$(awk -v name="$name" '$2 == name || $2 == "*" name' "$sums" 2>/dev/null) || true
      [ -n "$sum" ] || fail "$repository $tag has no checksum for $name"
      (cd "$dir" && sha256sum --check --quiet - <<<"$sum") || fail "$repository $tag has a $name that doesn't match its checksum"
    done <<<"$names"
    # Eight at a time, as each waits for GitHub. xargs fails when any of them does.
    # shellcheck disable=SC2016 # the inner shell reads $1 to $4
    (cd "$dir" && tr '\n' '\0' <<<"$names" |
      xargs -0 -n 1 -P 8 sh -c 'gh attestation verify "$4" --repo "$1" --signer-workflow "$1/.github/workflows/release.yml" --source-ref "refs/tags/$2" --custom-trusted-root "$3" >/dev/null || { echo "build-site.sh: no attestation for $4" >&2; exit 1; }' verify "$repository" "$tag" "$trusted_root") ||
      fail "$repository $tag has a package that its release workflow didn't build for that tag"
    total=0
    while read -r name; do
      add "$dir/$name"
      total=$((total + 1))
    done <<<"$names"
    echo "build-site.sh: $repository $tag: $total packages" >&2
    count=$((count + 1))
    [ "$count" -lt "$keep" ] || break
  done
done <<<"$listed"
if [ -n "${LOCAL_PACKAGES:-}" ]; then
  while read -r package; do add "$package"; done < <(
    find "$LOCAL_PACKAGES" -type f \( -name '*.deb' -o -name '*.rpm' -o -name '*.apk' -o -name '*.pkg.tar.zst' \) | sort --version-sort --reverse
  )
fi

# APT: one suite, stable, with main for amd64 and arm64. InRelease and
# Release.gpg sign the index, which holds every package list's checksum. Each
# list is also there under its checksum, which APT asks for first, so a list
# still cached from before this publish doesn't fail with "Hash Sum mismatch".
(
  cd "$out/apt"
  for arch in amd64 arm64; do
    lists="dists/stable/main/binary-$arch"
    mkdir -p "$lists"
    apt-ftparchive --arch "$arch" packages pool >"$lists/Packages"
    gzip -9kn "$lists/Packages"
  done
  apt-ftparchive \
    -o APT::FTPArchive::Release::Origin=Tyldra \
    -o APT::FTPArchive::Release::Label=Tyldra \
    -o APT::FTPArchive::Release::Suite=stable \
    -o APT::FTPArchive::Release::Codename=stable \
    -o APT::FTPArchive::Release::Architectures="amd64 arm64" \
    -o APT::FTPArchive::Release::Components=main \
    -o APT::FTPArchive::Release::Description="Tyldra's tools" \
    -o APT::FTPArchive::Release::Acquire-By-Hash=yes \
    release dists/stable >"$out/apt-release"
  mv "$out/apt-release" dists/stable/Release
  grep -qx 'Acquire-By-Hash: yes' dists/stable/Release || fail "apt-ftparchive left out Acquire-By-Hash"
  for list in dists/stable/main/binary-*/Packages{,.gz}; do
    for kind in SHA256 SHA512; do
      sum=$("${kind,,}sum" <"$list")
      mkdir -p "${list%/*}/by-hash/$kind"
      cp "$list" "${list%/*}/by-hash/$kind/${sum%% *}"
    done
  done
  sign --clearsign --output dists/stable/InRelease dists/stable/Release
  sign --armor --detach-sign --output dists/stable/Release.gpg dists/stable/Release
)

# DNF: each package signed, and each repository's index signed too, since the
# repository file asks for both.
for arch in "${arches[@]}"; do
  for package in "$out/rpm/$arch"/*.rpm; do
    rpmsign --define "_gpg_name $fingerprint" --define "_gpg_path ${GNUPGHOME:-$HOME/.gnupg}" \
      --define "__gpg $(command -v gpg)" --addsign "$package" >/dev/null 2>&1 ||
      fail "rpmsign couldn't sign $(basename "$package")"
  done
  createrepo_c --quiet "$out/rpm/$arch"
  sign --armor --detach-sign --output "$out/rpm/$arch/repodata/repomd.xml.asc" "$out/rpm/$arch/repodata/repomd.xml"
done

# APK: Alpine's own tools write and sign each index. apk checks a package
# against the index, so the packages need no signature of their own. The key's
# file name is the name people's systems look it up by.
docker run --rm --volume "$out/apk:/apk" --volume "$APK_KEY:/key/tyldra.rsa:ro" alpine:3.24 sh -euc '
  apk add --quiet --no-progress abuild-sign 2>/dev/null || apk add --quiet --no-progress abuild
  for dir in /apk/*; do
    cd "$dir"
    set -- *.apk
    [ -e "$1" ] || set --
    # An index made of nothing is what apk calls an empty repository.
    if [ $# -gt 0 ]; then
      # apk looks for a noarch package in a folder of that name unless the
      # index gives it this architecture.
      apk index --quiet --allow-untrusted --description tyldra --rewrite-arch "${dir##*/}" --output APKINDEX.tar.gz "$@"
    else
      : >APKINDEX && echo tyldra >DESCRIPTION
      tar -czf APKINDEX.tar.gz DESCRIPTION APKINDEX
      rm APKINDEX DESCRIPTION
    fi
    abuild-sign -q -k /key/tyldra.rsa -p tyldra.rsa.pub APKINDEX.tar.gz
  done
  chown -R '"$(id -u):$(id -g)"' /apk
'

# pacman: each package and each database signed. repo-add links the database's
# short name to the archive; Pages serves files, so it becomes a copy.
for arch in "${arches[@]}"; do
  (
    cd "$out/pacman/$arch"
    packages=(*.pkg.tar.zst)
    for package in "${packages[@]}"; do sign --detach-sign --output "$package.sig" "$package"; done
    if [ ${#packages[@]} -gt 0 ]; then
      repo-add --quiet tyldra.db.tar.gz "${packages[@]}" >/dev/null
    else
      for kind in db files; do tar -czf "tyldra.$kind.tar.gz" --files-from /dev/null; done
    fi
    for kind in db files; do
      rm -f "tyldra.$kind" "tyldra.$kind.tar.gz.old"
      mv "tyldra.$kind.tar.gz" "tyldra.$kind"
      sign --detach-sign --output "tyldra.$kind.sig" "tyldra.$kind"
    done
  )
done

# What the install steps fetch. A tool's uninstall removes exactly these
# files, by these names, once no Tyldra package is left.
cp "$apk_public_key" "$out/tyldra.rsa.pub"
cp "$public_key" "$out/tyldra.asc"
cat >"$out/tyldra.sources" <<SOURCES
Types: deb
URIs: $base/apt
Suites: stable
Components: main
Signed-By: /etc/apt/keyrings/tyldra.asc
SOURCES
cat >"$out/tyldra.repo" <<REPO
[tyldra]
name=Tyldra
baseurl=$base/rpm/\$basearch
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=$base/tyldra.asc
REPO
cat >"$out/tyldra.conf" <<CONF
[tyldra]
SigLevel = Required DatabaseRequired TrustedOnly
Server = $base/pacman/\$arch
CONF

# The packages the site has, for its index page.
names=$(
  {
    for package in "$out"/apt/pool/main/*/*.deb; do dpkg-deb --field "$package" Package; done
    for package in "$out"/rpm/*/*.rpm; do rpm --query --package --nosignature --queryformat '%{NAME}\n' "$package"; done
    for package in "$out"/apk/*/*.apk "$out"/pacman/*/*.pkg.tar.zst; do pkginfo "$package" pkgname; done
  } | sort -u
)
list=$(paste -sd, - <<<"${names:-none yet}" | sed 's|,|, |g')
touch "$out/.nojekyll"
cat >"$out/index.html" <<HTML
<!doctype html>
<html lang="en">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Tyldra packages</title>
<style>:root { color-scheme: light dark; } body { font: 16px/1.5 system-ui, sans-serif; max-width: 44rem; margin: 2rem auto; padding: 0 1rem; } pre { background: #f4f4f4; padding: .75rem; overflow-x: auto; } @media (prefers-color-scheme: dark) { body { background: #111; color: #eee; } pre { background: #222; } }</style>
<h1>Tyldra packages</h1>
<p>APT, DNF, APK and pacman repositories for <a href="https://github.com/tyldra">Tyldra</a>'s tools, for x86_64 and aarch64, signed with the key <code>$fingerprint</code>.</p>
<p>Packages: $list.</p>
<h2>Debian and Ubuntu</h2>
<pre>sudo install -d -m 0755 /etc/apt/keyrings
curl -fsSL $base/tyldra.asc | sudo tee /etc/apt/keyrings/tyldra.asc &gt;/dev/null
curl -fsSL $base/tyldra.sources | sudo tee /etc/apt/sources.list.d/tyldra.sources &gt;/dev/null
sudo apt update &amp;&amp; sudo apt install &lt;name&gt;</pre>
<h2>Fedora</h2>
<pre>sudo curl -fsSLo /etc/yum.repos.d/tyldra.repo $base/tyldra.repo
sudo dnf install &lt;name&gt;</pre>
<h2>Alpine</h2>
<pre>sudo wget -qO /etc/apk/keys/tyldra.rsa.pub $base/tyldra.rsa.pub
echo $base/apk | sudo tee -a /etc/apk/repositories
sudo apk add --update-cache &lt;name&gt;</pre>
<h2>Arch</h2>
<pre>curl -fsSL $base/tyldra.asc | sudo pacman-key --add -
sudo pacman-key --lsign-key $fingerprint
curl -fsSL $base/tyldra.conf | sudo tee -a /etc/pacman.conf &gt;/dev/null
sudo pacman -Syu &lt;name&gt;</pre>
<p>Built from <a href="https://github.com/tyldra/packages">tyldra/packages</a>.</p>
</html>
HTML
echo "build-site.sh: built $out for $base" >&2
