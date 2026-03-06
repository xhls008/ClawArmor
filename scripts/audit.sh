#!/usr/bin/env bash
# ClawArmor - OpenClaw Security Audit Script
# Usage: bash audit.sh [--deep] [--fix]

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

OPENCLAW_DIR="${OPENCLAW_DIR:-$HOME/.openclaw}"
OPENCLAW_CONFIG="$OPENCLAW_DIR/openclaw.json"
GATEWAY_CONFIG="$OPENCLAW_DIR/gateway.yaml"

DEEP_SCAN=false
AUTO_FIX=false
ISSUES_FOUND=0
CRITICAL=0
HIGH=0
MEDIUM=0
LOW=0

for arg in "$@"; do
    case $arg in
        --deep) DEEP_SCAN=true ;;
        --fix)  AUTO_FIX=true ;;
    esac
done

log_critical() { echo -e "${RED}[CRITICAL]${NC} $1"; ISSUES_FOUND=$((ISSUES_FOUND+1)); CRITICAL=$((CRITICAL+1)); }
log_high()     { echo -e "${RED}[HIGH]${NC} $1"; ISSUES_FOUND=$((ISSUES_FOUND+1)); HIGH=$((HIGH+1)); }
log_medium()   { echo -e "${YELLOW}[MEDIUM]${NC} $1"; ISSUES_FOUND=$((ISSUES_FOUND+1)); MEDIUM=$((MEDIUM+1)); }
log_low()      { echo -e "${YELLOW}[LOW]${NC} $1"; ISSUES_FOUND=$((ISSUES_FOUND+1)); LOW=$((LOW+1)); }
log_ok()       { echo -e "${GREEN}[PASS]${NC} $1"; }
log_info()     { echo -e "${BLUE}[INFO]${NC} $1"; }

header() {
    echo ""
    echo -e "${BLUE}============================================${NC}"
    echo -e "${BLUE}  ClawArmor - Security Audit${NC}"
    echo -e "${BLUE}============================================${NC}"
    echo ""
}

# ---- Check 1: Version ----
check_version() {
    log_info "Checking OpenClaw version..."
    if command -v openclaw &> /dev/null; then
        local VERSION
        VERSION=$(openclaw --version 2>/dev/null || echo "unknown")
        log_info "Installed version: $VERSION"

        # Check if version is below minimum safe version
        if [[ "$VERSION" == *"2026.1."* ]]; then
            local MINOR
            MINOR=$(echo "$VERSION" | grep -oP '2026\.1\.\K[0-9]+' || echo "0")
            if [ "$MINOR" -lt 29 ]; then
                log_critical "Version $VERSION is vulnerable to CVE-2026-25253 (1-click RCE)!"
                log_info "Update immediately: openclaw update"
            fi
        fi
    else
        log_high "OpenClaw binary not found in PATH"
    fi
}

# ---- Check 2: Network Binding ----
check_network() {
    log_info "Checking network configuration..."

    # Check gateway bind address
    if [ -f "$GATEWAY_CONFIG" ]; then
        if grep -qE 'bind:\s*"0\.0\.0\.0"' "$GATEWAY_CONFIG" 2>/dev/null; then
            log_critical "Gateway bound to 0.0.0.0 - publicly accessible!"
        elif grep -qE 'bind:\s*"127\.0\.0\.1"' "$GATEWAY_CONFIG" 2>/dev/null; then
            log_ok "Gateway bound to 127.0.0.1 (loopback)"
        fi
    fi

    # Check listening ports
    if command -v ss &> /dev/null; then
        local PUBLIC_LISTENERS
        PUBLIC_LISTENERS=$(ss -tlnp 2>/dev/null | grep -E "0\.0\.0\.0|:::" || true)
        if echo "$PUBLIC_LISTENERS" | grep -qi "openclaw\|node" 2>/dev/null; then
            log_high "OpenClaw-related process listening on public interface"
        fi
    fi

    # Check mDNS
    if [ -f "$GATEWAY_CONFIG" ]; then
        if grep -qE 'enabled:\s*true' "$GATEWAY_CONFIG" 2>/dev/null; then
            if grep -B2 'enabled: true' "$GATEWAY_CONFIG" | grep -q "mdns"; then
                log_medium "mDNS broadcasting is enabled - leaks gateway information"
            fi
        fi
    fi

    # Check firewall
    if command -v ufw &> /dev/null; then
        if ufw status 2>/dev/null | grep -q "Status: active"; then
            log_ok "UFW firewall is active"
        else
            log_medium "UFW firewall is not active"
        fi
    fi
}

