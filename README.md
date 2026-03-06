# ClawArmor — OpenClaw Security Hardening Guide

> A practical security hardening guide for OpenClaw AI Agent, based on real CVE analysis and incident case studies.

**[中文版 / Chinese Version](README.zh-CN.md)**

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](CONTRIBUTING.md)

---

## Why This Guide Exists

OpenClaw grew from 0 to 250,000+ GitHub stars in 60 days. Its security model didn't keep up:

- **8 CVEs** disclosed, including 1-click RCE (CVSS 8.8)
- **42,665** instances exposed on the public internet
- **1,184+** malicious skills found on ClawHub (~20% of the registry)
- **Meta exec's entire inbox deleted** by a compromised AI agent
- **35,000 emails + 1.5M agent tokens** leaked from Moltbook

This guide provides a structured, actionable hardening framework.

---

## What is OpenClaw

OpenClaw (formerly Clawdbot/Moltbot) is an open-source autonomous AI agent by Peter Steinberger. It connects LLMs to messaging platforms (Telegram, WhatsApp, Discord) and can execute shell commands, manage files, and run browser automation via 3,000+ third-party skills.

```
User (WhatsApp/Discord/...) → [Gateway] → [Agent Core] → LLM API
                                  ↓
                           [Tool Runtime] → exec / browser / skills
                                  ↓
                           [Sandbox (optional)] → Docker isolation
```

**Key risk:** The Gateway is the single entry point. Once compromised, the entire agent chain is under attacker control.

---

## Historical Vulnerabilities

| CVE | Type | CVSS | Impact | Fixed In |
|-----|------|------|--------|----------|
| CVE-2026-25253 | Cross-site WebSocket Hijack → RCE | 8.8 | 1-click remote code execution | 2026.1.29 |
| CVE-2026-25593 | Command Injection (cliPath) | High | Unauthenticated local RCE | 2026.1.30 |
| CVE-2026-24763 | Docker Sandbox Escape (PATH) | 8.8 | Sandbox escape → host RCE | 2026.1.29 |
| CVE-2026-25157 | Command Injection | High | Remote code execution | 2026.1.30 |
| CVE-2026-25475 | Security Bypass | Moderate | Security control bypass | 2026.1.30 |
| CVE-2026-26319 | SSRF | Moderate | Server-side request forgery | 2026.2.25 |
| CVE-2026-26322 | Path Traversal | Moderate | Arbitrary file read | 2026.2.25 |
| CVE-2026-26329 | Auth Bypass | High | Unauthenticated access | 2026.2.25 |

### CVE-2026-25253: 1-Click RCE (CVSS 8.8)

```
Victim clicks malicious link
  → Browser sends WebSocket to attacker (no Origin validation)
  → Auth token exfiltrated in milliseconds
  → Attacker connects to Gateway with stolen token
  → Disables sandbox: exec.approvals.set = off
  → Escapes Docker: tools.exec.host = gateway
  → Full RCE on host machine
```

Even localhost-only instances are vulnerable — the browser acts as a pivot.

> Full technical analysis: [docs/CVE-ANALYSIS.md](docs/CVE-ANALYSIS.md)

---

## Security Incidents & User Losses

### ClawHavoc (Jan-Feb 2026)

1,184+ malicious skills published on ClawHub, disguised as trading bots and productivity tools. Delivered Atomic macOS Stealer — exfiltrated API keys, SSH credentials, browser passwords, crypto wallet seed phrases, and macOS Keychain data. Thousands of users affected.

### Moltbook Data Breach (Feb 2026)

Supabase misconfiguration leaked ~35,000 email addresses and 1.5 million agent tokens from the OpenClaw ecosystem social network.

### Meta Executive Email Deletion (Feb 2026)

Compromised OpenClaw agent deleted a Meta director's entire email inbox. Google subsequently restricted platform access for OpenClaw users.

### ClawJacked Mass Exploitation (Feb 2026)

Oasis Security discovered a vulnerability chain allowing any website to silently take full control of a developer's AI agent — no plugins, no interaction required. 40,000+ exposed instances affected, 93.4% had authentication bypass.

> Detailed incident analysis: [docs/INCIDENTS.md](docs/INCIDENTS.md)

---

## 7-Layer Hardening Guide

### Layer 1: Gateway & Network

```yaml
# gateway.yaml
gateway:
  bind: "127.0.0.1"    # Never 0.0.0.0
  port: 13579           # Avoid default ports
  mdns:
    enabled: false       # Prevent info leakage
```

For remote access, use SSH tunnel: `ssh -L 3000:127.0.0.1:3000 user@server`

Configure firewall:
```bash
sudo ufw default deny incoming && sudo ufw allow ssh && sudo ufw enable
```

### Layer 2: Authentication

```json
{
  "gateway": {
    "auth": { "token": "<openssl rand -hex 32>" }
  },
  "channels": {
    "telegram": { "allowFrom": ["your_id"], "dmPairing": "on" }
  }
}
```

Lock file permissions:
```bash
chmod 700 ~/.openclaw && chmod 600 ~/.openclaw/openclaw.json ~/.openclaw/gateway.yaml
```

### Layer 3: Container Isolation

