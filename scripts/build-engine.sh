#!/usr/bin/env bash
# Build native Debian packages in a private staging directory.
set -euo pipefail
out=$(realpath -m "${1:-dist}")
mkdir -p "$out"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
version=0.16.32
arch=$(dpkg --print-architecture)
export CXXFLAGS="-O2 -g0"
for pkg in libtorrent rtorrent; do
  curl -fsSL --retry 3 "https://github.com/rakshasa/rtorrent/releases/download/v$version/$pkg-$version.tar.gz" -o "$pkg.tar.gz"
done
sha256sum -c <<'HASHES'
61600ffd7c05f78c9e08bef5b977a043ca6695b430f46fb91c4de73f885d9b06  libtorrent.tar.gz
9e974d3580efa29294d8351bb8bd7c6aada84820e056affdd907114c2924bc55  rtorrent.tar.gz
HASHES
for pkg in libtorrent rtorrent; do
  tar -xzf "$pkg.tar.gz"
  cd "$pkg-$version"
  root="$work/$pkg"
  args=(--prefix=/usr --libdir=/usr/lib --disable-debug)
  if [[ $pkg == rtorrent ]]; then
    args+=(--with-xmlrpc-tinyxml2 --with-ncurses)
    export PKG_CONFIG_PATH="$work/libtorrent/usr/lib/pkgconfig"
    export CPPFLAGS="-I$work/libtorrent/usr/include"
    export LDFLAGS="-L$work/libtorrent/usr/lib"
  fi
  ./configure "${args[@]}"
  make -j"${JOBS:-2}"
  make install-strip DESTDIR="$root"
  mkdir -p "$root/DEBIAN" "$root/usr/share/doc/$pkg"
  cp COPYING "$root/usr/share/doc/$pkg/copyright"
  deps="libcurl4 | libcurl4t64, libssl3 | libssl3t64, libstdc++6, zlib1g"
  if [[ $pkg == rtorrent ]]; then deps="libtorrent (= $version-1), libncursesw6, libstdc++6"; fi
  cat > "$root/DEBIAN/control" <<CONTROL
Package: $pkg
Version: $version-1
Architecture: $arch
Maintainer: ruGenesis contributors <1086418+srayuth089@users.noreply.github.com>
Depends: $deps
Description: Native $pkg for ruGenesis
Homepage: https://github.com/rakshasa/$pkg
CONTROL
  dpkg-deb --root-owner-group --build "$root" "$out/${pkg}_${version}-1_${arch}.deb"
  cd "$work"
done
LD_LIBRARY_PATH="$work/libtorrent/usr/lib" "$work/rtorrent/usr/bin/rtorrent" -h > help.txt 2>&1
grep -F 'version 0.16.32' help.txt
