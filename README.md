# tyldra packages

> How do I install tyldra's tools on Linux?

This repository builds the APT, DNF, APK and pacman repositories at
<https://tyldra.github.io/packages/>. Add yours once; after that your system's
updates keep the tools current. All are for x86_64 and aarch64 (arm64).

**Debian and Ubuntu:**

```sh
sudo install -d -m 0755 /etc/apt/keyrings
curl -fsSL https://tyldra.github.io/packages/tyldra.asc | sudo tee /etc/apt/keyrings/tyldra.asc >/dev/null
curl -fsSL https://tyldra.github.io/packages/tyldra.sources | sudo tee /etc/apt/sources.list.d/tyldra.sources >/dev/null
sudo apt update && sudo apt install keynook
```

**Fedora:**

```sh
sudo curl -fsSLo /etc/yum.repos.d/tyldra.repo https://tyldra.github.io/packages/tyldra.repo
sudo dnf install keynook
```

**Alpine:**

```sh
sudo wget -qO /etc/apk/keys/tyldra.rsa.pub https://tyldra.github.io/packages/tyldra.rsa.pub
echo https://tyldra.github.io/packages/apk | sudo tee -a /etc/apk/repositories
sudo apk add --update-cache keynook
```

**Arch** (pacman, and paru or yay, which read the same repositories):

```sh
curl -fsSL https://tyldra.github.io/packages/tyldra.asc | sudo pacman-key --add -
sudo pacman-key --lsign-key F550290DB0509814E00CA76DA6A710A98814BB40
curl -fsSL https://tyldra.github.io/packages/tyldra.conf | sudo tee -a /etc/pacman.conf >/dev/null
sudo pacman -Syu keynook
```

## What's here

| Name | Kind | Through | What it is |
| --- | --- | --- | --- |
| `keynook` | Command line | APT, DNF, APK, pacman | API key manager for the terminal on Linux, backed by the Secret Service. [tyldra/keynook](https://github.com/tyldra/keynook) |

Command-line tools get a command, apps also an entry in your desktop's
launcher.

The repositories hold the packages each tool's release workflow built and
attested, for its newest three releases (pacman keeps one version, the
newest). Every package is checked against its published checksum and its build
provenance attestation before it goes in. The APT, DNF and pacman indexes are
signed with the key in [tyldra.asc](tyldra.asc), fingerprint
`F550290DB0509814E00CA76DA6A710A98814BB40`, and so is each `.rpm` and each
pacman package. The APK index is signed with the key in
[tyldra.rsa.pub](tyldra.rsa.pub).

To remove a tool and everything it added, use its own uninstall when it has
one. To remove the repository by hand, delete the files the steps above
added, or the lines they added to `/etc/apk/repositories` and
`/etc/pacman.conf`.

This repository does not accept issues or pull requests; see
[CONTRIBUTING.md](CONTRIBUTING.md). Report security problems privately as
[SECURITY.md](SECURITY.md) describes.

## License

Apache-2.0, as [LICENSE](LICENSE) states.
