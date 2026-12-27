#!/usr/bin/env bash
# Limit cleanup to the exact service, site and directory recorded at setup.
set -euo pipefail
root=/usr/local/lib/rugenesis
if [[ $0 == /usr/lib/rugenesis/* ]]; then root=/var/lib/rugenesis; fi
unit=/etc/systemd/system/rtorrent.service
[[ -f $root/base && -f $unit ]] || { echo "No managed installation record."; exit 1; }
read -r base < "$root/base"
[[ $base =~ ^/[a-zA-Z0-9_/-]+/rtorrent$ && $(realpath "$base") == "$base" ]]
grep -Fxq "ExecStart=/usr/bin/rtorrent -n -o import=$base/.rtorrent.rc" "$unit"
site=$(a2query -s | awk '/^ruTorrent-/ {print $1;exit}')
[[ $site =~ ^ruTorrent-[0-9]+(\.[0-9]+)+$ && -f "$root/sites/$site" ]]
[[ ! -L /var/www/$site && ! -L $base ]]
systemctl disable --now rtorrent
a2dissite "$site"
systemctl reload apache2
rm -f "$unit" "/etc/apache2/sites-available/$site.conf"
rm -rf --one-file-system -- "/var/www/$site"
systemctl daemon-reload
dpkg --remove rtorrent libtorrent
if [[ $(readlink /home/rt-user/rtorrent || :) == "$base" ]]; then unlink /home/rt-user/rtorrent; fi
if [[ $1 == delete ]]; then
  rm -rf --one-file-system -- "$base"
  if [[ -f $root/accounts ]]; then
    gpasswd -d www-data rt-common
    userdel rt-daemon
    userdel rt-user
    groupdel rt-common
  fi
else
  echo "Downloads and account ownership preserved in $base"
fi
rm -f "$root/base" "$root/sites/$site"
echo 'Removed the managed rTorrent and ruTorrent installation. Shared packages remain.'
