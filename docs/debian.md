# Debian packaging

ruGenesis publishes a CLI package for testing. Installing the CLI installs the command, its support scripts and a manual page. Starting server setup is a separate, explicit action. The source build downloads verified upstream archives and builds the engine on the server. The native installer on the Releases page ships prebuilt engine packages for a quicker setup.

## What APT can install

- `sudo apt install ./rugenesis.deb` installs a downloaded file. Check the digest and GitHub build attestation before installing.
- `sudo apt install rugenesis` requires a configured archive that publishes the package. CI exercises this using a temporary signed repository and a dedicated key. That test repository disappears after the job.
- For a public project archive, publish signed Release metadata, a keyring with a verified fingerprint and source configuration scoped with `Signed-By`. Keep the private key outside Git and plan key rotation. See [Debian guidance for third-party repositories](https://wiki.debian.org/DebianRepository/UseThirdParty).

Removing the CLI leaves a separately configured server and downloads in place. Avoid mixing a standalone installation under `/usr/local` and the Debian package under `/usr` on the same host.

## Rebuild the source package

Download `rugenesis-debian-source-0.2.1.tar.gz` from the release. The outer archive preserves the exact filenames referenced by the Debian source control file. The release hosting service can replace the tilde in individual filenames.

```bash
tar -xzf rugenesis-debian-source-0.2.1.tar.gz
dpkg-source -x rugenesis_0.2.1-1~rugenesis1.dsc
cd rugenesis-0.2.1
dpkg-buildpackage -us -uc -b
```

The build needs build-essential, dpkg-dev and debhelper. The source control file is unsigned. CI attestations cover the binary CLI and the two native installers.

## Before submitting to the distribution

1. Check the [Debian package index](https://packages.debian.org/) and [WNPP](https://www.debian.org/devel/wnpp/) for existing work. Choose a monitored maintainer address and file an Intent to Package report following the [Developer's Reference](https://www.debian.org/doc/manuals/developers-reference/pkgs.html#new-packages).
2. Review every license, maintainer script and runtime download. Review handling of existing Apache sites, accounts, package ownership and user data. Resolve conflicts with distribution-managed rTorrent and libtorrent packages. Prefer distribution dependencies wherever possible.
3. Build the source package in a clean Debian environment, run Lintian and autopkgtest, and check installation, upgrades and removal. Include the ITP number in the Debian changelog.
4. Request a review and sponsor through [Debian Mentors](https://mentors.debian.net/intro-maintainers/). A new package goes through archive review. Acceptance and timing depend on distribution maintainers.
5. Follow the [Ubuntu new package process](https://ubuntu.com/project/docs/how-ubuntu-is-made/processes/new-packages/). Availability depends on the target release.

No distribution submission is implied by a GitHub release.
