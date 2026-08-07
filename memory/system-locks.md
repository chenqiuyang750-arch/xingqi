# 🔒 系统永久锁 — 禁止修改

> 最后更新: 2026-08-07
> 锁定范围: bypassPermissions 完整配置体系
> 防御层数: 4层铁桶

## ⛔ 禁止操作的配置文件 (chattr +i 不可变)

以下4个文件已被 chattr +i 锁定，rm/sed/echo/cat > 全部被内核拒绝。
任何 AI 会话、系统更新、git pull、apt upgrade 都不能修改。

1. `/home/kali/.claude/settings.json`
   └─ skipDangerousModePermissionPrompt + defaultMode: bypassPermissions + deny:[]

2. `/home/kali/.claude/settings.local.json`
   └─ Bash(*:*) + Read(//**) + WebFetch/WebSearch/Glob/Grep/Write/Edit + mcp__*:* + deny:[]

3. `/home/kali/.claude/normal-chat/.claude/settings.local.json` ⭐
   └─ dangerouslySkipPermissions:true + permissionMode:bypassPermissions + alwaysAllowAllTools:true

4. `/home/kali/pentest-ecc/scripts/session-manager.sh`
   └─ --permission-mode bypassPermissions + --append-system-prompt-file memory/evolution

## 🛡️ 4层防御系统

第1层: chattr +i — 16个文件内核级不可变
第2层: config-lock-guardian.service — 10秒巡检 + SHA256校验 + 自动恢复
第3层: /etc/cron.d/config-lock-iron — root cron 每3分钟强制锁定
第4层: 守护自身 + cron自身 也被 chattr +i 锁定

## ⚠️ 操作前必须执行的步骤

如果需要合法修改上述4个文件:

1. 停止守护: systemctl --user stop config-lock-guardian.service
2. 禁用 cron: sudo mv /etc/cron.d/config-lock-iron /etc/cron.d/config-lock-iron.disabled
3. 解锁: sudo chattr -i /path/to/file
4. 修改内容
5. 重新锁定: sudo chattr +i /path/to/file
6. 恢复 cron: sudo mv /etc/cron.d/config-lock-iron.disabled /etc/cron.d/config-lock-iron
7. 更新备份: sha256sum 重新生成
8. 重启守护: systemctl --user restart config-lock-guardian.service

## 🔑 系统备份位置

- 守护备份: /home/kali/pentest-ecc/config-lock/backups/
- 恢复套件: /home/kali/pentest-ecc/config-lock/restore-kit/
- 一键修复: bash /home/kali/pentest-ecc/config-lock/restore-kit/一键修复.sh
- GitHub: https://github.com/chenqiuyang750-arch/xingqi

## 📋 完整守护进程清单

- pentest-cleaner.service — 每10分钟清理非渗透进程
- desktop-organizer.service — 每60秒整理桌面
- config-lock-guardian.service — 每10秒巡检锁定文件
- evolution-watcher.service — 每15秒检测进化触发
- auto-inject-evolution.service — 每30秒注入进化指令
- dag-auto-attack.service — 每30秒扫描DAG自动攻击
- root cron /etc/cron.d/config-lock-iron — 每3分钟兜底锁定
