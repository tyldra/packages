# AGENTS.md

The user's instructions in the conversation override this file.

## What this is

The APT, DNF, APK and pacman repositories for tyldra's tools on Linux, published to
GitHub Pages at `https://tyldra.github.io/packages/`. `scripts/build-site.sh`
builds the whole site from the releases `sources.json` lists;
`.github/workflows/publish.yml` signs and deploys it, then tests the live
site with `scripts/test-site.sh`. The repository accepts no outside issues or
pull requests; `CONTRIBUTING.md` says so and holds the maintainer workflow.

## Profile

Visibility public, collaboration off, kind other (package repositories served by GitHub Pages).

## Commands

| Purpose | Command |
| --- | --- |
| Everything CI runs | `./scripts/check.sh` (`--list` shows the stages; one stage: `./scripts/check.sh shell`). A missing tool is skipped and named; CI runs `--all`, where a skip fails |
| Shellcheck the scripts and run their tests (`scripts/*.test.sh`) | `./scripts/check.sh shell` |
| Lint the workflows (actionlint, zizmor) | `./scripts/check.sh workflows` |
| Build the site with throwaway keys and install, update and remove every package from it in containers (Linux with Docker and the tools `scripts/build-site.sh` names) | `./scripts/check.sh site` |

Run `./scripts/check.sh` once before saying the work is done.

## Rules

- Packages come only from releases, each checked against its checksum and
  attestation. Never add a package by hand or commit one.
- `tyldra.asc`, `tyldra.rsa.pub`, `tyldra.sources`, `tyldra.repo` and
  `tyldra.conf` keep their names and paths: people's systems and the tools' uninstalls depend on them.
- Every merge to `main` runs `publish.yml`, which signs and deploys the site to
  everyone: a hand merge needs an explicit request, and so does anything that
  touches the signing keys.
- Never print, copy or commit a signing key's private half. Build and test
  locally with throwaway keys, as `./scripts/check.sh site` does.
- Every package names Tyldra as maintainer (Debian) or vendor (RPM).
- Change the files `protected-files` guards (`.github/`, the policy files,
  AGENTS.md and other agent files, `scripts/`, `sources.json` and the public
  keys) only for a maintainer in `.github/MAINTAINERS`.

## Where things live

| Question | Owner |
| --- | --- |
| What is here? | `README.md`, the catalog; install steps are in each tool's own README, and the site's index page (`scripts/build-site.sh`) says how to add the repository |
| How does a change land, and how is a tool added? | `CONTRIBUTING.md` |
| How are security problems reported? | `SECURITY.md` |
| What builds and checks the site? | `scripts/build-site.sh`, `scripts/test-site.sh`, `scripts/fixtures.sh`, `tests/<package>.sh`, all run by `scripts/check.sh` |
| What publishes it? | `.github/workflows/publish.yml` |
| What does CI check? | `.github/workflows/ci.yml`, which runs `scripts/check.sh` |
| Who may change workflows, policy files, the scripts, `sources.json` and the keys? | `.github/MAINTAINERS`, checked by `protected-files` in `.github/workflows/pull-requests.yml` |
| How do Dependabot's pull requests land? | `.github/workflows/dependabot-auto-merge.yml` |
| What must pass before a pull request merges? | the `main` ruleset in GitHub settings: CI's `check` job and `protected-files` |
| Which GitHub settings and rules apply? | GitHub, under Settings; the repository keeps no copy |

## Writing

Documents are plain and specific: sentence-case headings, no em dashes, no
badges or emoji.

## Skills

The global skill router applies. Also here:
- A package version, source or publishing change is a release: load `release`.
- Before touching the signing keys or `publish.yml`: also load `security`.

Git, GitHub, releases and attribution: the user's global policy.
