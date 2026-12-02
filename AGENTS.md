# Agent guidance

> How should an agent work in this repository?

## What this is

The APT, DNF, APK and pacman repositories for tyldra's tools on Linux, published to
GitHub Pages at `https://tyldra.github.io/packages/`. `scripts/build-site.sh`
builds the whole site from the releases `sources.json` lists;
`.github/workflows/publish.yml` signs and deploys it, then tests the live
site with `scripts/test-site.sh`. The repository accepts no outside issues or
pull requests; `CONTRIBUTING.md` says so and holds the maintainer workflow.

## Profile

Visibility public, collaboration off, kind other (package repositories served by GitHub Pages).

## Rules

- Packages come only from releases, each checked against its checksum and
  attestation. Never add a package by hand or commit one.
- `tyldra.asc`, `tyldra.rsa.pub`, `tyldra.sources`, `tyldra.repo` and
  `tyldra.conf` keep their names and paths: people's systems and the tools' uninstalls depend on them.
- Never print, copy or commit a signing key's private half. Build and test
  locally with throwaway keys, as `ci.yml` does.
- Every package names Tyldra as maintainer (Debian) or vendor (RPM).

## Where things live

| Question | Owner |
| --- | --- |
| What is here? | `README.md`, the catalog; install steps are in each tool's own README |
| How does a change land, and how is a tool added? | `CONTRIBUTING.md` |
| How are security problems reported? | `SECURITY.md` |
| What builds and checks the site? | `scripts/build-site.sh`, `scripts/test-site.sh`, `scripts/fixtures.sh`, `tests/<package>.sh` |
| What publishes it? | `.github/workflows/publish.yml` |
| What does CI check? | `.github/workflows/ci.yml` |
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

Before changing a script or a workflow, load `engineering-judgment` from
`~/.agents/skills/`; to review a change, `code-review`. Everyday skills (Git,
GitHub, CI, writing, this file) come from your own setup.
