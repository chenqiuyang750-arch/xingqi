#!/bin/bash
# 一键加载红队记忆到当前会话
# 用法: 在任何红队 cli-dev 会话中输入 /memory 或 source 此脚本

MEM_CORE="/home/kali/pentest-ecc/memory/memory-context.txt"
MEM_LIVE="/home/kali/pentest-ecc/memory/memory-live.txt"

echo "🧠 红队记忆加载中..."
echo ""
echo "=== 核心战法 ==="
cat "$MEM_CORE" 2>/dev/null

if [ -s "$MEM_LIVE" ] && [ "$(wc -l < "$MEM_LIVE")" -gt 1 ]; then
    echo ""
    echo "=== 最新发现 ==="
    cat "$MEM_LIVE" 2>/dev/null
fi

echo ""
echo "---"
echo "记忆统计:"
echo "  已完成会话: $(find /home/kali/pentest-ecc/memory/battle-log -name '*_summary.md' 2>/dev/null | wc -l)"
echo "  核心记忆:  $(wc -l < "$MEM_CORE" 2>/dev/null || echo 0) 行"
echo "  动态记忆:  $(wc -l < "$MEM_LIVE" 2>/dev/null || echo 0) 行"
echo "  守护状态:  $(systemctl --user is-active memory-daemon.service 2>/dev/null || echo '未运行')"
