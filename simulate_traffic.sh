#!/bin/bash
# Create 5 test domains in Plesk, then simulate traffic for DDoS-detection testing.
set -u

VISITS_PER_DOMAIN=1000
NUM_DOMAINS=5

echo "=== Plesk DDoS Test Harness ==="

# --- Preconditions -----------------------------------------------------------
if ! command -v plesk >/dev/null 2>&1; then
    echo "ERROR: plesk CLI not found. Run this on a Plesk server as root."
    exit 1
fi
if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: must run as root."
    exit 1
fi

# Pick a service plan (subscription --create needs one). Take the first listed.
SERVICE_PLAN=$(plesk bin service_plan --list | head -1)
if [ -z "$SERVICE_PLAN" ]; then
    echo "ERROR: no service plans found. Create one in Plesk first."
    exit 1
fi
echo "Using service plan: $SERVICE_PLAN"

# Unique suffix so re-runs don't collide.
SUFFIX=$(date +%s)
BASE="ddostest"
declare -a DOMAINS=()

# --- 1. Create 5 domains -----------------------------------------------------
echo ""
echo "--- Creating $NUM_DOMAINS domains ---"
for n in $(seq 1 "$NUM_DOMAINS"); do
    domain="${BASE}${n}-${SUFFIX}.local"
    user="dt${n}${SUFFIX}"
    # username max 32 chars, keep it short
    user="${user:0:32}"
    pass="Tt$(openssl rand -base64 12 | tr -dc 'A-Za-z0-9')Aa1!"

    echo -n "Creating $domain ... "
    if plesk bin subscription --create "$domain" \
        -owner admin \
        -service-plan "$SERVICE_PLAN" \
        -login "$user" \
        -passwd "$pass" \
        -ip "$(plesk bin ipmanage --list | awk 'NR==1{print $1}')" \
        >/dev/null 2>&1; then
        echo "ok"
        DOMAINS+=("$domain")
    else
        echo "FAILED (may already exist or plan/IP issue), skipping"
    fi
done

if [ "${#DOMAINS[@]}" -eq 0 ]; then
    echo "ERROR: no domains created. Aborting traffic simulation."
    exit 1
fi

echo "Created: ${DOMAINS[*]}"

# --- 2. Traffic simulation ---------------------------------------------------
CURRENT_DATE=$(date "+%d/%b/%Y")
CURRENT_HOUR=$(date "+%H")
TIMESTAMP="${CURRENT_DATE}:${CURRENT_HOUR}:$(date +%M):$(date +%S) +0000"
# Grep-facing token your detector matches: [DD/Mon/YYYY:HH
GREP_TOKEN="[${CURRENT_DATE}:${CURRENT_HOUR}"

ip_addresses=(
    192.168.1.10 192.168.1.11 192.168.1.12 192.168.1.13 192.168.1.14
    10.0.0.10 10.0.0.11 10.0.0.12 10.0.0.13 10.0.0.14
    172.16.0.10 172.16.0.11 172.16.0.12 172.16.0.13 172.16.0.14
    203.0.113.5 203.0.113.6 198.51.100.7 198.51.100.8 2001:db8::1
)
user_agents=(
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36"
    "Mozilla/5.0 (iPhone; CPU iPhone OS 14_0 like Mac OS X) AppleWebKit/605.1.15"
    "curl/7.64.1"
    "Mozilla/5.0 (compatible; monitoring360bot/1.1; +https://app.360monitoring.com/bot.html)"
)
paths=("/" "/index.php" "/wp-login.php" "/admin/" "/api/v1/status")

echo ""
echo "--- Generating $VISITS_PER_DOMAIN visits per domain at $GREP_TOKEN ---"

# Make one domain the clear "attacker target" so the detector has a winner.
TARGET_DOMAIN="${DOMAINS[0]}"

for domain in "${DOMAINS[@]}"; do
    log_dir="/var/www/vhosts/system/${domain}/logs"
    log_file="${log_dir}/access_ssl_log"
    mkdir -p "$log_dir"

    # Skew volume: target gets full count, others get a fraction.
    if [ "$domain" = "$TARGET_DOMAIN" ]; then
        count="$VISITS_PER_DOMAIN"
    else
        count=$((VISITS_PER_DOMAIN / (RANDOM % 8 + 2)))
    fi

    echo -n "  $domain -> $count lines ... "
    {
        for ((i=1; i<=count; i++)); do
            ip="${ip_addresses[RANDOM % ${#ip_addresses[@]}]}"
            ua="${user_agents[RANDOM % ${#user_agents[@]}]}"
            path="${paths[RANDOM % ${#paths[@]}]}"
            printf '%s - - [%s] "GET %s HTTP/1.1" 200 1234 "-" "%s"\n' \
                "$ip" "$TIMESTAMP" "$path" "$ua"
        done
    } >> "$log_file"
    # Plesk logs are owned by root:<vhost group>; keep root-writable, that's fine for test
    echo "done"
done

echo ""
echo "=== Complete ==="
echo "Target domain (highest volume): $TARGET_DOMAIN"
echo "Detector grep token: $GREP_TOKEN"
echo ""
echo "Run your detector and enter date '${CURRENT_DATE}' and hour '${CURRENT_HOUR}'."
echo ""
echo "Cleanup when done:"
for domain in "${DOMAINS[@]}"; do
    echo "  plesk bin subscription --remove $domain"
done