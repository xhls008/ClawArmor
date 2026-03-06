#!/usr/bin/env bash
# ClawArmor - OpenClaw Log Monitor & Alert Script
# Usage: bash monitor.sh [--daemon]
# Monitors OpenClaw gateway logs for suspicious activity

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

LOG_FILE="${OPENCLAW_LOG:-/var/log/openclaw/gateway.log}"
ALERT_LOG="/var/log/openclaw/alerts.log"
DAEMON_MODE=false

if [ "${1:-}" = "--daemon" ]; then
    DAEMON_MODE=true
fi

# Alert patterns and their severity
declare -A ALERT_PATTERNS=(
    # Authentication
    ["auth.*fail"]="HIGH:Authentication failure detected"
    ["auth.*bypass"]="CRITICAL:Authentication bypass attempt"
    ["token.*invalid"]="MEDIUM:Invalid token used"
    ["token.*expired"]="LOW:Expired token used"

    # Command injection indicators
    ["config\.apply"]="HIGH:Configuration change via API"
    ["cliPath"]="CRITICAL:cliPath modification attempt (CVE-2026-25593)"
    ["exec\.approvals\.set.*off"]="CRITICAL:Exec approval disabled"
    ["tools\.exec\.host.*gateway"]="CRITICAL:Sandbox escape attempt"

    # WebSocket security
    ["websocket.*origin.*mismatch"]="HIGH:Cross-site WebSocket hijack attempt (ClawJacked)"
    ["websocket.*unexpected"]="MEDIUM:Unexpected WebSocket connection"

    # Suspicious execution
    ["exec.*rm\s+-rf"]="CRITICAL:Destructive command execution"
    ["exec.*curl.*\|.*bash"]="CRITICAL:Pipe-to-shell execution"
    ["exec.*wget.*\|.*sh"]="CRITICAL:Pipe-to-shell execution"
    ["exec.*/etc/shadow"]="CRITICAL:Credential file access"
    ["exec.*\.ssh/"]="HIGH:SSH key access"
    ["exec.*nc\s+-e"]="CRITICAL:Reverse shell execution"

    # Skill-related
    ["skill\.install"]="MEDIUM:New skill installed"
    ["skill.*malicious"]="CRITICAL:Malicious skill detected"
    ["elevated.*enable"]="HIGH:Elevated mode enabled"

    # Data exfiltration indicators
    ["dns.*exfil"]="CRITICAL:DNS exfiltration detected"
    ["outbound.*large"]="MEDIUM:Large outbound data transfer"
)

alert() {
    local SEVERITY="$1"
    local MESSAGE="$2"
    local LINE="$3"
    local TIMESTAMP
    TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

    case "$SEVERITY" in
        CRITICAL) COLOR="$RED" ;;
        HIGH)     COLOR="$RED" ;;
        MEDIUM)   COLOR="$YELLOW" ;;
        LOW)      COLOR="$YELLOW" ;;
        *)        COLOR="$NC" ;;
    esac

    local ALERT_MSG="[$TIMESTAMP] [$SEVERITY] $MESSAGE"

    if ! $DAEMON_MODE; then
        echo -e "${COLOR}$ALERT_MSG${NC}"
        echo -e "  Log line: $LINE"
    fi

    # Write to alert log
    echo "$ALERT_MSG" >> "$ALERT_LOG" 2>/dev/null || true
    echo "  Detail: $LINE" >> "$ALERT_LOG" 2>/dev/null || true

    # For CRITICAL alerts, attempt system notification
    if [ "$SEVERITY" = "CRITICAL" ]; then
        # Desktop notification (if available)
        if command -v notify-send &> /dev/null; then
            notify-send -u critical "ClawArmor Alert" "$MESSAGE" 2>/dev/null || true
        fi

        # Could also send to webhook, email, etc.
        # curl -s -X POST "$WEBHOOK_URL" -d "{\"text\":\"$ALERT_MSG\"}" 2>/dev/null || true
    fi
}

monitor_logs() {
    if [ ! -f "$LOG_FILE" ]; then
        echo -e "${RED}Log file not found: $LOG_FILE${NC}"
        echo "Configure logging in gateway.yaml first."
        exit 1
    fi

    echo -e "${BLUE}============================================${NC}"
    echo -e "${BLUE}  ClawArmor - Real-time Log Monitor${NC}"
    echo -e "${BLUE}============================================${NC}"
    echo ""
    echo "Monitoring: $LOG_FILE"
    echo "Alerts:     $ALERT_LOG"
    echo "Patterns:   ${#ALERT_PATTERNS[@]} rules loaded"
    echo ""
    echo "Press Ctrl+C to stop."
    echo ""

    # Follow the log file and check each line against patterns
    tail -F "$LOG_FILE" 2>/dev/null | while IFS= read -r line; do
        for pattern in "${!ALERT_PATTERNS[@]}"; do
            if echo "$line" | grep -qiE "$pattern" 2>/dev/null; then
                local SEVERITY_MSG="${ALERT_PATTERNS[$pattern]}"
                local SEVERITY="${SEVERITY_MSG%%:*}"
                local MESSAGE="${SEVERITY_MSG#*:}"
                alert "$SEVERITY" "$MESSAGE" "$line"
            fi
        done
    done
}

analyze_existing_logs() {
    if [ ! -f "$LOG_FILE" ]; then
        echo -e "${RED}Log file not found: $LOG_FILE${NC}"
        exit 1
    fi

    echo -e "${BLUE}============================================${NC}"
    echo -e "${BLUE}  ClawArmor - Historical Log Analysis${NC}"
    echo -e "${BLUE}============================================${NC}"
    echo ""

    local TOTAL_ALERTS=0

    for pattern in "${!ALERT_PATTERNS[@]}"; do
        local COUNT
        COUNT=$(grep -ciE "$pattern" "$LOG_FILE" 2>/dev/null || echo "0")
        if [ "$COUNT" -gt 0 ]; then
            local SEVERITY_MSG="${ALERT_PATTERNS[$pattern]}"
            local SEVERITY="${SEVERITY_MSG%%:*}"
            local MESSAGE="${SEVERITY_MSG#*:}"

            case "$SEVERITY" in
                CRITICAL) echo -e "${RED}[$SEVERITY]${NC} $MESSAGE — $COUNT occurrences" ;;
                HIGH)     echo -e "${RED}[$SEVERITY]${NC} $MESSAGE — $COUNT occurrences" ;;
                MEDIUM)   echo -e "${YELLOW}[$SEVERITY]${NC} $MESSAGE — $COUNT occurrences" ;;
                LOW)      echo -e "${YELLOW}[$SEVERITY]${NC} $MESSAGE — $COUNT occurrences" ;;
            esac

            TOTAL_ALERTS=$((TOTAL_ALERTS + COUNT))
        fi
    done

    echo ""
    if [ "$TOTAL_ALERTS" -eq 0 ]; then
        echo -e "${GREEN}No suspicious patterns found in log history.${NC}"
    else
        echo -e "Total alerts: $TOTAL_ALERTS"
    fi
}

# Main
if $DAEMON_MODE; then
    # Run as background daemon
    monitor_logs &
    echo "Monitor started in background (PID: $!)"
    echo "Alerts will be written to: $ALERT_LOG"
else
    if [ "${1:-}" = "--analyze" ]; then
        analyze_existing_logs
    else
        monitor_logs
    fi
fi
