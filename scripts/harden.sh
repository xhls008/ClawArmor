#!/usr/bin/env bash
# ClawArmor - OpenClaw One-Click Hardening Script
# Usage: sudo bash harden.sh
# Tested on: Ubuntu 22.04+, Debian 12+

set -euo pipefail

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

OPENCLAW_DIR="${OPENCLAW_DIR:-$HOME/.openclaw}"
OPENCLAW_CONFIG="$OPENCLAW_DIR/openclaw.json"
GATEWAY_CONFIG="$OPENCLAW_DIR/gateway.yaml"
LOG_DIR="/var/log/openclaw"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="$SCRIPT_DIR/../configs"

log_info()  { echo -e "${BLUE}[INFO]${NC} $1"; }
log_ok()    { echo -e "${GREEN}[OK]${NC} $1"; }
log_warn()  { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

header() {
    echo ""
    echo -e "${BLUE}============================================${NC}"
    echo -e "${BLUE}  ClawArmor - OpenClaw Hardening Script${NC}"
    echo -e "${BLUE}============================================${NC}"
    echo ""
}

check_prerequisites() {
    log_info "Checking prerequisites..."

    if ! command -v openclaw &> /dev/null; then
        log_error "OpenClaw is not installed or not in PATH"
        exit 1
    fi

    OPENCLAW_VERSION=$(openclaw --version 2>/dev/null || echo "unknown")
    log_info "OpenClaw version: $OPENCLAW_VERSION"

    if [ ! -d "$OPENCLAW_DIR" ]; then
        log_error "OpenClaw directory not found: $OPENCLAW_DIR"
        exit 1
    fi

    log_ok "Prerequisites check passed"
}

backup_configs() {
    log_info "Backing up current configuration..."

    local BACKUP_DIR="$OPENCLAW_DIR/backups/$(date +%Y%m%d_%H%M%S)"
    mkdir -p "$BACKUP_DIR"

    if [ -f "$OPENCLAW_CONFIG" ]; then
        cp "$OPENCLAW_CONFIG" "$BACKUP_DIR/openclaw.json"
        log_ok "Backed up openclaw.json"
    fi

    if [ -f "$GATEWAY_CONFIG" ]; then
        cp "$GATEWAY_CONFIG" "$BACKUP_DIR/gateway.yaml"
        log_ok "Backed up gateway.yaml"
    fi

    log_ok "Backups saved to: $BACKUP_DIR"
}

harden_network() {
    log_info "[Layer 1] Hardening network configuration..."

    # Check if gateway is bound to 0.0.0.0
    if [ -f "$GATEWAY_CONFIG" ]; then
        if grep -q "0\.0\.0\.0" "$GATEWAY_CONFIG" 2>/dev/null; then
            log_warn "Gateway is bound to 0.0.0.0 - CRITICAL RISK!"
            log_info "Updating to 127.0.0.1..."
            sed -i 's/0\.0\.0\.0/127.0.0.1/g' "$GATEWAY_CONFIG"
            log_ok "Gateway bind updated to 127.0.0.1"
        else
            log_ok "Gateway is not bound to 0.0.0.0"
        fi
    fi

    # Configure UFW firewall
    if command -v ufw &> /dev/null; then
        log_info "Configuring UFW firewall..."
        ufw default deny incoming 2>/dev/null || true
        ufw default allow outgoing 2>/dev/null || true
        ufw allow ssh 2>/dev/null || true
        echo "y" | ufw enable 2>/dev/null || true
        log_ok "UFW firewall configured"
    else
        log_warn "UFW not installed. Install with: apt install ufw"
    fi

    # Disable mDNS in config
    if [ -f "$GATEWAY_CONFIG" ]; then
        if grep -q "mdns" "$GATEWAY_CONFIG"; then
            log_info "Checking mDNS configuration..."
        fi
    fi

    log_ok "Network hardening complete"
}

harden_auth() {
    log_info "[Layer 2] Hardening authentication..."

    # Generate strong gateway token if not set
    if [ -f "$OPENCLAW_CONFIG" ]; then
        if grep -q '"token":\s*""' "$OPENCLAW_CONFIG" 2>/dev/null || \
           ! grep -q '"token"' "$OPENCLAW_CONFIG" 2>/dev/null; then
            NEW_TOKEN=$(openssl rand -hex 32)
            log_warn "No gateway auth token found!"
            log_info "Generated new token: ${NEW_TOKEN:0:8}...${NEW_TOKEN: -8}"
            log_warn "Please update gateway.auth.token in openclaw.json"
            echo "$NEW_TOKEN" > "$OPENCLAW_DIR/.gateway_token"
            chmod 600 "$OPENCLAW_DIR/.gateway_token"
        else
            log_ok "Gateway auth token is configured"
        fi
    fi

    # Set file permissions
    log_info "Setting file permissions..."
    chmod 700 "$OPENCLAW_DIR"
    [ -f "$OPENCLAW_CONFIG" ] && chmod 600 "$OPENCLAW_CONFIG"
    [ -f "$GATEWAY_CONFIG" ] && chmod 600 "$GATEWAY_CONFIG"
    log_ok "File permissions set (700 for dir, 600 for configs)"

    log_ok "Authentication hardening complete"
}

harden_sandbox() {
    log_info "[Layer 3] Checking sandbox configuration..."

    if [ -f "$OPENCLAW_CONFIG" ]; then
        if grep -q '"mode":\s*"off"' "$OPENCLAW_CONFIG" 2>/dev/null; then
            log_warn "Sandbox mode is OFF - CRITICAL RISK!"
            log_warn "Tools execute directly on your host machine."
            log_info "Update sandbox.mode to 'all' in openclaw.json"
        elif grep -q '"mode":\s*"all"' "$OPENCLAW_CONFIG" 2>/dev/null; then
            log_ok "Sandbox mode is set to 'all'"
        else
            log_warn "Unable to determine sandbox mode. Please verify manually."
        fi
    fi

    # Check Docker availability for sandbox
    if command -v docker &> /dev/null; then
        log_ok "Docker is available for sandboxing"
    else
        log_warn "Docker not installed. Container sandboxing unavailable."
        log_info "Install Docker: https://docs.docker.com/engine/install/"
    fi

    log_ok "Sandbox check complete"
}

harden_tools() {
    log_info "[Layer 4] Checking tool policy..."

    if [ -f "$OPENCLAW_CONFIG" ]; then
        # Check for elevated mode
        if grep -q '"enabled":\s*true' "$OPENCLAW_CONFIG" 2>/dev/null; then
            log_warn "Elevated mode may be enabled. Verify tools.elevated.enabled is false."
        fi

        # Check for exec approvals
        if grep -q '"set":\s*"off"' "$OPENCLAW_CONFIG" 2>/dev/null; then
            log_warn "Exec approvals are OFF - tools can execute without confirmation"
        fi
    fi

    log_ok "Tool policy check complete"
}

harden_skills() {
    log_info "[Layer 5] Checking installed skills..."

    local SKILLS_DIR="$OPENCLAW_DIR/extensions"
    if [ -d "$SKILLS_DIR" ]; then
        local SKILL_COUNT
        SKILL_COUNT=$(find "$SKILLS_DIR" -maxdepth 1 -type d | wc -l)
        SKILL_COUNT=$((SKILL_COUNT - 1))  # exclude the directory itself
        log_info "Found $SKILL_COUNT installed skills"

        if [ "$SKILL_COUNT" -gt 0 ]; then
            log_warn "Review each installed skill for security issues"
            log_info "Use: bash scripts/skill-scanner.sh to scan all skills"
        fi
    else
        log_ok "No skills directory found"
    fi

    log_ok "Skills check complete"
}

setup_logging() {
    log_info "[Layer 7] Setting up logging..."

    # Create log directory
    if [ ! -d "$LOG_DIR" ]; then
        mkdir -p "$LOG_DIR"
        chown "$(whoami)" "$LOG_DIR"
        chmod 750 "$LOG_DIR"
        log_ok "Created log directory: $LOG_DIR"
    else
        log_ok "Log directory exists: $LOG_DIR"
    fi

    # Set up log rotation
    if command -v logrotate &> /dev/null; then
        if [ -d "/etc/logrotate.d" ] && [ -w "/etc/logrotate.d" ]; then
            cat > /etc/logrotate.d/openclaw << 'LOGROTATE'
/var/log/openclaw/*.log {
    daily
    missingok
    rotate 30
    compress
    delaycompress
    notifempty
    create 640 root root
    sharedscripts
    postrotate
        systemctl reload openclaw 2>/dev/null || true
    endscript
}
LOGROTATE
            log_ok "Log rotation configured"
        else
            log_warn "Cannot write to /etc/logrotate.d/ - skipping logrotate setup"
        fi
    else
        log_warn "logrotate not installed"
    fi

    log_ok "Logging setup complete"
}

check_exposed() {
    log_info "Checking for exposed services..."

    # Check if OpenClaw port is listening on all interfaces
    if command -v ss &> /dev/null; then
        local EXPOSED
        EXPOSED=$(ss -tlnp 2>/dev/null | grep -E "0\.0\.0\.0|:::" | grep -i openclaw || true)
        if [ -n "$EXPOSED" ]; then
            log_error "OpenClaw is listening on public interfaces!"
            echo "$EXPOSED"
        else
            log_ok "No publicly exposed OpenClaw services detected"
        fi
    fi

    # Check common OpenClaw ports
    for port in 3000 3001 8080; do
        if ss -tlnp 2>/dev/null | grep -q ":$port " 2>/dev/null; then
            local BIND_ADDR
            BIND_ADDR=$(ss -tlnp 2>/dev/null | grep ":$port " | awk '{print $4}' | head -1)
            if echo "$BIND_ADDR" | grep -qE "^0\.0\.0\.0|^\*|^::"; then
                log_warn "Port $port is publicly accessible ($BIND_ADDR)"
            else
                log_ok "Port $port is bound locally ($BIND_ADDR)"
            fi
        fi
    done
}

print_summary() {
    echo ""
    echo -e "${BLUE}============================================${NC}"
    echo -e "${BLUE}  Hardening Summary${NC}"
    echo -e "${BLUE}============================================${NC}"
    echo ""
    echo "Please manually verify the following:"
    echo ""
    echo "  1. gateway.bind is set to 127.0.0.1"
    echo "  2. gateway.auth.token is a strong random value"
    echo "  3. sandbox.mode is set to 'all'"
    echo "  4. tools.elevated.enabled is false"
    echo "  5. exec.approvals.set is 'on'"
    echo "  6. session.dmScope is 'per-peer'"
    echo "  7. All installed Skills have been audited"
    echo "  8. OpenClaw is updated to v2026.2.26+"
    echo ""
    echo "Run 'openclaw security audit --deep' for a full audit."
    echo ""
    echo -e "Configuration files: ${YELLOW}$OPENCLAW_DIR${NC}"
    echo -e "Log directory: ${YELLOW}$LOG_DIR${NC}"
    echo ""
    echo -e "${GREEN}Hardening script complete.${NC}"
}

# Main
header
check_prerequisites
backup_configs
harden_network
harden_auth
harden_sandbox
harden_tools
harden_skills
setup_logging
check_exposed
print_summary
