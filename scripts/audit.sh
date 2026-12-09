#!/usr/bin/env bash
set -uo pipefail
export LC_ALL=C

PASS=0
FAIL=0

check() {
    local desc="$1" expected="$2" actual="$3"
    if [[ "$actual" == "$expected" ]]; then
        echo "[OK] $desc"
        ((PASS+=1))
    else
        echo "[FAIL] $desc: expected=$expected actual=$actual"
        ((FAIL+=1))
    fi
}

sudo -v || exit 1
SSH_CONFIG=$(sudo /usr/sbin/sshd -T) || exit 1
UFW_STATUS=$(sudo ufw status verbose) || exit 1

echo "Audit: $(hostname -f), $(date '+%Y-%m-%d %H:%M')"

echo "[1] SSH"
check "Root login disabled" "no" \
    "$(awk '$1=="permitrootlogin"{print $2}' <<< "$SSH_CONFIG")"

check "Password login disabled" "no" \
    "$(awk '$1=="passwordauthentication"{print $2}' <<< "$SSH_CONFIG")"

PORTS=$(awk '$1=="port"{print $2}' <<< "$SSH_CONFIG")
NONSTANDARD=no
if [[ -n "$PORTS" ]] && ! grep -qx '22' <<< "$PORTS"; then
    NONSTANDARD=yes
fi
check "SSH ports exclude 22" "yes" "$NONSTANDARD"

check "MaxAuthTries equals 3" "3" \
    "$(awk '$1=="maxauthtries"{print $2}' <<< "$SSH_CONFIG")"

echo "[2] Firewall"
check "UFW active" "active" \
    "$(awk '/^Status:/{print $2}' <<< "$UFW_STATUS")"

check "Default incoming policy deny" "deny" \
    "$(sed -n 's/^Default: \([^ ]*\) (incoming).*/\1/p' <<< "$UFW_STATUS")"

echo "[3] Users"
awk -F: '$3>=1000 && $3<65534 {
    printf "  %s (uid=%s)\n", $1, $3
}' /etc/passwd


echo "[4] Web server"
check "Nginx active" "active" "$(systemctl is-active nginx)"

NGINX_OK=no
if sudo nginx -t; then NGINX_OK=yes; fi
check "Nginx configuration valid" "yes" "$NGINX_OK"

CERT_SECONDS="${CERT_MIN_SECONDS:-2592000}"
CERT_OK=no
if openssl x509 -in /etc/ssl/certs/devops.crt \
    -noout -checkend "$CERT_SECONDS"; then
    CERT_OK=yes
fi
check "Certificate validity threshold" "yes" "$CERT_OK"

PERMISSIONS_OK=yes
if WRITABLE=$(find /var/www/devops-site -perm -o+w); then
    [[ -z "$WRITABLE" ]] || PERMISSIONS_OK=no
else
    PERMISSIONS_OK=no
fi
KEY_MODE=$(sudo stat -c '%a' /etc/ssl/private/devops.key) ||
    PERMISSIONS_OK=no
[[ "$KEY_MODE" == "600" ]] || PERMISSIONS_OK=no
check "Site and private key permissions" "yes" "$PERMISSIONS_OK"


echo "[5] Containerization"

check "Docker active" "active" "$(systemctl is-active docker)"

DB_HEALTH=$(docker inspect -f '{{.State.Health.Status}}' app-db-1 2>/dev/null) || DB_HEALTH=missing
check "PostgreSQL healthy" "healthy" "$DB_HEALTH"

PORTS_OK=yes
if SOCKETS=$(sudo ss -H -tln); then
    BAD_PORTS=$(awk '$4 ~ /:(5000|5432)$/ && $4 !~ /^127[.]0[.]0[.]1:/ {print $4}' <<< "$SOCKETS")
    [[ -z "$BAD_PORTS" ]] || PORTS_OK=no
else
    PORTS_OK=no
fi
check "Application and database ports restricted" "yes" "$PORTS_OK"

ENV_MODE=$(stat -c '%a' /home/devops/app/.env 2>/dev/null) || ENV_MODE=missing
check "Environment file permissions" "600" "$ENV_MODE"

echo "Passed: $PASS; failed: $FAIL"
if [[ "$FAIL" -eq 0 ]]; then
    exit 0
else
    exit 1
fi
