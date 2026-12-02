# tyldra packages

> How do I install tyldra's tools on Linux?

## Catalog

| Tool | Kind | What it does | Package |
| --- | --- | --- | --- |
| [Keynook](https://github.com/tyldra/keynook) | Command line | Keeps API keys in the Secret Service | `keynook` |

Every package comes through APT, DNF, APK and pacman, for x86_64 and aarch64
(arm64).

## Install

Open your system's steps. They add its repository once; after that your
system's updates keep the tools current.

<details>
<summary>Debian and Ubuntu</summary>

```sh
sudo install -d -m 0755 /etc/apt/keyrings
curl -fsSL https://tyldra.github.io/packages/tyldra.asc | sudo tee /etc/apt/keyrings/tyldra.asc >/dev/null
curl -fsSL https://tyldra.github.io/packages/tyldra.sources | sudo tee /etc/apt/sources.list.d/tyldra.sources >/dev/null
sudo apt update && sudo apt install keynook
```

</details>

<details>
<summary>Fedora</summary>

```sh
sudo curl -fsSLo /etc/yum.repos.d/tyldra.repo https://tyldra.github.io/packages/tyldra.repo
sudo dnf install keynook
```

</details>

<details>
<summary>Alpine</summary>

```sh
sudo wget -qO /etc/apk/keys/tyldra.rsa.pub https://tyldra.github.io/packages/tyldra.rsa.pub
echo https://tyldra.github.io/packages/apk | sudo tee -a /etc/apk/repositories
sudo apk add --update-cache keynook
```

</details>

<details>
<summary>Arch (pacman, paru, yay)</summary>

paru and yay read the same repositories as pacman.

```sh
curl -fsSL https://tyldra.github.io/packages/tyldra.asc | sudo pacman-key --add -
sudo pacman-key --lsign-key F550290DB0509814E00CA76DA6A710A98814BB40
curl -fsSL https://tyldra.github.io/packages/tyldra.conf | sudo tee -a /etc/pacman.conf >/dev/null
sudo pacman -Syu keynook
```

</details>

## More

<details>
<summary>What the repositories hold</summary>

This repository builds them at <https://tyldra.github.io/packages/>: the
packages each tool's release workflow built and attested, for its newest three
releases (pacman keeps one version, the newest). Every package is checked
against its published checksum and its build provenance attestation before it
goes in. Command-line tools get a command, apps also an entry in your desktop's
launcher.

</details>

<details>
<summary>Signing keys</summary>

The APT, DNF and pacman indexes are signed with the key in
[tyldra.asc](tyldra.asc), fingerprint
`F550290DB0509814E00CA76DA6A710A98814BB40`, and so is each `.rpm` and each
pacman package. The APK index is signed with the key in
[tyldra.rsa.pub](tyldra.rsa.pub).

</details>

<details>
<summary>Removing</summary>

To remove a tool and everything it added, use its own uninstall when it has
one. To remove the repository by hand, delete the files the steps above
added, or the lines they added to `/etc/apk/repositories` and
`/etc/pacman.conf`.

</details>

This repository does not accept issues or pull requests; see
[CONTRIBUTING.md](CONTRIBUTING.md). Report security problems privately as
[SECURITY.md](SECURITY.md) describes.

## License

Apache-2.0, as [LICENSE](LICENSE) states.
