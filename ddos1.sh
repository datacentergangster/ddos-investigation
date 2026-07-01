#!/bin/bash
# DDoS diagnosis per https://support.plesk.com/hc/en-us/articles/12377282594199
set -u

SAVE_OUTPUT=false
LOG_FILE="$(pwd)/ddos_realtime_$(date +%Y%m%d_%H%M%S).log"

while [[ $# -gt 0 ]]; do
    case $1 in
        -s|--save) SAVE_OUTPUT=true ;;
        -h|--help) echo "Usage: $0 [-s|--save]"; exit 0 ;;
    esac
    shift
done

out() {
    if $SAVE_OUTPUT; then tee -a "$LOG_FILE"; else cat; fi
}

read -rp "Date (DD/Mon/YYYY, e.g. 24/Jan/2022): " TARGET_DATE
if ! [[ $TARGET_DATE =~ ^[0-3][0-9]/(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)/20[0-9]{2}$ ]]; then
    echo "Invalid date format (month is case-sensitive, day zero-padded)"; exit 1
fi

read -rp "Hour HH (optional, Enter for full day): " TARGET_HOUR
if [ -n "$TARGET_HOUR" ]; then
    if ! [[ $TARGET_HOUR =~ ^[0-9]{1,2}$ ]] || [ "$TARGET_HOUR" -gt 23 ]; then
        echo "Invalid hour"; exit 1
    fi
    printf -v TARGET_HOUR '%02d' "$((10#$TARGET_HOUR))"
    PATTERN="$TARGET_DATE:$TARGET_HOUR"
else
    PATTERN="$TARGET_DATE:"
fi

{
echo "1. Established connections to :80/:443 by peer IP:"
ss -Htan state established '( sport = :80 or sport = :443 )' \
    | awk '{print $4}' | sed 's/:[0-9]*$//' | sort | uniq -c | sort -nr | head -20

SYN_COUNT=$(ss -Htan state syn-recv | wc -l)
echo "2. SYN_RECV connections: $SYN_COUNT"

if [ "$SYN_COUNT" -gt 0 ]; then
    echo "3. Target (local) IPs in SYN_RECV:"
    ss -Htan state syn-recv | awk '{print $3}' | sed 's/:[0-9]*$//' | sort | uniq -c | sort -n
fi

echo "4. Requests per vhost for $PATTERN"
cd /var/www/vhosts/system || { echo "vhosts/system not found"; exit 1; }

for i in */; do
    i=${i%/}
    total=0
    found=false
    for f in "$i/logs/access_log" "$i/logs/access_ssl_log"; do
        [ -f "$f" ] || continue
        found=true
        c=$(grep -c "$PATTERN" "$f")
        total=$((total + c))
    done
    $found && echo "$i $total"
done | sort -k2 -rn | head -20

echo "Note: only live logs checked. For dates before the last rotation, use zgrep on"
echo "access_ssl_log.processed*.gz or follow the 'finished attack' KB section."
} | out

$SAVE_OUTPUT && echo "Saved to: $LOG_FILE"