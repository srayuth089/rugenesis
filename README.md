# ruGenesis · rTorrent + ruTorrent, Reborn

[![Native Linux builds](https://github.com/srayuth089/rugenesis/actions/workflows/linux.yml/badge.svg?branch=main)](https://github.com/srayuth089/rugenesis/actions/workflows/linux.yml)
[![Latest release](https://img.shields.io/github/v/release/srayuth089/rugenesis?color=36bea6&label=release)](https://github.com/srayuth089/rugenesis/releases/latest)

[![Installer downloads by architecture, Debian CLI downloads, stars, forks, pull requests and open issues](https://raw.githubusercontent.com/srayuth089/rugenesis/stats/stats.svg)](https://github.com/srayuth089/rugenesis/blob/stats/stats.json)

<sub>GitHub release downloads include repeat and test downloads. No install tracking. [Statistics](.github/workflows/stats.yml) refresh every six hours.</sub>

Install [rTorrent](https://github.com/rakshasa/rtorrent) 0.16.32, [libtorrent](https://github.com/rakshasa/libtorrent) 0.16.32 and [ruTorrent](https://github.com/Novik/ruTorrent) 5.3.30 directly on a Linux server. Review the plan and click **Install** or press **Enter**. The console runs only when you open it.

[Download](https://github.com/srayuth089/rugenesis/releases) · [OS test results](docs/compatibility.md) · [Builds](https://github.com/srayuth089/rugenesis/actions/workflows/linux.yml) · [Installation code](rugenesis) · [Report an issue](https://github.com/srayuth089/rugenesis/issues)

## Quick start

Use a clean Debian 12 / 13 or Ubuntu 22.04 / 24.04 / 26.04 server with systemd, APT, Bash, curl and port 80 available. Native builds target amd64 and arm64. Choose one installation method. DNF and Zypper systems are currently unsupported.

### Prebuilt installer · fastest

Run these commands on the server as root or a user with sudo. The download is pinned to a release. Review the plan before confirming.

```bash
file="rugenesis-linux-$(dpkg --print-architecture).run"
url="https://github.com/srayuth089/rugenesis/releases/download/v0.2.1"
curl -fSLO "$url/$file" &&
curl -fSLO "$url/$file.sha256" &&
sha256sum -c "$file.sha256" &&
bash "$file"
```

The checksum detects damaged downloads. For independent build verification, use GitHub CLI before running the file. You can inspect the payload in a new directory.

```bash
gh attestation verify "$file" --repo srayuth089/rugenesis
bash "$file" --extract review
ls review
```

### APT · install the CLI first

The [CLI package](https://github.com/srayuth089/rugenesis/releases/download/v0.2.1/rugenesis.deb) installs the command and manual page. Review the [packaging and verification notes](docs/debian.md). The package is currently available from GitHub Releases. Use the local file path with APT.

```bash
url="https://github.com/srayuth089/rugenesis/releases/download/v0.2.1"
curl -fSLO "$url/rugenesis.deb" &&
curl -fSLO "$url/rugenesis.deb.sha256" &&
sha256sum -c rugenesis.deb.sha256 &&
sudo apt install ./rugenesis.deb
```

Run `rugenesis` when ready to configure the server. The CLI builds the engine locally after confirmation. You can verify the file with `gh attestation verify rugenesis.deb --repo srayuth089/rugenesis` before installing.

### Source checkout and automation

To build on the host from a source checkout, run `bash rugenesis install`. To preview without installing, append `--plan`. For unattended setup, use `install --yes`. Set `RUGENESIS_BASE=/mnt/data/rtorrent` for a new directory on a mounted volume. Back up existing data before using Advanced.

## Open the web interface

Click **Web** or run `sudo rugenesis web`. By default, remote requests get **403**. For an encrypted connection, run the SSH command shown by the installer on your own computer and keep it open.

```bash
ssh -N -L 18080:127.0.0.1:80 user@your-server
```

Open [localhost](http://127.0.0.1:18080/). If the port is taken, change the first port in the command and in the browser.

For direct access over a trusted network, choose **Web** from an SSH session, confirm the client IP, and set a unique username and password. This enables Basic authentication from localhost and that IP. HTTP carries credentials without encryption. Prefer the tunnel on the public internet. Rerun **Web** if your IP changes. `sudo rugenesis web local` closes remote access and keeps saved accounts. Anyone who can make requests locally can access the local-only site. Take care with reverse proxies and shared hosts.

## Manage the installation

Run `rugenesis` to open the console. Click a button, use the arrow keys and Enter, or press `/` for commands. Press `q` to leave services running. Mouse input requires a compatible terminal and tmux configuration.

| Command | Use |
| --- | --- |
| `rugenesis status --json` | Inspect the services and socket |
| `sudo rugenesis check` | Run the ruTorrent environment and RPC checks as the web user |
| `sudo rugenesis repair` | Back up the PHP configuration, align the RPC socket and restore the backup if verification fails |
| `sudo rugenesis logs` | Read recent rTorrent service logs |
| `sudo rugenesis start` / `stop` | Control rTorrent |
| `sudo rugenesis advanced` | Open the extended installer and maintenance menu |

The quick installer creates `rt-daemon`, `rt-user` and `rt-common`, configures Apache with PHP, and enables `rtorrent.service`. Apache serves ruTorrent. Both components share `/run/rtorrent/rpc.socket`. Downloads default to `/srv/rtorrent/download`. The peer port is 50000. The installer checks the binary, HTTP response, PHP and the rTorrent version returned over RPC before reporting success. For installation errors see `/var/log/rugenesis-install.log`.

**Advanced** retains version selection, virtual hosts, SSL, web users, unrar, home links, storage, logs and removal from the upstream installer. These operations have less test coverage than quick setup. Review changes to authentication and storage after switching sites or versions. The quick installer pins versions. New upstream releases do not trigger automatic upgrades.

## Source and credits

- [MarkusLange's original installer](https://github.com/MarkusLange/r_ru-torrent-install-script/tree/168bf54) is the basis for [Advanced](lib/advanced.bash). Its Beer-Ware notice is preserved.
- [btop](https://github.com/aristocratos/btop) and the [Grok CLI](https://docs.grok.com/build/cli/reference) inspired the terminal controls.
- Original ruGenesis code uses the [MIT license](LICENSE). Bundled programs retain their upstream licenses. The [build script](scripts/build-engine.sh) lists source archives, checksums and compiler options. Release assets include the corresponding rTorrent and libtorrent sources.
- The [workflow](.github/workflows/linux.yml) builds native packages, tests the installer payload and creates build attestations. The installer also fetches distribution packages, a checksum-pinned ruTorrent archive and the current Public Suffix List.

---

<p align="center">
  <strong>☕ Support ruGenesis</strong><br>
  ruGenesis is free. If it saved you time, you can <a href="https://buymeacoffee.com/srayuth">buy Srayuth a coffee</a>.
</p>
<p align="center">
  <a href="https://buymeacoffee.com/srayuth"><img src="docs/qr-code.png" width="160" height="160" alt="Scan to buy Srayuth a coffee"></a><br>
  <a href="https://buymeacoffee.com/srayuth">buymeacoffee.com/srayuth</a>
</p>
