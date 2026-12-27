# Hetzner Cloud installation tests

On 27 December 2026 we tested all 17 Linux system image names listed by the Hetzner Cloud API on both CPU architectures. Each run started from a fresh image. These results apply to the specific images tested.

| Image | AMD64 | ARM64 |
| --- | --- | --- |
| debian-12 | Pass · 0.2.1 | Pass · 0.2.1 |
| debian-13 | Pass · 0.2.1 | Pass · 0.2.1 |
| ubuntu-22.04 | Pass · 0.2.1 | Pass · 0.2.1 |
| ubuntu-24.04 | Pass · 0.2.1 | Pass · 0.2.1 |
| ubuntu-26.04 | Pass · 0.2.1 | Pass · 0.2.1 |
| alma-8 | Needs APT | Needs APT |
| alma-9 | Needs APT | Needs APT |
| alma-10 | Needs APT | Needs APT |
| centos-stream-9 | Needs APT | Needs APT |
| centos-stream-10 | Needs APT | Needs APT |
| fedora-43 | Needs APT | Needs APT |
| fedora-44 | Needs APT | Needs APT |
| fedora-45 | Needs APT | Needs APT |
| opensuse-16 | Needs APT | Needs APT |
| rocky-8 | Needs APT | Needs APT |
| rocky-9 | Needs APT | Needs APT |
| rocky-10 | Needs APT | Needs APT |

**Pass** requires the installer to exit successfully, both systemd services to be active, the local web page to return HTTP 200 and the PHP environment check to report rTorrent 0.16.32 over RPC. This test does not cover every advanced menu operation.

All ten APT images also passed a separate CLI package test. We installed the .deb, checked the version and installation plan, verified that no rTorrent service was created and removed the CLI. Full installations used the prebuilt .run installer.

**Needs APT** means the machine booted and the installer stopped at the package manager check. The current release does not support DNF or Zypper.

The 0.2.0 binaries required newer runtime libraries than Debian 12 and Ubuntu 22.04 provide. We rebuilt against the Ubuntu 22.04 baseline and retested both releases. See the [image IDs and results](hetzner.tsv) and [build workflow](../.github/workflows/linux.yml).
