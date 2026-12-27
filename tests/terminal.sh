#!/usr/bin/env bash
set -euo pipefail
source lib/terminal.bash
focus=0 row=14
actions=(y a q); labels=('Install' 'Advanced' 'Cancel')
blue=''
buttons >/dev/null
for button in 0 1 2; do
  for col in "${left[button]}" "${right[button]}"; do
    event < <(printf '\e[<0;%d;14m' "$col")
    [[ $key == "${actions[button]}" ]]
  done
done
event < <(printf '\e[<0;4;14M')
[[ $key == wait ]]
event < <(printf '\e[<0;4;13m')
[[ $key == wait ]]
event < <(printf '\e[C')
[[ $focus == 1 ]]
event <<< ''
[[ $key == a ]]
event < <(printf '\e')
[[ $key == q ]]
for id in 0 1 2 I E T V S W A U R H Y G C B X L D F P M; do
  grep -Eq "^[[:space:]]*$id\\)" lib/advanced.bash
done
echo 'PASS: mouse hit areas, arrow navigation, Enter, Escape, advanced actions'

source lib/web.bash
[[ $(access_rules '' '') == '        Require local' ]]
rules=$(access_rules 192.0.2.1 /test/passwd)
grep -Fq '<RequireAll>' <<<"$rules"
grep -Fq 'Require valid-user' <<<"$rules"
grep -Fq 'Require ip 192.0.2.1' <<<"$rules"
! grep -Fq 'Require all granted' <<<"$rules" || exit 1
SSH_CONNECTION='192.0.2.1 5000 192.0.2.2 2222' SUDO_USER=demo tunnel_help |
  grep -Fq -- '-p 2222 demo@192.0.2.2'
actions=(a c l w q); labels=('Advanced' 'Check' 'Logs' 'Web' 'Quit')
buttons >/dev/null
event < <(printf '\e[<0;34;14m')
[[ $key == w ]]
echo 'PASS: Web button, local default, authenticated IP access, SSH tunnel'
