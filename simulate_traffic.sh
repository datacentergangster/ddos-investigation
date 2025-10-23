#!/bin/bash

# Simulate 1000 visits test changea
## ask for current domain

echo "=== Simulating 1000 Visits for Testing ==="
echo "Creating test data for domain: 10-69-41-231.qa.plesk.tech"

# Get current date and time for log entries
CURRENT_DATE=$(date "+%d/%b/%Y")
CURRENT_HOUR=$(date "+%H")

# Create the directory structure if it doesn't exist
mkdir -p /var/www/vhosts/system/10-69-41-231.qa.plesk.tech/logs/

# Generate a timestamp for consistent log entries
TIMESTAMP="${CURRENT_DATE}:${CURRENT_HOUR}"

echo "Creating 1000 simulated visits for ${TIMESTAMP}..."

# Create multiple IP addresses to simulate different visitors
declare -a ip_addresses=(
    "192.168.1.10" "192.168.1.11" "192.168.1.12" "192.168.1.13" "192.168.1.14"
    "192.168.1.15" "192.168.1.16" "192.168.1.17" "192.168.1.18" "192.168.1.19"
    "10.0.0.10" "10.0.0.11" "10.0.0.12" "10.0.0.13" "10.0.0.14"
    "172.16.0.10" "172.16.0.11" "172.16.0.12" "172.16.0.13" "172.16.0.14"
)

# Create 1000 simulated log entries
for i in {1..1000}; do
    # Select a random IP from our array
    random_ip_index=$((RANDOM % ${#ip_addresses[@]}))
    ip_address="${ip_addresses[$random_ip_index]}"
    
    # Random user agent for variety
    user_agents=(
        "Mozilla/5.0 (Linux; Android 10; SM-A505U) AppleWebKit/537.36"
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36"
        "Mozilla/5.0 (iPhone; CPU iPhone OS 14_0 like Mac OS X) AppleWebKit/605.1.15"
        "curl/7.64.1"
    )
    
    random_ua_index=$((RANDOM % ${#user_agents[@]}))
    user_agent="${user_agents[$random_ua_index]}"
    
    # Create log entry with consistent timestamp
    log_entry="${ip_address} - - [${TIMESTAMP} +0000] \"GET / HTTP/1.1\" 200 1234 \"-\" \"$user_agent\""
    
    echo "$log_entry" >> /var/www/vhosts/system/10-69-41-231.qa.plesk.tech/logs/access_ssl_log
    
    # Print progress
    if [ $((i % 100)) -eq 0 ]; then
        echo "Generated $i visits..."
    fi
done

echo ""
echo "=== Test Data Generation Complete ==="
echo "Created 1000 simulated visits in:"
echo "/var/www/vhosts/system/10-69-41-231.qa.plesk.tech/logs/access_ssl_log"
echo ""
echo "You can now run your DDoS detection script to verify it works correctly."

# Show sample log entries
echo ""
echo "Sample log entries:"
tail -10 /var/www/vhosts/system/10-69-41-231.qa.plesk.tech/logs/access_ssl_log

# Show file size and line count
echo ""
echo "File information:"
wc -l /var/www/vhosts/system/10-69-41-231.qa.plesk.tech/logs/access_ssl_log
