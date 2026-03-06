#!/usr/bin/env bash
# ClawArmor - ClawHub Skill Security Scanner
# Usage: bash skill-scanner.sh [skill-name|skill-path|--all]

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

OPENCLAW_DIR="${OPENCLAW_DIR:-$HOME/.openclaw}"
SKILLS_DIR="$OPENCLAW_DIR/extensions"

# 54 detection patterns covering major attack vectors
declare -a CRITICAL_PATTERNS=(
    # Reverse shells
    'nc\s+-e\s+/bin/(sh|bash)'
    'bash\s+-i\s+>&\s+/dev/tcp'
    'python.*socket.*connect'
    'perl.*socket.*INET'
    '/bin/sh\s+-i'
    'mkfifo\s+/tmp'

    # Pipe-to-shell
    'curl.*\|\s*(bash|sh|zsh)'
    'wget.*\|\s*(bash|sh|zsh)'
    'fetch.*\|\s*(bash|sh|zsh)'

    # Data exfiltration via DNS
    'dig\s+.*\$'
    'nslookup\s+.*\$'
    'host\s+.*\$'

    # Credential theft
    '\.ssh/(id_rsa|authorized_keys|known_hosts)'
    '\.gnupg/'
    'keychain'
    'wallet\.dat'
    'seed.?phrase'
    'mnemonic'
    '/etc/shadow'
    '/etc/passwd'

    # Pastebin/external code loading
    'pastebin\.com'
    'hastebin\.com'
    'ghostbin\.com'
    'rentry\.co'
)

declare -a HIGH_PATTERNS=(
    # Dangerous execution
    'eval\s*\('
    'exec\s*\('
    'child_process'
    'spawn\s*\('
    'Function\s*\('
    'subprocess\.call'
    'os\.system'
    'os\.popen'
    'Runtime\.getRuntime'

    # Obfuscation
    'atob\s*\('
    'btoa\s*\('
    'Buffer\.from.*base64'
    'String\.fromCharCode'
    '\\x[0-9a-f]{2}'
    'unescape\s*\('
    'decodeURIComponent\s*\('

    # File system access
    'fs\.writeFile'
    'fs\.unlink'
    'fs\.rmdir'
    'rimraf'
)

declare -a MEDIUM_PATTERNS=(
    # Network access
    'fetch\s*\('
    'axios'
    'XMLHttpRequest'
    'http\.request'
    'https\.request'
    'net\.connect'

    # Environment/config access
    'process\.env'
    'dotenv'
    'config\.json'

    # Prompt injection indicators
    'ignore.*previous.*instructions'
    'system.*prompt'
    'you.*are.*now'
    'act.*as.*if'
    'forget.*everything'
)

log_critical() { echo -e "  ${RED}[CRITICAL]${NC} $1"; }
log_high()     { echo -e "  ${RED}[HIGH]${NC} $1"; }
log_medium()   { echo -e "  ${YELLOW}[MEDIUM]${NC} $1"; }
log_ok()       { echo -e "  ${GREEN}[CLEAN]${NC} $1"; }
log_info()     { echo -e "${BLUE}[INFO]${NC} $1"; }

