# ClawArmor — OpenClaw 安全加固指南 (Security Hardening Guide)

> 基于真实 CVE 和安全事件的 OpenClaw AI Agent 加固指南。

**[English Version](README.md)**

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

---

## 为什么需要这份指南

OpenClaw 60 天获得 250K+ Stars，安全模型远未跟上：

- **8 个 CVE**，含一键 RCE（CVSS 8.8）
- **42,665** 个实例暴露公网
- **1,184+** 个 ClawHub 恶意 Skills（占比 20%）
- **Meta 高管邮箱被清空**、**35K 邮箱 + 150 万 Token 泄露**

---

## 历史漏洞

| CVE | 类型 | CVSS | 修复版本 |
|-----|------|------|---------|
| CVE-2026-25253 | WebSocket 劫持 → RCE | 8.8 | 2026.1.29 |
| CVE-2026-25593 | cliPath 命令注入 | High | 2026.1.30 |
| CVE-2026-24763 | 沙箱逃逸 | 8.8 | 2026.1.29 |
| CVE-2026-25157 | 命令注入 | High | 2026.1.30 |
| CVE-2026-26319 | SSRF | Moderate | 2026.2.25 |
| CVE-2026-26322 | 路径穿越 | Moderate | 2026.2.25 |
| CVE-2026-26329 | 认证绕过 | High | 2026.2.25 |

**CVE-2026-25253 攻击链：** 点击链接 → Token 毫秒泄露 → 禁用沙箱 → 宿主机 RCE。即使绑定 localhost 也受影响。

> 详情：[docs/CVE-ANALYSIS.md](docs/CVE-ANALYSIS.md)

---

## 安全事件

| 事件 | 时间 | 影响 |
|------|------|------|
| **ClawHavoc** | 2026.1-2 | 1,184+ 恶意 Skills，窃取钱包/凭据/密码 |
| **Moltbook 泄露** | 2026.2 | 35K 邮箱 + 150 万 Agent Token 泄露 |
| **Meta 邮件删除** | 2026.2 | 高管整个收件箱被 Agent 清空 |
| **ClawJacked** | 2026.2 | 40K+ 实例被静默接管，93.4% 认证绕过 |

> 详情：[docs/INCIDENTS.md](docs/INCIDENTS.md)

---

## 七层加固指南 (Hardening Guide)

### 1. 网关与网络

```yaml
gateway:
  bind: "127.0.0.1"      # 禁止 0.0.0.0
  mdns: { enabled: false } # 禁止信息泄露
```

远程访问用 SSH 隧道，配置 UFW 防火墙。

### 2. 身份认证

```json
{ "gateway": { "auth": { "token": "<openssl rand -hex 32>" } } }
```

配置通道白名单 `allowFrom`，锁定文件权限 `chmod 600`。

### 3. 容器隔离

```json
{ "agents": { "defaults": { "sandbox": { "mode": "all", "docker": { "network": "none", "readOnlyRoot": true, "capDrop": ["ALL"] } } } } }
```

不挂载 home 目录和 Docker Socket。

### 4. 工具最小权限

白名单必需工具，禁用 `exec`/`browser`/`elevated`，启用执行审批。

### 5. 供应链安全

安装 Skill 前用 `clawvet`/`clawdex`/`mcp-scan` 扫描，检查源码和作者，禁用自动更新。

### 6. Prompt 注入防御

所有输入视为恶意，敏感操作要求人工确认，使用强模型，会话设为 `per-peer` 隔离。

### 7. 监控与审计

运行 `openclaw security audit --deep`，监控异常 WebSocket/进程/配置变更，每月轮换凭据。

---

## 快速检查清单

```
[ ] 更新到 v2026.2.26+
[ ] bind = 127.0.0.1
[ ] 启用 auth.token
[ ] sandbox.mode = "all"
[ ] 禁用 mDNS
[ ] chmod 600 配置文件
[ ] 配置防火墙
[ ] 审核已安装 Skills
[ ] 启用日志和审计
```

> 完整清单：[docs/CHECKLIST.md](docs/CHECKLIST.md)

---

## 配置与脚本

| 资源 | 说明 |
|------|------|
| [configs/openclaw-hardened.json](configs/openclaw-hardened.json) | 加固版配置 |
| [configs/gateway-hardened.yaml](configs/gateway-hardened.yaml) | 加固版网关配置 |
| [configs/docker-compose.yaml](configs/docker-compose.yaml) | Docker 隔离部署 |
| [scripts/harden.sh](scripts/harden.sh) | 一键加固 |
| [scripts/audit.sh](scripts/audit.sh) | 安全审计 |
| [scripts/skill-scanner.sh](scripts/skill-scanner.sh) | Skill 扫描（54 规则） |
| [scripts/monitor.sh](scripts/monitor.sh) | 日志监控告警 |

---

## 应急响应

```bash
openclaw stop                    # 止血
openssl rand -hex 32             # 轮换 Token
# 轮换所有 API Key / OAuth Token
grep -E "error|exec" /var/log/openclaw/gateway.log  # 取证
openclaw security audit --deep --fix                  # 修复
```

---

## 参考

- [OpenClaw 官方安全文档](https://docs.openclaw.ai/gateway/security)
- [CVE-2026-25253 分析 — SOCRadar](https://socradar.io/blog/cve-2026-25253-rce-openclaw-auth-token/)
- [ClawJacked — Oasis Security](https://www.oasis.security/blog/openclaw-vulnerability)
- [Running OpenClaw Safely — Microsoft](https://www.microsoft.com/en-us/security/blog/2026/02/19/running-openclaw-safely-identity-isolation-runtime-risk/)
- [ToxicSkills — Snyk](https://snyk.io/blog/toxicskills-malicious-ai-agent-skills-clawhub/)
- [OpenClaw CVE 全解 — MintMCP](https://www.mintmcp.com/blog/openclaw-cve-explained)

---

## 许可证

[MIT](LICENSE)

> 本指南仅用于合法安全研究和防御目的。
