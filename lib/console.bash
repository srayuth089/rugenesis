# Read-only dashboard. No polling or resident process once the user quits.
sample() {
  local tag usr nice sys idle wait irq si steal rest total delta pct=0
  read -r tag usr nice sys idle wait irq si steal rest </proc/stat
  total=$((usr+nice+sys+idle+wait+irq+si+steal))
  idle=$((idle+wait)); delta=$((total-prev))
  if ((prev && delta>0)); then pct=$((100 - 100*(idle-last_idle)/delta)); fi
  prev=$total; last_idle=$idle
  ((pct<0)) && pct=0
  ((pct>100)) && pct=100
  history+="${levels:pct*7/100:1}"
  history=${history: -28}
  read -r used mem < <(awk '/^MemTotal:/{m=$2} /^MemAvailable:/{printf "%d %d\n",(m-$2)/1024,m/1024}' /proc/meminfo)
  load=$pct
}
dashboard() (
  if [[ ! -t 0 || ! -t 1 || ${TERM:-dumb} == dumb ]]; then status; return; fi
  local prev=0 last_idle=0 levels=▁▂▃▄▅▆▇█ history='                            '
  local used mem load key cmd rows cols rt site rpc disk server info text tip='' n=0
  local green='' warn='' violet='' line=''
  if [[ -n $blue ]]; then green=$'\e[38;5;85m'; warn=$'\e[38;5;215m'; violet=$'\e[38;5;147m'; fi
  server=$(hostname -s)
  [[ ! -r $root/base ]] || read -r base < "$root/base"
  rt=$(rtorrent -h 2>/dev/null | awk 'NR==1 {print $NF}') || rt=unknown
  site=$(active_web) || site=unknown
  site=${site##*/ruTorrent-}
  local saved row focus=0
  local -a actions=(a c l w q) labels=('Advanced' 'Check' 'Logs' 'Web' 'Quit') left right
  screen_on
  while :; do
    read -r rows cols < <(stty size)
    if ((rows<16 || cols<44)); then
      printf '\e[2J\e[HResize to 44 x 16 or press q'
      IFS= read -rsn1 -t 1 key || continue
      [[ $key != q ]] || exit 0
      continue
    fi
    sample
    if (( n%3 == 0 )); then
      disk=$(df -hP "$base" 2>/dev/null | awk 'NR==2 {print $4}') || disk='?'
      rpc="${warn}●  Check connection${reset}"
      if systemctl is-active --quiet rtorrent && systemctl is-active --quiet apache2 && [[ -S $socket ]]; then
        rpc="${green}●  Running${reset}"
        if (( EUID==0 )); then
          if ! runuser -u www-data -- bash -c '[[ -w $1 ]]' _ "$socket"; then rpc="${warn}●  RPC access denied${reset}"; fi
        fi
      fi
    fi
    n=$((n+1))
    printf -v line '%*s' "$(( cols>92 ? 88 : cols>10 ? cols-5 : 3 ))" ''
    line=${line// /─}
    text=$(
      printf '\n  %s✦  ruGenesis%s  %sv%s%s     %s\n' "$blue" "$reset" "$dim" "$version" "$reset" "$rpc"
      if ((rows>=18 && cols>=58)); then
        printf '  %s%s  ·  %s  ·  %s%s\n' "$dim" "$server" "$PRETTY_NAME" "$(uname -m)" "$reset"
        printf '  %s%s%s\n' "$dim" "$line" "$reset"
        printf '\n  %sCPU%s   %3d%%    %s%s%s\n' "$blue" "$reset" "$load" "$blue" "$history" "$reset"
        printf '  %sRAM%s   %3d%%    %d / %d MiB     %sFree%s  %s\n\n' "$violet" "$reset" "$((used*100/mem))" "$used" "$mem" "$green" "$reset" "$disk"
      fi
      printf '  %srTorrent%s %-11s %sruTorrent%s %s\n' "$white" "$reset" "${rt%.}" "$white" "$reset" "$site"
      printf '  %s%s%s\n' "$blue" "$base/download" "$reset"
      printf '  Web   http://127.0.0.1/  ·  w for access\n'
      if ((rows>=21 && cols>=58)); then
        printf '\n  %s%s%s\n' "$dim" "$line" "$reset"
        printf '  %s/c%s  Check setup     %s/l%s  Service log     %s/a%s  Advanced\n' "$blue" "$reset" "$blue" "$reset" "$blue" "$reset"
      fi
      printf '\n  %s›%s  %s\n' "$blue" "$reset" "${tip:-Press / for commands}"
      printf '  %sClick or use arrows  ·  q to quit%s' "$dim" "$reset"
    )
    printf '\e[H%s\e[K\e[J' "${text//$'\n'/$'\e[K\n'}"
    row=$((rows-1))
    buttons
    event
    if [[ $key == wait ]]; then continue; fi
    cmd=$key
    if [[ $key == / ]]; then
      printf '\e[?1006l\e[?1000l\e[%s;1H\e[J' "$((rows-4))"
      printf '\n\n  %s/check   /logs   /web   /advanced   /repair   /quit%s\n  › /' "$blue" "$reset"
      printf '\e[?25h'; IFS= read -re cmd || exit 0; printf '\e[?25l'
      printf '\e[?1000h\e[?1006h'
      [[ -n $cmd ]] || continue
    fi
    case "$cmd" in
      q|quit) exit 0 ;;
      ''|a|advanced|menu)
        screen_off
        "$0" advanced || :
        screen_on; n=0 ;;
      c|check|l|logs|repair|w|web)
        [[ $cmd != w ]] || cmd=web
        [[ $cmd != c ]] || cmd=check
        [[ $cmd != l ]] || cmd=logs
        screen_off
        "$0" "$cmd" || printf '\n  %sCommand did not complete.%s\n' "$warn" "$reset"
        read -r -p '  Enter  Back  ' info || exit 0
        screen_on; n=0 ;;
      '?'|help) tip='c  Check    l  Logs    w  Web    a  Advanced    q  Quit' ;;
      *) tip='Press / for commands' ;;
    esac
  done
)
