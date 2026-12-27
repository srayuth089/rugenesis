# Terminal events use xterm's SGR mouse protocol, supported by tmux.
screen_on() {
  saved=$(stty -g)
  stty -echo -icanon min 1 time 0
  printf '\e[?1049h\e[?25l\e[?1000h\e[?1006h\e[2J\e[H'
  trap screen_off EXIT
  trap 'exit 130' INT TERM HUP
}
screen_off() {
  printf '\e[?1006l\e[?1000l\e[0m\e[?25h\e[?1049l'
  stty "$saved" || :
  trap - EXIT INT TERM HUP
}
buttons() {
  local col=3 i label style
  left=(); right=()
  printf '\e[%s;1H\e[2K  ' "$row"
  for i in "${!labels[@]}"; do
    label=" ${labels[i]} "
    style=$blue
    if ((focus==i)); then
      style=$'\e[1;7m'
      [[ -z $blue ]] || style=$'\e[1;38;5;16;48;5;86m'
    fi
    left[i]=$col
    right[i]=$((col+${#label}-1))
    printf '%s%s\e[0m  ' "$style" "$label"
    col=$((col+${#label}+2))
  done
}
event() {
  local seq='' ch i mx my
  key=''
  IFS= read -rsn1 -t 2 key || { key=wait; return 0; }
  case "$key" in
    '') key=${actions[focus]}; return 0 ;;
    $'\t') focus=$(((focus+1)%${#actions[@]})); key=wait; return 0 ;;
    $'\e') ;;
    *) return 0 ;;
  esac
  key=wait
  while ((${#seq}<32)) && IFS= read -rsn1 -t 0.15 ch; do
    seq+=$ch
    [[ $ch =~ [A-Za-z~] ]] && break
  done
  case "$seq" in
    '[A'|'[D') focus=$(((focus+${#actions[@]}-1)%${#actions[@]})) ;;
    '[B'|'[C') focus=$(((focus+1)%${#actions[@]})) ;;
    '') key=q ;;
    *)
      if [[ $seq =~ ^\[\<0\;([0-9]{1,5})\;([0-9]{1,5})m$ ]]; then
        mx=$((10#${BASH_REMATCH[1]})); my=$((10#${BASH_REMATCH[2]}))
        if ((my==row)); then
          for i in "${!left[@]}"; do
            if ((mx>=left[i] && mx<=right[i])); then key=${actions[i]}; break; fi
          done
        fi
      fi ;;
  esac
  return 0
}
review() {
  local row=14 focus=0 key saved rows cols
  local -a labels=('Install' 'Advanced' 'Cancel') actions=(y a q) left right
  if [[ ${yes:-} == true || ${plan:-} == true || ! -t 0 || ! -t 1 || ${TERM:-dumb} == dumb ]]; then
    show_plan
    [[ ${plan:-} != true ]] || exit 0
    confirm 'Install now?'
    return
  fi
  screen_on
  while :; do
    read -r rows cols < <(stty size)
    printf '\e[H'
    if ((rows<16 || cols<48)); then
      printf '\e[2JResize to 48 x 16 or press q'
      IFS= read -rsn1 -t 1 key || continue
      if [[ $key == q ]]; then exit 0; fi
      continue
    fi
    show_plan
    buttons
    printf '\e[16;1H  %sClick or use arrows and Enter. Esc cancels.%s\e[J' "$dim" "$reset"
    event
    case "$key" in
      y|Y) screen_off; return 0 ;;
      a|A) screen_off; advanced ;;
      n|N|q|Q) exit 0 ;;
    esac
  done
}