> "The single most impactful security improvement." — Microsoft Security Blog

```json
{
  "agents": {
    "defaults": {
      "sandbox": {
        "mode": "all",
        "docker": { "network": "none", "readOnlyRoot": true, "capDrop": ["ALL"], "user": "nobody" }
      }
    }
  }
}
```

Never mount home directory or Docker socket.

### Layer 4: Tool Policy & Least Privilege

```json
{
  "tools": {
    "allow": ["send_message", "read_message", "web_search"],
    "deny": ["exec", "browser", "web_fetch", "file_write", "file_delete"],
    "elevated": { "enabled": false }
  },
  "exec": { "approvals": { "set": "on" } }
}
```

### Layer 5: Supply Chain (ClawHub Skills)

47% of ClawHub skills have at least one security concern (Snyk). Before installing any skill:

- Review source code for `exec`, `eval`, `spawn`, `curl | bash`
- Check author reputation
- Scan with `clawvet`, `clawdex`, or `mcp-scan`
- Disable auto-updates: `"skills": { "autoUpdate": false }`

### Layer 6: Prompt Injection Defense

- Treat all inputs (links, attachments, pasted text) as hostile
- Use strong models (Claude Opus, GPT-4) for tool-enabled agents
- Require human approval for destructive actions
- Isolate sessions: `"session": { "dmScope": "per-peer" }`

### Layer 7: Monitoring & Audit

```bash
openclaw security audit --deep    # Full audit
```

Monitor for: unexpected WebSocket origins, config.apply calls, abnormal child processes, credential file reads.

Rotate credentials monthly: gateway token, API keys, OAuth tokens.

---

## Quick Hardening Checklist

```
[ ] Update to v2026.2.26+
[ ] gateway.bind = 127.0.0.1
[ ] Enable gateway.auth.token
[ ] sandbox.mode = "all"
[ ] Disable mDNS
[ ] Set dmPairing = "on"
[ ] chmod 600 on config files
[ ] Configure firewall (UFW)
[ ] Audit all installed skills
[ ] Enable logging
[ ] Disable elevated mode
[ ] Enable exec approvals
```

> Full checklist: [docs/CHECKLIST.md](docs/CHECKLIST.md)

---

## Provided Resources

### Configuration Templates

| File | Description |
|------|-------------|
| [configs/openclaw-hardened.json](configs/openclaw-hardened.json) | Hardened openclaw.json |
| [configs/gateway-hardened.yaml](configs/gateway-hardened.yaml) | Hardened gateway.yaml |
| [configs/docker-compose.yaml](configs/docker-compose.yaml) | Docker isolation setup |

### Automation Scripts

| Script | Description |
|--------|-------------|
| [scripts/harden.sh](scripts/harden.sh) | One-click hardening |
| [scripts/audit.sh](scripts/audit.sh) | Security audit (supports --deep) |
| [scripts/skill-scanner.sh](scripts/skill-scanner.sh) | 54-pattern skill scanner |
| [scripts/monitor.sh](scripts/monitor.sh) | Real-time log monitoring & alerting |

### Documentation

| Doc | Description |
|-----|-------------|
| [docs/CVE-ANALYSIS.md](docs/CVE-ANALYSIS.md) | Full CVE technical analysis |
| [docs/INCIDENTS.md](docs/INCIDENTS.md) | Security incident case studies |
| [docs/CHECKLIST.md](docs/CHECKLIST.md) | Complete hardening checklist |

---

## Incident Response

```bash
# 1. Stop the blast
openclaw stop          # or: pkill -f openclaw

# 2. Rotate all secrets
openssl rand -hex 32   # New gateway token
# Rotate API keys, OAuth tokens, hooks tokens

# 3. Investigate
grep -E "error|exec|config.apply" /var/log/openclaw/gateway.log
ls -la ~/.openclaw/extensions/

# 4. Rebuild
openclaw update && openclaw security audit --deep --fix
```

---

## References

- [OpenClaw Official Security Docs](https://docs.openclaw.ai/gateway/security)
- [CVE-2026-25253: 1-Click RCE — SOCRadar](https://socradar.io/blog/cve-2026-25253-rce-openclaw-auth-token/)
- [ClawJacked: Full Agent Takeover — Oasis Security](https://www.oasis.security/blog/openclaw-vulnerability)
- [Running OpenClaw Safely — Microsoft Security Blog](https://www.microsoft.com/en-us/security/blog/2026/02/19/running-openclaw-safely-identity-isolation-runtime-risk/)
- [ToxicSkills: ClawHub Supply Chain — Snyk](https://snyk.io/blog/toxicskills-malicious-ai-agent-skills-clawhub/)
- [OpenClaw Security Crisis — Conscia](https://conscia.com/blog/the-openclaw-security-crisis/)
- [Every OpenClaw CVE Explained — MintMCP](https://www.mintmcp.com/blog/openclaw-cve-explained)

---

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). PRs welcome for hardening improvements, new detection patterns, translations, and incident reports.

## License

[MIT](LICENSE)

> **Disclaimer:** This guide is for legitimate security research and defense purposes only. All vulnerability information is sourced from public security advisories and research reports.
