#!/usr/bin/env bash
# Incident investigation helper – v1.0 (interactive)
# DatacenterGangster

set -euo pipefail

########## PROMPT FOR VARIABLES #############################################
read -rp "Attack date (DD/Mon/YYYY, e.g. 30/Oct/2017): " ATTACK_DATE
read -rp "How many days of logs to collect? [3] " DAYS_BACK
DAYS_BACK=${DAYS_BACK:-3}
read -rp "Full path to vhost system directory? [/var/www/vhosts/system] " VHOSTDIR
VHOSTDIR=${VHOSTDIR:-/var/www/vhosts/system}
##############################################################################

WORKDIR='/root/inv'   # Where to stage the data (kept hard-coded)

# Safety checks
[[ $EUID -ne 0 ]] && { echo "Run as root."; exit 1; }
command -v ssh >/dev/null 2>&1 || { echo "SSH client not found."; exit 1; }
[[ ! -d "$VHOSTDIR" ]] && { echo "$VHOSTDIR does not exist."; exit 1; }

echo "[*] Creating workspace …"
mkdir -p "$WORKDIR"
cd "$WORKDIR"

echo "[*] Re-creating per-domain directories …"
for d in "$VHOSTDIR"/*; do
    [[ -d "$d" ]] || continue
    bn=$(basename "$d")
    mkdir -p "$bn"
done

echo "[*] Copying log files from the last $DAYS_BACK days …"
for d in "$VHOSTDIR"/*; do
    [[ -d "$d" ]] || continue
    bn=$(basename "$d")
    find "$d" -type f -mtime -"$DAYS_BACK" -exec cp -a -- '{}' "$WORKDIR/$bn/" \;
done

echo "[*] Uncompressing .gz files …"
find "$WORKDIR" -type f -name '*.gz' -print0 | xargs -0 -n1 gunzip

echo "[*] Removing statistics & config artifacts …"
find "$WORKDIR" -type f \( -name '*.conf' -o -name '*.png' \
    -o -name '*webalizer*' -o -name '*webstat*' -o -name '*.html' \) -delete

echo "[*] Extracting entries for $ATTACK_DATE …"
for d in */; do
    [[ -d "$d" ]] || continue
    grep -rh "^\[${ATTACK_DATE}" "$d" > "${d%/}.accessed" 2>/dev/null || true
done

echo "[*] Top log files by size:"
ls -laS *.accessed 2>/dev/null | head

echo "[*] Top source IPs:"
cut -d ' ' -f 1 *.accessed 2>/dev/null \
    | sort -n | uniq -c | sort -nr | head -20

echo "[*] Done. Investigate:"
echo "  - Largest *.accessed files"
echo "  - IPs shown above"
echo "  - Example to see which vhosts an IP hit:"
echo "    grep -rc '203.0.113.2' $WORKDIR/*/* | sort -t: -k2 -n"