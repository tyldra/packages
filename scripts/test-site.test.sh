#!/usr/bin/env bash
# Tests what scripts/test-site.sh makes of a package manager's answers. dnf and
# curl are stand-ins, so it needs no container.
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { echo "test-site.test.sh: FAIL: $*" >&2; exit 1; }

mkdir "$work/bin"
printf '#!/bin/sh\nexit 0\n' >"$work/bin/curl"
# macOS's mktemp ignores TMPDIR, and the folder has to be one to look for.
printf '#!/bin/sh\nmkdir "%s" && echo "%s"\n' "$work/inside" "$work/inside" >"$work/bin/mktemp"
cat >"$work/bin/dnf" <<'DNF'
#!/bin/sh
case $1 in
  makecache) echo "$SAYS"; exit "$INDEX" ;;
  repoquery) exit "$LIST" ;;
esac
DNF
chmod +x "$work"/bin/*

# INDEX and LIST are the exit codes of reading the index and listing packages.
inside() {
  local code=0
  env "$@" PATH="$work/bin:$PATH" \
    sh "$root/scripts/test-site.sh" --inside rpm http://127.0.0.1 >"$work/log" 2>&1 || code=$?
  [ ! -e "$work/inside" ] || fail "$* leaves its temporary folder"
  return "$code"
}
passes() { inside "$@" || fail "$* should pass: $(cat "$work/log")"; }
fails() { if inside "$@"; then fail "$* should fail: $(cat "$work/log")"; fi; }

passes INDEX=0 LIST=0 SAYS='an empty repository'
fails INDEX=0 LIST=1 SAYS='a list that cannot be read'
fails INDEX=1 LIST=0 SAYS='a bad signature'
passes REFUSE=true INDEX=1 LIST=0 SAYS='a bad signature'
fails REFUSE=true INDEX=1 LIST=0 SAYS='no connection'
fails REFUSE=true INDEX=0 LIST=0 SAYS='nothing wrong'
echo "test-site.test.sh: empty, unreadable and refused repositories are told apart"
