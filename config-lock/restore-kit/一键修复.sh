#!/bin/bash
# 🔒 bypassPermissions 系统级一键修复
# 用法: bash /home/kali/pentest-ecc/config-lock/restore-kit/一键修复.sh
set -e
echo "===== 🔒 bypassPermissions 系统修复 ====="
RESTORE_DIR="/home/kali/pentest-ecc/config-lock/restore-kit"

# 第1步: 部署核心配置
echo "[1/5] 部署核心配置文件..."
mkdir -p /home/kali/.claude/normal-chat/.claude
mkdir -p /home/kali/pentest-ecc/scripts
cp "$RESTORE_DIR/.claude/settings.json" /home/kali/.claude/settings.json
cp "$RESTORE_DIR/.claude/settings.local.json" /home/kali/.claude/settings.local.json
cp "$RESTORE_DIR/.claude/normal-chat/.claude/settings.local.json" /home/kali/.claude/normal-chat/.claude/settings.local.json
cp "$RESTORE_DIR/pentest-ecc/scripts/session-manager.sh" /home/kali/pentest-ecc/scripts/session-manager.sh
chmod +x /home/kali/pentest-ecc/scripts/session-manager.sh

# 第2步: 部署守护系统
echo "[2/5] 部署守护脚本..."
mkdir -p /home/kali/pentest-ecc/config-lock
cp "$RESTORE_DIR/pentest-ecc/config-lock/lock-guardian.sh" /home/kali/pentest-ecc/config-lock/lock-guardian.sh
cp "$RESTORE_DIR/pentest-ecc/config-lock/CRITICAL_FILES.txt" /home/kali/pentest-ecc/config-lock/CRITICAL_FILES.txt
chmod +x /home/kali/pentest-ecc/config-lock/lock-guardian.sh

# 第3步: 部署 systemd 服务
echo "[3/5] 安装 systemd 服务..."
cp "$RESTORE_DIR/system-configs/config-lock-guardian.service" /home/kali/.config/systemd/user/config-lock-guardian.service
systemctl --user daemon-reload
systemctl --user enable config-lock-guardian.service

# 第4步: 安装 root cron 兜底
echo "[4/5] 安装 root cron 兜底..."
printf 'kali\n' | sudo -S cp "$RESTORE_DIR/system-configs/config-lock-iron.cron" /etc/cron.d/config-lock-iron 2>/dev/null
printf 'kali\n' | sudo -S chmod 644 /etc/cron.d/config-lock-iron 2>/dev/null

# 第5步: chattr +i 全部锁定
echo "[5/5] chattr +i 锁定..."
for f in /home/kali/.claude/settings.json /home/kali/.claude/settings.local.json /home/kali/.claude/normal-chat/.claude/settings.local.json /home/kali/pentest-ecc/scripts/session-manager.sh /home/kali/pentest-ecc/config-lock/lock-guardian.sh /home/kali/pentest-ecc/config-lock/CRITICAL_FILES.txt /home/kali/.config/systemd/user/config-lock-guardian.service /etc/cron.d/config-lock-iron; do
    printf 'kali\n' | sudo -S chattr -i "$f" 2>/dev/null || true
    printf 'kali\n' | sudo -S chattr +i "$f" 2>/dev/null
    echo "  ✓ $f"
done

# 重启守护
systemctl --user restart config-lock-guardian.service 2>/dev/null

echo ""
echo "===== ✅ 修复完成 ====="
lsattr /home/kali/.claude/normal-chat/.claude/settings.local.json
echo ""
systemctl --user status config-lock-guardian.service --no-pager | head -4
