#!/bin/bash
# DDoS post-incident investigation (part 2), per
# https://support.plesk.com/hc/en-us/articles/12377282594199
# Copies logs OUT of production into /root/inv, then analyzes offenders.
set -u

VHOSTS="/var/www/vhosts/system"
INV="/root/inv"
DAYS=3

echo "=== DDoS Post-Incident Investigation ==="

# --- Preconditions -----------------------------------------------------------
if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: must run as root."
    exit 1
fi
if [ ! -d "$VHOSTS" ]; then
    echo "ERROR: $VHOSTS not found. Run on a Plesk server."
    exit 1
fi

read -rp "Attack date (DD/Mon/YYYY, e.g. 30/Oct/2017): " ATTACK_DATE
if ! [[ $ATTACK_DATE =~ ^[0-3][0-9]/(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)/20[0-9]{2}$ ]]; then
    echo "Invalid date format (month case-sensitive, day zero-padded)."
    exit 1
fi

read -rp "Days of logs to collect [${DAYS}]: " d
DAYS="${d:-$DAYS}"

# --- Guard against clobbering a previous run ---------------------------------
if [ -e "$INV" ]; then
    echo "WARNING: $INV already exists."
    read -rp "Remove it and start fresh? [y/N]: " ans
    case "$ans" in
        y|Y) rm -rf "$INV" ;;
        *)   echo "Aborting to avoid mixing runs."; exit 1 ;;
    esac
fi

# --- 2. Create investigation environment -------------------------------------
echo ""
echo "--- Building $INV (copy, not move: production untouched) ---"
mkdir -p "$INV"
cd "$VHOSTS" || exit 1
for i in */; do
    i=${i%/}
    mkdir -p "$INV/$i"
done

# --- 3. Populate with recent log files ---------------------------------------
echo "--- Copying files modified in last $DAYS day(s) ---"
for i in */; do
    i=${i%/}
    # -a preserves timestamps/ownership; copy only regular files
    find "$i" -mtime -"$DAYS" -type f -exec cp -a {} "$INV/$i/" \; 2>/dev/null
done

# --- 4. Decompress rotated logs ----------------------------------------------
echo "--- Decompressing .gz ---"
find "$INV" -type f -name '*.gz' -exec gunzip -f {} \; 2>/dev/null

# --- 5. Strip non-log noise (stats, configs, images, html) -------------------
echo "--- Removing stats/config/image/html files ---"
find "$INV" -type f \( \
    -name '*.conf' -o -name '*.png' -o -name '*.jpg' -o \
    -name '*webalizer*' -o -name '*webstat*' -o -name '*.html' \
    \) -delete 2>/dev/null

# --- 6. Extract attack-day entries per domain --------------------------------
echo "--- Extracting entries for [$ATTACK_DATE ---"
cd "$INV" || exit 1
for i in */; do
    i=${i%/}
    # -h suppress filename prefix, anchor on the '[' opening the timestamp field
    grep -rh "\[$ATTACK_DATE" "./$i" > "${i}.accessed" 2>/dev/null
    # drop empty result files so the size sort is meaningful
    [ -s "${i}.accessed" ] || rm -f "${i}.accessed"
done

if ! ls ./*.accessed >/dev/null 2>&1; then
    echo "No log entries found for $ATTACK_DATE in the last $DAYS day(s) of logs."
    echo "Either the date is outside the collected window or nothing was logged."
    exit 0
fi

# --- 7. Rank domains by attack-day volume ------------------------------------
echo ""
echo "=== Domains by attack-day log size (largest = most targeted) ==="
ls -laS ./*.accessed | awk '{print $5, $NF}'

# --- 8. Most active source IPs across all attack-day entries -----------------
echo ""
echo "=== Top source IPs on $ATTACK_DATE ==="
cut -f1 -d' ' ./*.accessed | sort | uniq -c | sort -nr | head -20

# --- 9. (Optional) Reverse lookup: which domains a given IP hit --------------
echo ""
read -rp "Enter a suspect IP to map its target domains (Enter to skip): " SUSPECT_IP
if [ -n "$SUSPECT_IP" ]; then
    echo "--- Domains hit by $SUSPECT_IP (count:file) ---"
    # fixed-string match so dots aren't treated as regex wildcards
    grep -rcF "$SUSPECT_IP" "$INV"/*/* 2>/dev/null | grep -v ':0$' | sort -t: -k2 -n
fi

echo ""
echo "=== Done ==="
echo "Investigation data: $INV"
echo "Per-domain attack-day extracts: $INV/*.accessed"