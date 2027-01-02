# Security policy

> How do I report a security problem, and what can these repositories reach?

## Report a problem privately

Use GitHub's private reporting:
<https://github.com/tyldra/packages/security/advisories/new>.
If that page is unavailable, email yogeshprasad098@gmail.com instead. Do
not open a public issue. A problem in a tool itself belongs in its own security policy, such as
[keynook's](https://github.com/tyldra/keynook/security/policy).

Only the latest `main` is supported. The project has one maintainer, who
aims to acknowledge a report within 7 days and assess it within 14; these
are targets, not guarantees.

## What the repositories can reach

These package managers install as root, so a package from here can change
anything on the system. That is why every package is the one its tool's
release workflow built: `scripts/build-site.sh` checks each against the
checksum published with the release and against its build provenance
attestation, which must name that workflow and the release's tag, before it
goes in, and `gh attestation verify <package> --repo tyldra/<name>`
shows where it was built.

Each package manager accepts its repository only with a valid signature: from
the key in `tyldra.asc`, fingerprint
`F550290DB0509814E00CA76DA6A710A98814BB40`, on the APT index (`InRelease`), each DNF index
(`repomd.xml.asc`), each `.rpm`, and each pacman database and package; from
the key in `tyldra.rsa.pub` on each APK index, which holds every package's
checksum. The private keys are secrets of the `signing` environment, which
only `main` can use, so a pull request cannot reach them.

## Repository automation

CI runs with a read-only token and no secrets; it signs with
throwaway keys. Actions are pinned to full
commit SHAs, and Dependabot proposes updates weekly.

The repository's rules live in its GitHub settings. Only collaborators,
the release automation and Dependabot can open issues, pull requests or
comments; everyone else can read. Every change, an admin's included,
reaches `main` through a pull
request that passes CI. Nobody may force-push or delete `main`. Secret
scanning runs with push protection.
