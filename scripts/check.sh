#!/usr/bin/env bash
# Single quality entry point for tyldra packages. Developers and CI run the
# same stages, so a green local run predicts a green CI run.
#
# Usage: scripts/check.sh [--all] [--list] [stage...]
#
#   stage            Run only the named stages. Default: every stage.
#   --all            Strict mode for CI: a missing tool fails the stage
#                    instead of skipping it.
#   --list           Print the stages and what they run, then exit.
#   -h, --help       Show this help.
#
# Stages: shell site workflows.
#
# The site stage builds the site with throwaway keys only, never the real
# ones: once from the stand-in packages of scripts/fixtures.sh plus the
# releases sources.json lists, once from the releases alone. It serves both on
# 127.0.0.1:8000 and 8001 and runs scripts/test-site.sh against them, which
# installs, updates and removes every package in Docker containers. A copy on
# 8002, with indexes changed after they were signed, has to be refused. It needs
# Linux with the tools scripts/build-site.sh names, nfpm and Docker, and gh
# signed in or GH_TOKEN set.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT"

ALL_STAGES="shell site workflows"
SITE_TOOLS=(nfpm gh jq gpg gpgconf openssl python3 dpkg-deb apt-ftparchive createrepo_c rpm rpmsign repo-add bsdtar docker)

strict=false
stages=()
results=()
failed=0

usage() {
  sed -n '2,/^set -euo pipefail$/p' "${BASH_SOURCE[0]}" | sed -e '$d' -e 's/^# \{0,1\}//'
}

die() {
  printf 'check.sh: %s\n' "$*" >&2
  exit 2
}

while [ $# -gt 0 ]; do
  case $1 in
    --all) strict=true ;;
    --list) list_only=true ;;
    -h | --help) usage; exit 0 ;;
    -*) die "unknown option: $1 (see --help)" ;;
    *)
      case " $ALL_STAGES " in
        *" $1 "*) stages+=("$1") ;;
        *) die "unknown stage: $1 (stages: $ALL_STAGES)" ;;
      esac
      ;;
  esac
  shift
done

if [ ${#stages[@]} -eq 0 ]; then
  # shellcheck disable=SC2206 # Intentional word splitting of a fixed list.
  stages=($ALL_STAGES)
fi

stage_command() {
  case $1 in
    shell) printf '%s' 'scripts/*.test.sh, shellcheck scripts/*.sh tests/*.sh' ;;
    site) printf '%s' 'build the site with throwaway keys, serve it, scripts/test-site.sh' ;;
    workflows) printf '%s' 'actionlint, zizmor --offline --min-severity low .github' ;;
  esac
}

if [ "${list_only:-false}" = true ]; then
  for s in $ALL_STAGES; do
    printf '%-10s %s\n' "$s" "$(stage_command "$s")"
  done
  exit 0
fi

group_start() {
  if [ "${GITHUB_ACTIONS:-}" = true ]; then
    printf '::group::%s\n' "$1"
  else
    printf '\n==> %s\n' "$1"
  fi
}

group_end() {
  if [ "${GITHUB_ACTIONS:-}" = true ]; then printf '::endgroup::\n'; fi
}

record() {
  # record <stage> <status> [detail]
  results+=("$(printf '%-10s %-7s %s' "$1" "$2" "${3:-}")")
  if [ "$2" = FAIL ]; then failed=$((failed + 1)); fi
}

skip_or_fail() {
  # A skip is visible and named; under --all it is a failure.
  if [ "$strict" = true ]; then
    record "$1" FAIL "$2 (required by --all)"
    printf 'error: %s: %s\n' "$1" "$2" >&2
  else
    record "$1" skip "$2"
    printf 'skip: %s: %s\n' "$1" "$2"
  fi
}

# Names the first tool in the list that is missing, or nothing.
missing_tool() {
  local tool
  for tool in "$@"; do
    if ! command -v "$tool" >/dev/null 2>&1; then
      printf '%s' "$tool"
      return
    fi
  done
}

run_timed() {
  # run_timed <stage> <display label> <command...>
  local stage=$1 label=$2 start=$SECONDS rc
  shift 2
  group_start "$stage: $label"
  # Not "$@" || rc=$?: bash ignores set -e in a function called that way, so
  # only the last command of site_checks could fail the stage.
  set +e
  "$@"
  rc=$?
  set -e
  group_end
  if [ "$rc" -eq 0 ]; then
    record "$stage" ok "$((SECONDS - start))s"
  else
    record "$stage" FAIL "exit status $rc after $((SECONDS - start))s"
  fi
}

