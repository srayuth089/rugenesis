# One RPC endpoint shared by the daemon, PHP and the checks.
socket=/run/rtorrent/rpc.socket

active_web() {
  local site
  site=$(a2query -s | awk '/^ruTorrent-/ {print $1;exit}')
  [[ $site =~ ^ruTorrent-[a-zA-Z0-9._-]+$ ]] || return 1
  printf '/var/www/%s\n' "${site%-ss-ssl}"
}

configure_rpc() {
  local file=$1
  [[ $(grep -Ec '^[[:space:]]*\$scgi_port[[:space:]]*=' "$file") == 1 ]] || return 1
  [[ $(grep -Ec '^[[:space:]]*\$scgi_host[[:space:]]*=' "$file") == 1 ]] || return 1
  sed -i -E \
    -e 's@^[[:space:]]*\$scgi_port[[:space:]]*=.*@\$scgi_port = 0;@' \
    -e 's@^[[:space:]]*\$scgi_host[[:space:]]*=.*@\$scgi_host = "unix://'"$socket"'";@' "$file" || return 1
  php -l "$file" >/dev/null
}

check() {
  local site report
  [[ -x /usr/bin/rtorrent ]] || { echo 'Missing /usr/bin/rtorrent'; return 1; }
  systemctl is-active --quiet rtorrent || { echo 'rtorrent.service is not active'; return 1; }
  systemctl is-active --quiet apache2 || { echo 'Apache is not active'; return 1; }
  [[ -S $socket ]] || { echo "Missing RPC socket $socket"; return 1; }
  runuser -u www-data -- bash -c '[[ -w $1 ]]' _ "$socket" || { echo "www-data cannot use $socket"; return 1; }
  site=$(active_web) || { echo 'Cannot identify the active ruTorrent site'; return 1; }
  (
    cd "$site" || exit 1
    runuser -u www-data -- php php/initplugins.php || exit 1
    report=$(runuser -u www-data -- php env_check.php) || { printf '%s\n' "$report"; exit 1; }
    if ! grep -Eq '\[OK *\] rtorrent version' <<<"$report"; then
      sed '/^RESULT:/d' <<<"$report"
      echo 'RPC failed. Run sudo rugenesis repair.'
      exit 1
    fi
    printf '%s\n' "$report"
  )
}

repair() {
  local site config backup
  site=$(active_web)
  config="$site/conf/config.php"
  [[ -f $config && ! -L $config && -S $socket ]] || die "Check $config and $socket first."
  backup=$(mktemp -d /var/backups/rugenesis.XXXXXXXX)
  cp -p "$config" "$backup/config.php"
  printf '  Saved %s/config.php\n' "$backup"
  if (set -e; configure_rpc "$config") && systemctl reload apache2 && check; then
    printf '  Connected to %s\n' "$socket"
  else
    cp -p "$backup/config.php" "$config"
    systemctl reload apache2
    die 'Could not validate the new configuration. Restored the backup.'
  fi
}
