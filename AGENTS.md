# Agent guidance

> How should an agent work in this repository?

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
| Shellcheck the scripts | `./scripts/check.sh shell` |
| Lint the workflows (actionlint, zizmor) | `./scripts/check.sh workflows` |
| Build the site with throwaway keys and install, update and remove every package from it in containers (Linux with Docker and the tools `scripts/build-site.sh` names) | `./scripts/check.sh site` |

Run `./scripts/check.sh` once before saying the work is done.

## Rules

- Packages come only from releases, each checked against its checksum and
  attestation. Never add a package by hand or commit one.
- `tyldra.asc`, `tyldra.rsa.pub`, `tyldra.sources`, `tyldra.repo` and
  `tyldra.conf` keep their names and paths: people's systems and the tools' uninstalls depend on them.
- Never print, copy or commit a signing key's private half. Build and test
  locally with throwaway keys, as `./scripts/check.sh site` does.
- Every package names Tyldra as maintainer (Debian) or vendor (RPM).
- Change the files `protected-files` guards (`.github/`, the policy files,
  AGENTS.md, `scripts/check.sh`, `scripts/build-site.sh`, `sources.json`
  and the public keys) only for a maintainer in `.github/MAINTAINERS`.

## Where things live

| Question | Owner |
| --- | --- |
| What is here? | `README.md`, the catalog; install steps are in each tool's own README |
| How does a change land, and how is a tool added? | `CONTRIBUTING.md` |
| How are security problems reported? | `SECURITY.md` |
| What builds and checks the site? | `scripts/build-site.sh`, `scripts/test-site.sh`, `scripts/fixtures.sh`, `tests/<package>.sh`, all run by `scripts/check.sh` |
| What publishes it? | `.github/workflows/publish.yml` |
| What does CI check? | `.github/workflows/ci.yml`, which runs `scripts/check.sh` |
| Who may change workflows, policy files, the signing script, `sources.json` and the keys? | `.github/MAINTAINERS`, checked by `protected-files` in `.github/workflows/pull-requests.yml` |
| How do Dependabot's pull requests land? | `.github/workflows/dependabot-auto-merge.yml` |
| What must pass before a pull request merges? | the `main` ruleset in GitHub settings: CI's `check` job |
| Which GitHub settings and rules apply? | GitHub, under Settings; the repository keeps no copy |

## Commits and writing

Subjects use `type(scope): summary`. No AI attribution in commits, pull
requests or issues: no `Co-authored-by` or `Assisted-by` naming Claude,
Cursor, Copilot or any model, and no "Generated with" lines; strip any a
tool adds. Commits, pushes of a work branch, and pull requests merged
through `check` need the user's request, in the conversation or in
standing instructions such as an automatic mode. Rewriting history, deleting
branches, changing GitHub settings and touching the signing keys need a
request in the conversation. Documents are plain and specific:
sentence-case headings, no em dashes, no badges or emoji.

## Skills

Before changing a script or a workflow, load `engineering-judgment` if your
setup has it; to review a change, `code-review`. Everyday skills (Git,
GitHub, CI, writing, this file) come from your own setup.
