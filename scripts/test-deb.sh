#!/usr/bin/env bash
# Exercise a temporary, signed APT archive on a disposable CI runner.
set -euo pipefail
work=$(mktemp -d)
export GNUPGHOME="$work/key"
chmod 755 "$work"
mkdir -m 700 "$GNUPGHOME"
mkdir "$work/repo"
trap 'gpgconf --kill gpg-agent || :; rm -rf -- "$work"' EXIT
cp "$1" "$work/repo/"
cd "$work/repo"
apt-ftparchive packages . > Packages
gzip -kn Packages
apt-ftparchive release . > Release
gpg --batch --passphrase '' --quick-generate-key 'Temporary CI test key' ed25519 sign 1d
gpg --batch --export > "$work/archive.gpg"
gpg --batch --clearsign -o InRelease Release
printf 'deb [signed-by=%s/archive.gpg] file:%s/repo ./\n' "$work" "$work" > "$work/test.list"
opts=(-o "Dir::Etc::sourcelist=$work/test.list" -o Dir::Etc::sourceparts=- -o APT::Get::List-Cleanup=0)
sudo apt-get "${opts[@]}" update
sudo apt-get "${opts[@]}" install -y --no-install-recommends rugenesis
/usr/bin/rugenesis --version
/usr/bin/rugenesis --help | grep -F 'install'
sudo dpkg --verify rugenesis
sudo apt-get remove -y rugenesis
[[ ! -e /usr/bin/rugenesis ]]