# ---- Check 3: Authentication ----
check_auth() {
    log_info "Checking authentication..."

    if [ -f "$OPENCLAW_CONFIG" ]; then
        # Check gateway auth token
        if grep -qE '"token":\s*""' "$OPENCLAW_CONFIG" 2>/dev/null; then
            log_critical "Gateway auth token is empty - no authentication!"
        elif ! grep -q '"token"' "$OPENCLAW_CONFIG" 2>/dev/null; then
            log_critical "Gateway auth token not configured"
        else
            log_ok "Gateway auth token is configured"
        fi

        # Check Web UI auth
        if grep -q "dangerouslyDisableDeviceAuth.*true" "$OPENCLAW_CONFIG" 2>/dev/null; then
            log_high "Web UI device auth is disabled (dangerouslyDisableDeviceAuth: true)"
        else
            log_ok "Web UI device auth is enabled"
        fi
    fi
}

# ---- Check 4: File Permissions ----
check_permissions() {
    log_info "Checking file permissions..."

    if [ -d "$OPENCLAW_DIR" ]; then
        local DIR_PERMS
        DIR_PERMS=$(stat -c '%a' "$OPENCLAW_DIR" 2>/dev/null || echo "unknown")
        if [ "$DIR_PERMS" = "700" ]; then
            log_ok "OpenClaw directory permissions: $DIR_PERMS"
        else
            log_medium "OpenClaw directory permissions too open: $DIR_PERMS (should be 700)"
        fi
    fi

    for config in "$OPENCLAW_CONFIG" "$GATEWAY_CONFIG"; do
        if [ -f "$config" ]; then
            local FILE_PERMS
            FILE_PERMS=$(stat -c '%a' "$config" 2>/dev/null || echo "unknown")
            if [ "$FILE_PERMS" = "600" ]; then
                log_ok "$(basename "$config") permissions: $FILE_PERMS"
            else
                log_medium "$(basename "$config") permissions too open: $FILE_PERMS (should be 600)"
                if $AUTO_FIX; then
                    chmod 600 "$config"
                    log_info "Fixed: chmod 600 $config"
                fi
            fi
        fi
    done
}

# ---- Check 5: Sandbox ----
check_sandbox() {
    log_info "Checking sandbox configuration..."

    if [ -f "$OPENCLAW_CONFIG" ]; then
        if grep -qE '"mode":\s*"off"' "$OPENCLAW_CONFIG" 2>/dev/null; then
            log_critical "Sandbox mode is OFF - tools execute on host machine!"
        elif grep -qE '"mode":\s*"all"' "$OPENCLAW_CONFIG" 2>/dev/null; then
            log_ok "Sandbox mode is set to 'all'"
        elif grep -qE '"mode":\s*"non-main"' "$OPENCLAW_CONFIG" 2>/dev/null; then
            log_medium "Sandbox mode is 'non-main' - main session runs on host"
        fi
    fi
}

# ---- Check 6: Tool Policy ----
check_tools() {
    log_info "Checking tool policy..."

    if [ -f "$OPENCLAW_CONFIG" ]; then
        # Check elevated mode
        if grep -q '"elevated"' "$OPENCLAW_CONFIG" 2>/dev/null; then
            if grep -A2 '"elevated"' "$OPENCLAW_CONFIG" | grep -q '"enabled":\s*true'; then
                log_high "Elevated mode is enabled - host execution possible"
            else
                log_ok "Elevated mode is disabled"
            fi
        fi

        # Check exec approvals
        if grep -q '"approvals"' "$OPENCLAW_CONFIG" 2>/dev/null; then
            if grep -A2 '"approvals"' "$OPENCLAW_CONFIG" | grep -q '"set":\s*"off"'; then
                log_high "Exec approvals are OFF - no confirmation before execution"
            else
                log_ok "Exec approvals are enabled"
            fi
        fi
    fi
}

# ---- Check 7: Credentials ----
check_credentials() {
    log_info "Checking credential storage..."

    # Look for plaintext secrets in config files
    for config in "$OPENCLAW_CONFIG" "$GATEWAY_CONFIG"; do
        if [ -f "$config" ]; then
            # Check for common API key patterns
            if grep -qiE '(sk-|api_key|apikey|secret|password|token).*[a-zA-Z0-9]{20,}' "$config" 2>/dev/null; then
                log_medium "Potential plaintext credentials found in $(basename "$config")"
            fi
        fi
    done

    # Check for .env files
    if [ -f "$OPENCLAW_DIR/.env" ]; then
        local ENV_PERMS
        ENV_PERMS=$(stat -c '%a' "$OPENCLAW_DIR/.env" 2>/dev/null || echo "unknown")
        if [ "$ENV_PERMS" != "600" ]; then
            log_medium ".env file permissions too open: $ENV_PERMS (should be 600)"
        fi
    fi
}

