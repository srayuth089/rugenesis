#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p dist
export CGO_ENABLED=0 GOOS=linux
for target in amd64 arm64 armv7; do
  export GOARCH=$target
  if [[ $target == armv7 ]]; then export GOARCH=arm GOARM=7; fi
  echo "Building linux/$target"
  go build -trimpath -buildvcs=false -ldflags='-s -w' -o "dist/rugenesis-linux-$target" .
done
cd dist
if command -v sha256sum >/dev/null; then
  sha256sum rugenesis-linux-* > SHA256SUMS
else
  shasum -a 256 rugenesis-linux-* > SHA256SUMS
fi
