# Web access is limited to this server until the operator opts in.
tunnel_help() {
  local client address port
  read -r client _ address port <<<"${SSH_CONNECTION:-}"
  [[ -n $address ]] || { echo '  Open http://127.0.0.1/ on this server.'; return; }
  [[ $address != *:* ]] || address="[$address]"
  printf '\n  On your computer run\n  ssh -N -L 18080:127.0.0.1:80 -p %s %s@%s\n  Open http://127.0.0.1:18080/\n' "$port" "${SUDO_USER:-$(id -un)}" "$address"
}

access_rules() {
  if [[ -z $1 ]]; then
    echo '        Require local'
    return
  fi
  cat <<RULES
        AuthType Basic
        AuthName "ruTorrent"
        AuthUserFile $2
        <RequireAll>
            Require valid-user
            <RequireAny>
                Require local
                Require ip $1
            </RequireAny>
        </RequireAll>
RULES
}

web_access() (
  local site conf client address user answer work pw allowed
  site=$(active_web) || die 'Cannot identify the active site.'
  conf=/etc/apache2/sites-available/${site##*/}.conf
  pw=$site/.htpasswd
  [[ -f $root/sites/${site##*/} && -f $conf && ! -L $conf && ! -L $site && ! -L $pw ]] &&
    grep -q '# ruGenesis access begin' "$conf" && grep -q '# ruGenesis access end' "$conf" &&
    grep -q 'AllowOverride None' "$conf" && [[ -L /etc/apache2/sites-enabled/${site##*/}.conf ]] ||
    die 'This site uses custom rules. Manage access in Advanced.'
  allowed=$(awk '/Require ip / {print $3}' "$conf")
  printf '\n  Web access    %s\n' "${allowed:+Login required from localhost and $allowed}"
  if [[ -z $allowed ]]; then echo '  Local only. Remote requests return HTTP 403.'; fi
  tunnel_help
  client=''
  case ${1:-} in
    local) ;;
    '')
      read -r client _ address _ <<<"${SSH_CONNECTION:-}"
      [[ $client =~ ^[0-9a-fA-F:.]+$ ]] || { echo '  Connect over SSH to enable remote access.'; return; }
      printf '\n  Direct HTTP sends your password without encryption. SSH is recommended.\n'
      printf '  Allow this SSH client only (%s) and require a web login?\n' "$client"
      read -r -p '  y to configure, Enter to keep current settings  ' answer
      [[ $answer == [yY] ]] || return 0
      read -r -p '  Web username  ' user
      [[ $user =~ ^[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,31}$ ]] || die 'Invalid username.'
      ;;
    *) die 'Use rugenesis web or rugenesis web local.' ;;
  esac
  work=$(mktemp -d)
  trap 'rm -rf -- "$work"' EXIT
  cp -p "$conf" "$work/original"
  if [[ -n $client ]]; then
    if [[ -f $pw ]]; then cp -p "$pw" "$work/previous"; cp "$pw" "$work/users"; fi
    touch "$work/users"
    htpasswd -B "$work/users" "$user"
    install -m 640 -o root -g www-data "$work/users" "$pw"
  fi
  access_rules "$client" "$pw" > "$work/rules"
  sed -i "/# ruGenesis access begin/,/# ruGenesis access end/{
    /# ruGenesis access begin/r $work/rules
    /# ruGenesis access/b
    d
  }" "$conf"
  if ! apache2ctl configtest || ! systemctl reload apache2; then
    cp -p "$work/original" "$conf"
    if [[ -f $work/previous ]]; then cp -p "$work/previous" "$pw"; elif [[ -n $client ]]; then rm -f "$pw"; fi
    systemctl reload apache2
    die 'Restored the previous settings.'
  fi
  if [[ -n $client ]]; then
    [[ $address != *:* ]] || address="[$address]"
    printf '  Open http://%s/ from %s. Run rugenesis web local to close direct access.\n' "$address" "$client"
  else
    echo '  Local access only. Saved users are kept.'
  fi
)
