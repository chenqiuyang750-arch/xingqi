#!/bin/bash
# 检查所有配置锁状态
echo "╔══════════════════════════════════════════════╗"
echo "║       🔒 配置锁状态检查                      ║"
echo "╠══════════════════════════════════════════════╣"
CRITICAL="/home/kali/pentest-ecc/config-lock/CRITICAL_FILES.txt"
BACKUP_DIR="/home/kali/pentest-ecc/config-lock/backups"
ALL_OK=true

while read -r f; do
    [ -z "$f" ] && continue
    name=$(basename "$f")

    # 不可变检查
    if lsattr "$f" 2>/dev/null | grep -q "^----i-"; then
        immut="🔒 不可变"
    else
        immut="🔓 可修改"
        ALL_OK=false
    fi

    # 哈希检查
    backup="$BACKUP_DIR/$(echo $f | tr '/' '_').sha256"
    if [ -f "$backup" ]; then
        current=$(sha256sum "$f" 2>/dev/null | awk '{print $1}')
        original=$(awk '{print $1}' "$backup" 2>/dev/null)
        if [ "$current" = "$original" ]; then
            hash="✅ 一致"
        else
            hash="⚠️ 不一致"
            ALL_OK=false
        fi
    else
        hash="❓ 无备份"
    fi

    printf "  %-45s %s  %s\n" "$name" "$immut" "$hash"
done < "$CRITICAL"

echo "╠══════════════════════════════════════════════╣"
echo "║  守护状态: $(systemctl --user is-active config-lock-guardian.service 2>/dev/null || echo '未运行')"
echo "║  备份目录: $BACKUP_DIR"
echo "║  守护日志: /home/kali/pentest-ecc/config-lock/guardian.log"
echo "╚══════════════════════════════════════════════╝"

$ALL_OK && echo "✅ 全部锁定中" || echo "⚠️ 有文件异常，守护会自动恢复"
