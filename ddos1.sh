#!/bin/bash

# For real time attack as per First Sections of https://support.plesk.com/hc/en-us/articles/12377282594199-How-to-diagnose-a-DoS-DDoS-attack-and-find-websites-under-attack-on-a-Plesk-server

# Usage: ./ddos_realtime.sh [options]

# Get current directory for saving files
CURRENT_DIR="$(pwd)"
LOG_FILE="$CURRENT_DIR/ddos_realtime_$(date +%Y%m%d_%H%M%S).log"

# Default options
VERBOSE=false
SAVE_OUTPUT=false

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -v|--verbose)
            VERBOSE=true
            shift
            ;;
        -s|--save)
            SAVE_OUTPUT=true
            shift
            ;;
        -h|--help)
            echo "Usage: $0 [options]"
            echo "Options:"
            echo "  -v, --verbose    Verbose output"
            echo "  -s, --save       Save output to log file"
            echo "  -h, --help       Show this help message"
            exit 0
            ;;
        *)
            shift
            ;;
    esac
done

# Function to log output
log_output() {
    if [ "$VERBOSE" = true ] || [ "$SAVE_OUTPUT" = true ]; then
        echo "$*" | tee -a "$LOG_FILE"
    else
        echo "$*"
    fi
}

# Ask user for date
echo "=== DDoS Real-time Detection ==="
read -p "Enter date in DD/MON/YYYY format (e.g., 24/Jan/2022): " TARGET_DATE

if [ -z "$TARGET_DATE" ]; then
    echo "Error: Date is required"
    exit 1
fi

# Ask user for hour (optional)
read -p "Enter hour in HH format (e.g., 20) - press Enter for 24-hour analysis: " TARGET_HOUR

# Get source IP addresses and numbers of connections
log_output "1. Analyzing established connections..."
SOURCE_IPS=$(ss -tan state established | grep ":80\|:443" | awk '{print $4}' | cut -d':' -f1 | sort -n | uniq -c | sort -nr)
if [ -n "$SOURCE_IPS" ]; then
    echo "$SOURCE_IPS"
else
    log_output "No established connections found."
fi

# Check SYN_RECV connections
log_output "2. Checking SYN_RECV connections (possible syn-flood)..."
SYN_RECV_COUNT=$(ss -tan state syn-recv | wc -l)
echo "SYN_RECV connections: $SYN_RECV_COUNT"

# Find target IP address under attack (if SYN_RECV exists)
# Use ss instead of netstat if netstat is not available
if [ "$SYN_RECV_COUNT" -gt 0 ]; then
    log_output "3. Finding target IP addresses under attack (SYN_RECV)..."
    
    # Try netstat first, fall back to ss if netstat not found
    if command -v netstat >/dev/null 2>&1; then
        TARGET_IPS=$(netstat -lpan | grep SYN_RECV | awk '{print $4}' | cut -d: -f1 | sort | uniq -c | sort -nk 1)
    else
        # Use ss command as alternative
        TARGET_IPS=$(ss -tan state syn-recv | awk '{print $4}' | cut -d: -f1 | sort | uniq -c | sort -nk 1)
    fi
    
    if [ -n "$TARGET_IPS" ]; then
        echo "$TARGET_IPS"
    else
        log_output "No target IPs found in SYN_RECV state."
    fi
fi

# Analyze requests for the specified date
log_output "4. Analyzing requests for date: $TARGET_DATE"

# Determine time range (24 hours if no hour specified)
if [ -z "$TARGET_HOUR" ]; then
    # 24-hour analysis
    log_output "Analyzing 24-hour period for $TARGET_DATE"
    TIME_RANGE="$TARGET_DATE:"
else
    # Specific hour analysis
    log_output "Analyzing hour $TARGET_HOUR for $TARGET_DATE"
    TIME_RANGE="${TARGET_DATE}:${TARGET_HOUR}"
fi

# Create temporary file for requests analysis in current directory
tmp_file="$CURRENT_DIR/requests_$(date +%s).tmp"

log_output "5. Analyzing access logs..."

# Check if directory exists before cd
if [ ! -d "/var/www/vhosts/system" ]; then
    log_output "Error: /var/www/vhosts/system directory not found"
    echo "Please ensure you're running this script on the correct server with the required directory structure."
    exit 1
fi

# Change directory safely with error handling
if ! cd /var/www/vhosts/system 2>/dev/null; then
    log_output "Error: Cannot change to /var/www/vhosts/system directory"
    exit 1
fi

log_output "Current directory: $(pwd)"

# Initialize counter for processed domains
processed_count=0

for i in *; do 
    if [ -d "$i" ] && [ -f "$i/logs/access_ssl_log" ]; then
        echo -n "$i "; 
        if [ -z "$TARGET_HOUR" ]; then
            # 24-hour analysis - match the date with any hour using more robust pattern
            result=$(grep -c "$TARGET_DATE:" "$i/logs/access_ssl_log" 2>/dev/null)
            echo "$result"
        else
            # Specific hour analysis
            result=$(grep -c "$TIME_RANGE" "$i/logs/access_ssl_log" 2>/dev/null)
            echo "$result"
        fi
        ((processed_count++))
    fi
done > "$tmp_file"

# Display results
log_output "6. Results (processed $processed_count domains):"
echo ""
log_output "Top domains by request count:"
if [ -f "$tmp_file" ] && [ -s "$tmp_file" ]; then
    cat "$tmp_file" | sort -k 2 -r -n | head
else
    log_output "No results found or temporary file is empty."
fi

# # Clean up temporary file automatically
# if [ -f "$tmp_file" ]; then
#     rm -f "$tmp_file"
#     log_output "Temporary file cleaned up automatically."
# fi

log_output "=== Process completed ==="
log_output "Output saved to: $LOG_FILE"

echo ""
echo "=== Process completed ==="
echo "All output has been saved to: $LOG_FILE"