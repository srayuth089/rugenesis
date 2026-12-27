#!/usr/bin/env bash
# CI only. Compile natively against the oldest target's system libraries.
set -euo pipefail
case $(dpkg --print-architecture) in
  arm64) mirror=https://ports.ubuntu.com/ubuntu-ports ;;
  amd64) mirror=https://archive.ubuntu.com/ubuntu ;;
  *) exit 1 ;;
esac
build=$(mktemp -d)
trap 'sudo rm -rf --one-file-system -- "$build"' EXIT
sudo debootstrap --variant=minbase --include=ca-certificates,ubuntu-keyring \
  --keyring=/usr/share/keyrings/ubuntu-archive-keyring.gpg jammy "$build" "$mirror"
printf 'deb %s jammy main universe\ndeb %s jammy-updates main universe\ndeb %s jammy-security main universe\n' \
  "$mirror" "$mirror" "$mirror" | sudo tee "$build/etc/apt/sources.list" >/dev/null
sudo install -m755 scripts/build-engine.sh "$build/build-engine.sh"
sudo chroot "$build" env DEBIAN_FRONTEND=noninteractive JOBS="$(nproc)" bash -eu <<'BUILD'
apt-get update -qq
apt-get install -y --no-install-recommends curl build-essential g++-12 pkg-config libcurl4-openssl-dev libssl-dev zlib1g-dev libncurses-dev libsigc++-2.0-dev
CC=gcc-12 CXX=g++-12 bash /build-engine.sh /out
dpkg -i /out/*.deb
ldconfig
/usr/bin/rtorrent -h > /version.txt
grep -F 'version 0.16.32' /version.txt
BUILD
mkdir -p dist
sudo cp "$build"/out/*.deb dist/
sudo chown "$(id -u):$(id -g)" dist/*.deb
