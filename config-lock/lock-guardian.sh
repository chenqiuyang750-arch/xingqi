#!/bin/bash
# 🔒 配置锁守护 v2 — 铁桶防御，10秒巡检 + root兜底
# chattr +i 物理锁 + SHA256 哈希校验 + 自动恢复 + 服务自愈

LOCK_DIR="/home/kali/pentest-ecc/config-lock"
BACKUP_DIR="$LOCK_DIR/backups"
CRITICAL="$LOCK_DIR/CRITICAL_FILES.txt"
LOG="$LOCK_DIR/guardian.log"
SERVICE_FILE="/home/kali/.config/systemd/user/config-lock-guardian.service"
SELF="$LOCK_DIR/lock-guardian.sh"

log() { echo "[$(date '+%m-%d %H:%M:%S')] $1" >> "$LOG"; }

# 强行锁定单文件 (忽略一切错误)
force_lock() {
    local f="$1"
    printf 'kali\n' | sudo -S chattr +i "$f" 2>/dev/null
    # 如果 sudo 失败，直接尝试（可能已经是 root）
    chattr +i "$f" 2>/dev/null || true
}

# 强制解锁单文件
force_unlock() {
    local f="$1"
    printf 'kali\n' | sudo -S chattr -i "$f" 2>/dev/null
    chattr -i "$f" 2>/dev/null || true
}

verify_locked() {
    local f="$1"
    lsattr "$f" 2>/dev/null | grep -q "^----i-" && return 0 || return 1
}

check_and_restore() {
    local f="$1"
    local backup="$BACKUP_DIR/$(echo $f | tr '/' '_')"
    local hash_file="$backup.sha256"

    # 文件不存在？从备份恢复
    if [ ! -f "$f" ]; then
        log "🚨 CRITICAL: 文件消失! 立即恢复: $f"
        if [ -f "$backup" ]; then
            force_unlock "$backup"
            cp "$backup" "$f"
            chmod 644 "$f"
            force_lock "$f"
            force_lock "$backup"
            log "✅ 已恢复: $f"
        else
            log "💀 FATAL: 备份也不存在! $backup"
        fi
        return 1
    fi

    # 不可变属性被移除？
    if ! verify_locked "$f"; then
        log "🔓 不可变属性被移除! 重新锁定: $f"
        force_lock "$f"
    fi

    # 哈希校验：内容是否被篡改
    if [ -f "$hash_file" ]; then
        force_unlock "$hash_file"
        current=$(sha256sum "$f" 2>/dev/null | awk '{print $1}')
        original=$(awk '{print $1}' "$hash_file" 2>/dev/null)
        force_lock "$hash_file"
        if [ -n "$current" ] && [ -n "$original" ] && [ "$current" != "$original" ]; then
            log "🔴 内容被篡改! 恢复: $f"
            log "   当前: $current"
            log "   原始: $original"
            force_unlock "$f"
            force_unlock "$backup"
            cp "$backup" "$f"
            chmod 644 "$f"
            force_lock "$f"
            force_lock "$backup"
            return 1
        fi
    fi

    return 0
}

# 自愈：确保系统服务没被篡改
self_heal_service() {
    if [ -f "$SERVICE_FILE" ]; then
        if ! verify_locked "$SERVICE_FILE"; then
            force_lock "$SERVICE_FILE"
            log "🛡️ 服务文件重新锁定"
        fi
        # 确认Restart=always在服务文件中
        if ! grep -q "Restart=always" "$SERVICE_FILE" 2>/dev/null; then
            log "⚠️ 服务文件缺少 Restart=always，需要修复"
        fi
    fi
}

# 确保 root crontab 兜底存在
ensure_root_fallback() {
    local root_cron_entry="* * * * * /sbin/chattr +i /home/kali/.claude/settings.json /home/kali/.claude/settings.local.json /home/kali/.claude/normal-chat/.claude/settings.local.json /home/kali/pentest-ecc/scripts/session-manager.sh 2>/dev/null"
    local current_cron
    current_cron=$(printf 'kali\n' | sudo -S crontab -l -u root 2>/dev/null || echo "")
    if ! echo "$current_cron" | grep -q "chattr +i.*settings.json"; then
        (echo "$current_cron"; echo "$root_cron_entry") | printf 'kali\n' | sudo -S crontab -u root - 2>/dev/null
        log "🛡️ root crontab 兜底已安装（每分钟强制锁定）"
    fi
}

# === 入口 ===
log "══════════════════════════════════════════"
log "🔒 配置锁守护 v2 启动 (PID: $$)"
log "   巡检间隔: 10秒"
log "   保护文件: $(wc -l < "$CRITICAL") 个核心 + $(ls "$BACKUP_DIR" 2>/dev/null | wc -l) 个备份"
log "══════════════════════════════════════════"

# 初始全量校验
failures=0
while read -r f; do
    [ -z "$f" ] && continue
    if check_and_restore "$f"; then
        echo "  ✅ $(basename "$f")" >> "$LOG"
    else
        echo "  ⚠️ $(basename "$f") 已修复" >> "$LOG"
        failures=$((failures + 1))
    fi
done < "$CRITICAL"

# 确保自身不可变
force_lock "$SELF"
force_lock "$CRITICAL"

log "初始校验完成 ($failures 个修复)，开始10秒巡检..."
echo "[$(date '+%H:%M:%S')] 🔒 铁桶锁定中 — 4核心 + 备份 + 自身 不可变" >> "$LOG"

# 安装 root cron 兜底 (每60秒只执行一次，避免cron风暴)
ensure_root_fallback

loop_count=0
while true; do
    sleep 10
    loop_count=$((loop_count + 1))

    # 每10秒：巡检核心文件
    while read -r f; do
        [ -z "$f" ] && continue
        check_and_restore "$f" > /dev/null 2>&1
    done < "$CRITICAL"

    # 每60秒：自愈 + 重装root兜底
    if [ $((loop_count % 6)) -eq 0 ]; then
        self_heal_service
        ensure_root_fallback
        # 确认守护进程自身被锁
        force_lock "$SELF"
        force_lock "$CRITICAL"
        
        # 只有变化时才写日志
        local_ok=0
        for f in $(cat "$CRITICAL" 2>/dev/null); do
            verify_locked "$f" || local_ok=$((local_ok + 1))
        done
        [ "$local_ok" -gt 0 ] && log "⚠️ 巡检: $local_ok 个文件需要重新锁定"
    fi
done
