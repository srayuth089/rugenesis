#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
arch=${1:-$(dpkg --print-architecture)}
case $arch in amd64|arm64|armhf) ;; *) echo "Unsupported architecture"; exit 1;; esac
packages=${2:-dist}
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/app/packages" dist
cp -R rugenesis scripts lib LICENSE README.md "$work/app/"
cp "$packages"/{libtorrent,rtorrent}_0.16.32-1_"$arch".deb "$work/app/packages/"
tar --format=ustar -czf "$work/bundle" -C "$work/app" .
digest=$(sha256sum "$work/bundle" | cut -d' ' -f1)
out="dist/rugenesis-linux-$arch.run"
cat >"$out" <<'HEADER'
#!/usr/bin/env bash
# ruGenesis native setup. Inspect this header or run with --extract.
set -euo pipefail
HEADER
printf 'arch=%q\ndigest=%q\n' "$arch" "$digest" >> "$out"
cat >>"$out" <<'HEADER'
(
  work=$(mktemp -d)
  trap 'rm -rf -- "$work"' EXIT
  tail -n +"$(awk '/^__PAYLOAD__$/ {print NR+1;exit}' "$0")" "$0" > "$work/payload"
  echo "$digest  $work/payload" | sha256sum --check --status || { echo 'Integrity check failed'; exit 1; }
  if [[ ${1:-} == --extract ]]; then
    mkdir "${2:?Supply a new output directory}"
    tar -xzf "$work/payload" -C "$2"
    exit 0
  fi
  if ! command -v dpkg >/dev/null || ! command -v apt-get >/dev/null; then
    echo "This release needs Debian or Ubuntu with APT and dpkg. No packages were installed." >&2
    exit 1
  fi
  [[ $(dpkg --print-architecture) == "$arch" ]] || { echo "This file requires Linux $arch with dpkg."; exit 1; }
  tar -xzf "$work/payload" -C "$work"
  bash "$work/rugenesis" "$@"
)
exit $?
__PAYLOAD__
HEADER
cat "$work/bundle" >> "$out"
chmod +x "$out"
(cd dist && sha256sum "${out##*/}" >"${out##*/}.sha256")
