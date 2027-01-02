# Tyldra's Linux packages take no outside changes

This repository is published to read, use and fork. Only its maintainers can open issues and
pull requests here, so please don't prepare a change for it. A problem with a
tool, or with installing it, goes to that tool's own repository, linked in the
[README](README.md).

Found a security problem? Report it privately, as [SECURITY.md](SECURITY.md)
says. Your fork is yours under [Apache-2.0](LICENSE).

## For maintainers

`.github/workflows/publish.yml` rebuilds the whole site from the releases
`sources.json` lists, with `scripts/build-site.sh`, and deploys it to GitHub
Pages. A tool's release starts it with a `release` `repository_dispatch`
event from a job of its own, through the tyldra-release app; main changing, a
weekly schedule and a manual run start it too. After deploying, it installs
from the live site in Ubuntu, Debian, Fedora, Alpine and Arch containers and
removes what it installed (`scripts/test-site.sh`).

### Adding a tool

Any tyldra tool, command line or app, gets here the same way, and picks its
channels by what its release attaches:

| The release has | People use |
| --- | --- |
| `.deb` | APT |
| `.rpm` | DNF |
| `.apk` | APK |
| `.pkg.tar.zst` | pacman, paru, yay |

It needs:

1. Those packages on its releases, for x86_64, aarch64 or every architecture,
   each listed in the release's `SHA256SUMS`, with a build provenance attestation made by
   its `.github/workflows/release.yml` for the release's tag. nfpm builds all
   four (`scripts/fixtures.sh` shows how).
   The `.apk` binary must run on musl. An app's package holds its desktop
   entry and icons.
2. Tyldra as the packages' maintainer and vendor, so the tools' uninstalls
   know the repository is still in use. The build refuses a `.deb` or `.rpm`
   without it.
3. An entry in `sources.json`: `{ "repository": "tyldra/<name>" }`, with
   `"keep"` for a number of releases other than 3.
4. When it has its own uninstall, `tests/<package>.sh` (plain sh, since Alpine
   has no bash), which `test-site.sh` runs after installing it. `KIND` is
   `deb`, `rpm`, `apk` or `pacman`.
5. A job in its release that sends the event, with the tyldra-release app's
   `TAP_APP_PRIVATE_KEY` secret in the tool's `release` environment, which
   only `v*` tags can use. The app's `TAP_APP_CLIENT_ID` is a variable of the
   organization, which the tool's repository needs access to.
6. A row in `README.md`, under Catalog, once its first release is here.

Only published releases count; drafts and prereleases stay out.

### The keys

The private keys are secrets of the `signing` environment, which only `main`
can use: `SIGNING_KEY` (OpenPGP, public half `tyldra.asc`) and
`APK_SIGNING_KEY` (RSA, public half `tyldra.rsa.pub`). To replace the first,
add the new public key next to the old one in `tyldra.asc` for a release or
two, so installed systems get it before the old one stops signing. People must
add a new APK key by hand.

### Checking a change

`./scripts/check.sh` runs every check CI runs (`--list` shows the stages);
CI runs it with `--all`, where a missing tool fails instead of being
skipped. CI runs on Linux only. `shell` runs shellcheck and the scripts' own
tests, `scripts/*.test.sh`. `site` builds the site with throwaway keys, serves
it on the runner and runs `test-site.sh` against it: once with made-up packages
for a command-line tool and an app, once with only what the releases hold, and
once with indexes changed after they were signed, which every package manager
has to refuse. Both run when a pull request or a push to `main` changes
anything but documents, editor settings and `.github`, where only `ci.yml`
starts them. `workflows` runs actionlint and zizmor when `.github` changes,
and `check` passes only when every job passed or was rightly skipped. The `main` ruleset requires `check` and
`protected-files`. `./scripts/check.sh site` runs the same build and test
locally on Linux with Docker, with throwaway keys only.

Only the maintainers in `.github/MAINTAINERS` change `.github/`, the
license and policy files, `AGENTS.md` and other agent files, `scripts/`,
`sources.json` and the public keys; the
`protected-files` check in `pull-requests.yml` fails anyone else's pull
request that does.

Every change lands by pull request, squash-merged with the pull request
title as the commit subject, as `type(scope): summary`.
