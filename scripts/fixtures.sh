#!/usr/bin/env bash
# Builds packages that stand in for a tool's release, so a change here is
# proven for a command-line tool and an app before any tool publishes:
# tyldra-test-cli (every architecture) and tyldra-test-app (one architecture
# each, with a desktop entry), versions 1.0.0 and 1.1.0, as .deb, .rpm, .apk
# and .pkg.tar.zst. As on real releases, both versions' files have the same
# names, so each version has a folder of its own.
#
#   ./scripts/fixtures.sh <out-dir>
#
# Needs nfpm.
set -euo pipefail
out=$1
mkdir -p "$out"
out=$(cd "$out" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"

cat >tyldra-test-app.desktop <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Tyldra test app
Exec=tyldra-test-app
DESKTOP

package() {
  local name=$1 arch=$2 version=$3 format extension
  mkdir -p "$out/$version"
  printf '#!/bin/sh\necho %s\n' "$version" >"$name"
  chmod 755 "$name"
  cat >nfpm.yaml <<NFPM
name: $name
arch: $arch
version: $version
release: 1
maintainer: Tyldra <tyldra@users.noreply.github.com>
vendor: Tyldra
license: Apache-2.0
description: Stands in for a tool in this repository's tests
homepage: https://github.com/tyldra/packages
contents:
  - src: ./$name
    dst: /usr/bin/$name
NFPM
  if [ "$name" = tyldra-test-app ]; then
    cat >>nfpm.yaml <<'NFPM'
  - src: ./tyldra-test-app.desktop
    dst: /usr/share/applications/tyldra-test-app.desktop
NFPM
  fi
  for format in deb rpm apk archlinux; do
    extension=$format
    if [ "$format" = archlinux ]; then extension=pkg.tar.zst; fi
    nfpm package --config nfpm.yaml --packager "$format" --target "$out/$version/$name-linux-$arch.$extension" >/dev/null
  done
}

for version in 1.0.0 1.1.0; do
  package tyldra-test-cli all "$version"
  for arch in amd64 arm64; do package tyldra-test-app "$arch" "$version"; done
done
ls "$out"/*
