#!/usr/bin/env bash
set -uo pipefail
PASS=0; FAIL=0
check() {
  local desc="$1" expected="$2" actual="$3"
  if [[ "$actual" == "$expected" ]]; then
    printf '  [OK] %s\n' "$desc"; ((PASS++))
  else
    printf '  [FAIL] %s (expected: %s; actual: %s)\n' "$desc" "$expected" "$actual"; ((FAIL++))
  fi
}
echo "Configuration audit: $(hostname -f), $(date '+%Y-%m-%d %H:%M')"
echo '[1] SSH service'
config=$(sudo sshd -T)
check 'Root login disabled' no "$(awk '/^permitrootlogin/{print $2}' <<< "$config")"
check 'Password authentication disabled' no "$(awk '/^passwordauthentication/{print $2}' <<< "$config")"
port=$(awk '/^port/{print $2; exit}' <<< "$config")
check 'SSH port differs from 22' yes "$(if [[ "$port" =~ ^[0-9]+$ && "$port" != 22 ]]; then echo yes; else echo no; fi)"
check 'MaxAuthTries equals 3' 3 "$(awk '/^maxauthtries/{print $2}' <<< "$config")"
echo '[2] Firewall'
firewall=$(sudo env LC_ALL=C ufw status verbose)
check 'Firewall active' active "$(awk '/^Status:/{print $2}' <<< "$firewall")"
check 'Incoming policy deny' deny "$(awk '/^Default:/{print $2}' <<< "$firewall")"
echo '[3] User accounts'
awk -F: '$3>=1000 && $3<65534 {printf "    %s (uid=%s)\n",$1,$3}' /etc/passwd
printf 'Passed: %s, failed: %s\n' "$PASS" "$FAIL"
[[ $FAIL -eq 0 ]] && exit 0 || exit 1