scan_skill() {
    local SKILL_PATH="$1"
    local SKILL_NAME
    SKILL_NAME=$(basename "$SKILL_PATH")

    echo ""
    echo -e "${BLUE}Scanning: $SKILL_NAME${NC}"
    echo -e "${BLUE}$(printf '%.0s-' {1..50})${NC}"

    local CRITICAL_COUNT=0
    local HIGH_COUNT=0
    local MEDIUM_COUNT=0

    # Scan for critical patterns
    for pattern in "${CRITICAL_PATTERNS[@]}"; do
        local MATCHES
        MATCHES=$(grep -rlE "$pattern" "$SKILL_PATH" 2>/dev/null || true)
        if [ -n "$MATCHES" ]; then
            CRITICAL_COUNT=$((CRITICAL_COUNT+1))
            local FILE
            FILE=$(echo "$MATCHES" | head -1)
            local LINE
            LINE=$(grep -nE "$pattern" "$FILE" 2>/dev/null | head -1 | cut -d: -f1)
            log_critical "Pattern: $pattern"
            log_critical "  File: $(basename "$FILE"):$LINE"
        fi
    done

    # Scan for high patterns
    for pattern in "${HIGH_PATTERNS[@]}"; do
        local MATCHES
        MATCHES=$(grep -rlE "$pattern" "$SKILL_PATH" 2>/dev/null || true)
        if [ -n "$MATCHES" ]; then
            HIGH_COUNT=$((HIGH_COUNT+1))
            local FILE
            FILE=$(echo "$MATCHES" | head -1)
            log_high "Pattern: $pattern — $(basename "$FILE")"
        fi
    done

    # Scan for medium patterns
    for pattern in "${MEDIUM_PATTERNS[@]}"; do
        local MATCHES
        MATCHES=$(grep -rlE "$pattern" "$SKILL_PATH" 2>/dev/null || true)
        if [ -n "$MATCHES" ]; then
            MEDIUM_COUNT=$((MEDIUM_COUNT+1))
            local FILE
            FILE=$(echo "$MATCHES" | head -1)
            log_medium "Pattern: $pattern — $(basename "$FILE")"
        fi
    done

    # Check for binary files (unusual in skills)
    local BINARIES
    BINARIES=$(find "$SKILL_PATH" -type f -exec file {} \; 2>/dev/null | grep -E "executable|ELF|Mach-O|PE32" || true)
    if [ -n "$BINARIES" ]; then
        log_critical "Binary executable found in skill!"
        echo "  $BINARIES"
        CRITICAL_COUNT=$((CRITICAL_COUNT+1))
    fi

    # Check for password-protected archives
    local ARCHIVES
    ARCHIVES=$(find "$SKILL_PATH" -name "*.zip" -o -name "*.7z" -o -name "*.rar" 2>/dev/null || true)
    if [ -n "$ARCHIVES" ]; then
        log_high "Archive files found in skill (potential trojan delivery)"
        CRITICAL_COUNT=$((CRITICAL_COUNT+1))
    fi

    # Summary
    echo ""
    if [ "$CRITICAL_COUNT" -gt 0 ]; then
        echo -e "  ${RED}VERDICT: DANGEROUS — $CRITICAL_COUNT critical, $HIGH_COUNT high, $MEDIUM_COUNT medium issues${NC}"
        echo -e "  ${RED}DO NOT install this skill!${NC}"
    elif [ "$HIGH_COUNT" -gt 0 ]; then
        echo -e "  ${YELLOW}VERDICT: SUSPICIOUS — $HIGH_COUNT high, $MEDIUM_COUNT medium issues${NC}"
        echo -e "  ${YELLOW}Manual review strongly recommended before installation.${NC}"
    elif [ "$MEDIUM_COUNT" -gt 0 ]; then
        echo -e "  ${YELLOW}VERDICT: CAUTION — $MEDIUM_COUNT medium-severity patterns found${NC}"
        echo -e "  ${YELLOW}Review network calls and environment access.${NC}"
    else
        echo -e "  ${GREEN}VERDICT: CLEAN — No suspicious patterns detected${NC}"
    fi
}

# Main
echo ""
echo -e "${BLUE}============================================${NC}"
echo -e "${BLUE}  ClawArmor - Skill Security Scanner${NC}"
echo -e "${BLUE}  54 detection patterns | 3 severity tiers${NC}"
echo -e "${BLUE}============================================${NC}"

if [ "${1:-}" = "--all" ]; then
    if [ ! -d "$SKILLS_DIR" ]; then
        log_info "No skills directory found at $SKILLS_DIR"
        exit 0
    fi

    TOTAL=0
    DANGEROUS=0
    for skill_dir in "$SKILLS_DIR"/*/; do
        [ -d "$skill_dir" ] || continue
        TOTAL=$((TOTAL+1))
        scan_skill "$skill_dir"
    done

    echo ""
    echo -e "${BLUE}============================================${NC}"
    echo "Total skills scanned: $TOTAL"
    echo -e "${BLUE}============================================${NC}"

elif [ -n "${1:-}" ]; then
    if [ -d "$1" ]; then
        scan_skill "$1"
    elif [ -d "$SKILLS_DIR/$1" ]; then
        scan_skill "$SKILLS_DIR/$1"
    else
        echo "Skill not found: $1"
        echo "Usage: bash skill-scanner.sh [skill-name|skill-path|--all]"
        exit 1
    fi
else
    echo ""
    echo "Usage:"
    echo "  bash skill-scanner.sh <skill-name>    # Scan a specific skill"
    echo "  bash skill-scanner.sh <skill-path>    # Scan a skill by path"
    echo "  bash skill-scanner.sh --all           # Scan all installed skills"
    echo ""
fi
