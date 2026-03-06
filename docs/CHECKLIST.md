# OpenClaw 安全加固检查清单

> 可打印的检查清单，用于快速验证 OpenClaw 部署的安全状态。

---

## 紧急修复（立即执行）

- [ ] **更新版本**: 升级到 v2026.2.26 或更高版本
- [ ] **网关绑定**: `gateway.bind` 设为 `127.0.0.1`，而非 `0.0.0.0`
- [ ] **启用认证**: 配置 `gateway.auth.token`（使用 `openssl rand -hex 32`）
- [ ] **启用沙箱**: `sandbox.mode` 设为 `"all"`
- [ ] **禁用 mDNS**: `mdns.enabled` 设为 `false`

## 网络安全

- [ ] 防火墙已配置（UFW/iptables），仅允许必要端口
- [ ] OpenClaw 端口未暴露到公网
- [ ] 如需远程访问，使用 SSH 隧道或带 TLS 的反向代理
- [ ] 反向代理配置了 Origin 检查
- [ ] `trustedProxies` 仅包含必要 IP

## 身份认证

- [ ] Gateway Token 为高强度随机值（32+ 字节 hex）
- [ ] `controlUi.dangerouslyDisableDeviceAuth` 为 `false`
- [ ] 所有通道配置了 `allowFrom` 白名单
- [ ] 所有通道设置了 `dmPairing: "on"`
- [ ] 会话使用 `per-peer` 或 `per-account-channel-peer` 隔离

## 文件权限

- [ ] `~/.openclaw/` 目录权限为 `700`
- [ ] `openclaw.json` 权限为 `600`
- [ ] `gateway.yaml` 权限为 `600`
- [ ] `.env` 文件权限为 `600`（如使用）
- [ ] 无明文密码/Token 在配置文件中

## 沙箱与隔离

- [ ] Docker 沙箱已启用且正常运行
- [ ] 容器以非 root 用户运行
- [ ] 根文件系统为只读
- [ ] 所有 capabilities 已 drop
- [ ] 未挂载 home 目录或 Docker Socket
- [ ] 容器网络为 `none` 或 `internal`
- [ ] 已设置资源限制（CPU/内存）

## 工具策略

- [ ] 工具使用白名单策略（仅允许必需工具）
- [ ] `exec` 工具被禁用或需人工审批
- [ ] `browser` 工具被限制或禁用
- [ ] `elevated` 模式已禁用
- [ ] `exec.approvals.set` 为 `"on"`
- [ ] 高风险工具（exec、browser、web_fetch）限制为可信 Agent

## 供应链安全

- [ ] Skill 自动更新已禁用
- [ ] 所有已安装 Skills 已审计
- [ ] 安装新 Skill 前使用扫描工具检查
- [ ] 已安装 Clawdex 或 clawvet 等检测工具
- [ ] 定期重新扫描已安装 Skills

## 凭据管理

- [ ] API Key 不在配置文件中明文存储（使用环境变量或密钥管理器）
- [ ] Gateway Token 每月轮换
- [ ] LLM Provider API Key 每月轮换
- [ ] OAuth Token 定期刷新
- [ ] 未使用的凭据已撤销

## 监控与审计

- [ ] 日志记录已启用
- [ ] 日志包含认证事件、工具执行、配置变更
- [ ] 日志轮转已配置
- [ ] 定期运行 `openclaw security audit --deep`
- [ ] 监控异常 WebSocket 连接
- [ ] 监控非预期的 config.apply 调用
- [ ] 告警机制已配置（邮件/Webhook/桌面通知）

## 应急响应准备

- [ ] 知道如何快速停止 Gateway
- [ ] 配置文件有备份
- [ ] 凭据轮换流程已文档化
- [ ] 知道如何检查 Gateway 日志
- [ ] 知道如何检查已安装 Skills
- [ ] 有重建环境的计划

## 高级加固（可选）

- [ ] 全磁盘加密（LUKS2）已启用
- [ ] SELinux / AppArmor 策略已配置
- [ ] 使用专用 VM 或容器部署
- [ ] 网络分段（OpenClaw 在独立 VLAN）
- [ ] 入侵检测系统（IDS）已部署
- [ ] 定期渗透测试

---

## 加固完成时间估算

| 经验水平 | 初始加固 | 月度维护 |
|---------|---------|---------|
| 经验丰富的 Linux 管理员 | 4-8 小时 | 2-4 小时 |
| 中级开发者 | 8-12 小时 | 3-5 小时 |
| 初学者 | 12-20 小时 | 4-6 小时 |

---

## 最低可接受安全基线

如果时间有限，至少完成以下 5 项：

1. **更新到最新版本**
2. **绑定到 127.0.0.1**
3. **启用 Token 认证**
4. **启用沙箱**
5. **审核已安装 Skills**

这 5 项可防御最常见和最严重的攻击向量。
