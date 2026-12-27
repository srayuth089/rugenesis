# ruGenesis · rTorrent + ruTorrent, Reborn

A Linux terminal dashboard for [rTorrent](https://github.com/rakshasa/rtorrent) and [ruTorrent](https://github.com/Novik/ruTorrent). Check your host, review a setup plan, install both programs and see whether their services respond, all from one SSH session.

```text
◈ ruGenesis      rTorrent + ruTorrent              /  linux/arm64
╭─ Services ─────────────────────────╮╭─ Host ───────────────────╮
│ ● Online   Docker                  ││ CPU   ▰▰········     19% │
│ rTorrent 0.16.32 · ruTorrent 5.3.30││       ▁▁▂▃▅▇▅▃▂▁         │
│ http://127.0.0.1:8080/             ││ RAM   ▰▰▰·······     32% │
│ RPC and HTTP ready                 ││ Disk  ▰▰········     15% │
╰────────────────────────────────────╯╰──────────────────────────╯
/ commands    ? help    r refresh    q quit
```

## First run

Use a Linux host with a local Docker Engine, the Docker CLI and access to its Unix socket. The dashboard runs over SSH and in tmux. Use an 80×24 or larger UTF-8 terminal to see host metrics. The compact layout starts at 42×18.

Download the **rugenesis-linux** artifact from a successful [Linux workflow](https://github.com/srayuth089/rugenesis/actions/workflows/linux.yml). Unzip it, open a terminal in the extracted directory and run the following commands.

```sh
sha256sum -c SHA256SUMS
case "$(uname -m)" in
  x86_64) arch=amd64 ;;
  aarch64|arm64) arch=arm64 ;;
  armv7l) arch=armv7 ;;
  *) echo "Unsupported architecture"; exit 1 ;;
esac
install -Dm755 "rugenesis-linux-$arch" "$HOME/.local/bin/rugenesis"
"$HOME/.local/bin/rugenesis"
```

Press **i** to review the plan. Check the directory and port, then press **y** to install. **Esc** cancels the review. The installer uses a new directory and refuses to overwrite existing data.

| Key | Action |
| --- | --- |
| / or Ctrl+P | Find a command, then use arrows and Enter |
| d / p | Edit the storage directory or local web port. Ctrl+U clears the field |
| f | Switch between Source and Quick before installation |
| l / r | Fetch recent logs or refresh status |
| ? / q | Show shortcuts or quit the dashboard |

**Source** builds libtorrent and rTorrent 0.16.32 with ruTorrent 5.3.30. The first build takes several minutes. To skip compiling, download the matching architecture's image artifact from the same workflow and run `docker load -i image.tar.gz` before installing. Only load images you trust. An existing local image tagged `rugenesis:0.16.32-5.3.30` is reused.

**Quick** pulls a pinned [CrazyMax image](https://github.com/crazy-max/docker-rtorrent-rutorrent) with rTorrent 0.16.29 and ruTorrent 5.3.29. It uses the same local storage layout.

## Open ruTorrent

The web port binds to loopback. For a remote server, run this on your own computer and keep the connection open.

```sh
ssh -N -L 18080:127.0.0.1:8080 user@server
```

Open [localhost:18080](http://127.0.0.1:18080/). Substitute your chosen server port for 8080. The container publishes no XML-RPC, WebDAV or inbound peer ports. Local users can reach the web UI without a password. Use a trusted host. The dashboard's CPU, RAM and disk readings describe the host.

## CLI

```sh
rugenesis install --dir /srv/torrents --port 8080         # preview
rugenesis install --dir /srv/torrents --port 8080 --yes   # apply
rugenesis inspect --json
rugenesis logs
rugenesis stop --yes
rugenesis start --yes
```

The default storage root is `~/rugenesis-storage`. It holds `data/`, `downloads/` and `passwd/`. Stopping the container preserves them. Quit the dashboard at any time after installation. Docker restarts the service after a reboot unless you explicitly stopped it.

If the dashboard detects the legacy systemd unit at `/etc/systemd/system/rtorrent.service`, it shows local status and logs in read-only mode. Keep using the original installer for user management, Apache, TLS and native upgrades.

## Development and compatibility

```sh
go test ./...
go vet ./...
./scripts/build.sh
```

The build produces Linux amd64, arm64 and armv7 binaries with CGO disabled. The workflow exercises installation, HTTP, RPC and stop/start on amd64 and arm64. ARMv7 is a build target with no runtime test yet. Ubuntu 26.04 ARM64 has been tested on a real server. Other distributions need a compatible Docker Engine. The Go dashboard itself needs neither apt nor systemd.

## Credits

- [Rakshasa's rTorrent](https://github.com/rakshasa/rtorrent) and [libtorrent](https://github.com/rakshasa/libtorrent) provide the client and its engine.
- [Novik and the ruTorrent contributors](https://github.com/Novik/ruTorrent) provide the web interface and plugins.
- [CrazyMax](https://github.com/crazy-max/docker-rtorrent-rutorrent) provides the container base, PHP, nginx, supervision and health checks.
- [MarkusLange's installer](https://github.com/MarkusLange/r_ru-torrent-install-script) inspired the installation workflow and native detection.
- [Grok Build](https://github.com/xai-org/grok-build) inspired the command palette and contextual shortcuts. [btop](https://github.com/aristocratos/btop) inspired the live host panels.

ruGenesis is an independent community project. Its original Go code uses [tcell](https://github.com/gdamore/tcell) and [gopsutil](https://github.com/shirou/gopsutil). The [MIT license](LICENSE) covers this project's original code. The software installed by ruGenesis retains its own licenses.
