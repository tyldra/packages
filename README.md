# tyldra packages

Install Keynook and Markyn with your Linux package manager, and get updates the
same way. Keynook is there for APT, DNF, APK and pacman; Markyn for APT and DNF.

## Catalog

| Tool | Kind | What it does | Package |
| --- | --- | --- | --- |
| [Keynook](https://github.com/tyldra/keynook) | Command line | Keeps API keys in the Secret Service | `keynook` |
| [Markyn](https://github.com/tyldra/markyn) | App | Edits Markdown files as finished pages | `markyn` |

Both are built for x86_64 and aarch64 (arm64). The pacman package for aarch64 is
not tested, since Arch's own container image is x86_64 only.

Each tool's own page has its install steps.
[tyldra.github.io/packages](https://tyldra.github.io/packages/) shows how to add
the repository on Debian, Ubuntu, Fedora, Alpine and Arch.

## Contributing

This repository is published for reading and use. It does not accept
issues, pull requests or feature requests. Report security problems
privately as described in [SECURITY.md](SECURITY.md). A problem with a tool
belongs in that tool's own repository, linked in the catalog.

## License

Apache-2.0, as [LICENSE](LICENSE) states.