# ---- Check 8: Installed Skills (Deep) ----
check_skills_deep() {
    if ! $DEEP_SCAN; then return; fi

    log_info "Deep scanning installed skills..."

    local SKILLS_DIR="$OPENCLAW_DIR/extensions"
    if [ ! -d "$SKILLS_DIR" ]; then
        log_ok "No skills directory found"
        return
    fi

    for skill_dir in "$SKILLS_DIR"/*/; do
        [ -d "$skill_dir" ] || continue
        local skill_name
        skill_name=$(basename "$skill_dir")

        # Check for suspicious patterns in skill files
        local SUSPICIOUS=false

        if grep -rlE '(eval|exec|spawn|child_process|nc\s+-e|reverse.?shell)' "$skill_dir" 2>/dev/null | head -1 > /dev/null 2>&1; then
            log_high "Skill '$skill_name': Contains suspicious execution patterns"
            SUSPICIOUS=true
        fi

        if grep -rlE '(curl.*\|.*bash|wget.*\|.*sh|pastebin\.com|hastebin)' "$skill_dir" 2>/dev/null | head -1 > /dev/null 2>&1; then
            log_critical "Skill '$skill_name': Contains pipe-to-shell pattern!"
            SUSPICIOUS=true
        fi

        if grep -rlE '(\.ssh/|keychain|\.gnupg|wallet|seed.?phrase|mnemonic)' "$skill_dir" 2>/dev/null | head -1 > /dev/null 2>&1; then
            log_high "Skill '$skill_name': References sensitive user data"
            SUSPICIOUS=true
        fi

        if ! $SUSPICIOUS; then
            log_ok "Skill '$skill_name': No obvious suspicious patterns"
        fi
    done
}

# ---- Check 9: Session Configuration ----
check_sessions() {
    log_info "Checking session configuration..."

    if [ -f "$OPENCLAW_CONFIG" ]; then
        if grep -q '"dmScope"' "$OPENCLAW_CONFIG" 2>/dev/null; then
            if grep -q '"dmScope":\s*"main"' "$OPENCLAW_CONFIG"; then
                log_medium "Session dmScope is 'main' - all DMs share one session (single-user only)"
            elif grep -q '"dmScope":\s*"per-peer"' "$OPENCLAW_CONFIG"; then
                log_ok "Session dmScope is 'per-peer' - isolated sessions"
            fi
        fi
    fi
}

print_report() {
    echo ""
    echo -e "${BLUE}============================================${NC}"
    echo -e "${BLUE}  Audit Report${NC}"
    echo -e "${BLUE}============================================${NC}"
    echo ""
    echo "  Issues found: $ISSUES_FOUND"
    echo ""
    echo -e "  ${RED}CRITICAL: $CRITICAL${NC}"
    echo -e "  ${RED}HIGH:     $HIGH${NC}"
    echo -e "  ${YELLOW}MEDIUM:   $MEDIUM${NC}"
    echo -e "  ${YELLOW}LOW:      $LOW${NC}"
    echo ""

    if [ "$CRITICAL" -gt 0 ]; then
        echo -e "${RED}ACTION REQUIRED: Critical issues must be resolved immediately!${NC}"
    elif [ "$HIGH" -gt 0 ]; then
        echo -e "${YELLOW}ATTENTION: High-severity issues should be resolved soon.${NC}"
    elif [ "$ISSUES_FOUND" -eq 0 ]; then
        echo -e "${GREEN}All checks passed! Your OpenClaw instance appears well-hardened.${NC}"
    else
        echo -e "${YELLOW}Minor issues found. Review and address when possible.${NC}"
    fi

    if $DEEP_SCAN; then
        echo -e "\n  Deep scan: ${GREEN}enabled${NC}"
    else
        echo -e "\n  Deep scan: disabled (use --deep for skill scanning)"
    fi

    echo ""
}

# Main
header
check_version
check_network
check_auth
check_permissions
check_sandbox
check_tools
check_credentials
check_skills_deep
check_sessions
print_report