# Changes every index of the site in $1 and leaves its signature as it was.
change_indexes() {
  local index
  sed -i.bak 's/^Description: .*/Description: changed/' "$1/apt/dists/stable/InRelease"
  for index in "$1"/rpm/*/repodata/repomd.xml; do echo '<!-- changed -->' >>"$index"; done
  for index in "$1"/pacman/*/tyldra.db; do echo changed >>"$index"; done
  # The signature is a gzip stream of its own, in front of the index.
  python3 - "$1"/apk/*/APKINDEX.tar.gz <<'PYTHON'
import gzip, sys, zlib
for path in sys.argv[1:]:
    data = open(path, "rb").read()
    signature = zlib.decompressobj(31)
    signature.decompress(data)
    index = gzip.decompress(signature.unused_data)
    changed = index.replace(b"Tyldra", b"Changd").replace(b"tyldra", b"changd")
    assert changed != index, path
    open(path, "wb").write(data[: -len(signature.unused_data)] + gzip.compress(changed))
PYTHON
}

# Runs in a subshell, so its keys, servers and environment end with it.
site_checks() (
  set -euo pipefail
  work=$(mktemp -d)
  servers=()
  # shellcheck disable=SC2317,SC2329 # Called by the EXIT trap.
  cleanup() {
    if [ ${#servers[@]} -gt 0 ]; then kill "${servers[@]}" 2>/dev/null || true; fi
    gpgconf --kill all 2>/dev/null || true
    rm -rf "$work"
  }
  trap cleanup EXIT
  ./scripts/fixtures.sh "$work/fixtures"
  # Throwaway keys: the real ones live only in the signing environment, and
  # proving the site's layout and signatures needs none of them.
  export GNUPGHOME="$work/gnupg"
  install -d -m 700 "$GNUPGHOME"
  gpg --batch --quiet --passphrase '' --quick-generate-key 'Tyldra CI <ci@example.invalid>' rsa3072 sign never
  gpg --batch --armor --export >"$work/ci.asc"
  openssl genrsa -out "$work/ci.rsa" 2048
  openssl rsa -in "$work/ci.rsa" -pubout -out "$work/ci.rsa.pub"
  export PUBLIC_KEY="$work/ci.asc" APK_KEY="$work/ci.rsa" APK_PUBLIC_KEY="$work/ci.rsa.pub"
  LOCAL_PACKAGES="$work/fixtures" ./scripts/build-site.sh "$work/site" http://127.0.0.1:8000
  ./scripts/build-site.sh "$work/released" http://127.0.0.1:8001
  python3 -m http.server 8000 --bind 127.0.0.1 --directory "$work/site" >/dev/null 2>&1 &
  servers+=("$!")
  python3 -m http.server 8001 --bind 127.0.0.1 --directory "$work/released" >/dev/null 2>&1 &
  servers+=("$!")
  cp -R "$work/site" "$work/changed"
  change_indexes "$work/changed"
  sed -i.bak 's/127\.0\.0\.1:8000/127.0.0.1:8002/' "$work/changed"/tyldra.{sources,repo,conf}
  python3 -m http.server 8002 --bind 127.0.0.1 --directory "$work/changed" >/dev/null 2>&1 &
  servers+=("$!")
  sleep 2
  EXPECT="tyldra-test-cli tyldra-test-app" ./scripts/test-site.sh http://127.0.0.1:8000
  # Only what the releases hold, as the published site does.
  ./scripts/test-site.sh http://127.0.0.1:8001
  REFUSE=true ./scripts/test-site.sh http://127.0.0.1:8002
)

run_shell_stage() {
  local test
  for test in scripts/*.test.sh; do run_timed shell "$test" "$test"; done
  if ! command -v shellcheck >/dev/null 2>&1; then
    skip_or_fail shell "missing tool: shellcheck"
    return
  fi
  run_timed shell "shellcheck" shellcheck scripts/*.sh tests/*.sh
}

run_site_stage() {
  local tool
  tool=$(missing_tool "${SITE_TOOLS[@]}")
  if [ -n "$tool" ]; then
    skip_or_fail site "missing tool: $tool"
    return
  fi
  run_timed site "build with throwaway keys, install, update and remove" site_checks
}

run_workflows_stage() {
  local tool
  tool=$(missing_tool actionlint zizmor)
  if [ -n "$tool" ]; then
    skip_or_fail workflows "missing tool: $tool"
    return
  fi
  # actionlint for syntax and expressions, zizmor for injection, permissions and pins.
  run_timed workflows "actionlint, zizmor" \
    bash -c 'actionlint && zizmor --offline --min-severity low .github'
}

for stage in "${stages[@]}"; do
  case $stage in
    shell) run_shell_stage ;;
    site) run_site_stage ;;
    workflows) run_workflows_stage ;;
  esac
done

printf '\nSummary%s\n' "$([ "$strict" = true ] && printf ' (--all)')"
for line in "${results[@]}"; do
  printf '  %s\n' "$line"
done

if [ "$failed" -gt 0 ]; then
  printf '\n%d stage(s) failed.\n' "$failed" >&2
  exit 1
fi
printf '\nAll checks passed.\n'
