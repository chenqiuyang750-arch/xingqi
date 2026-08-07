#!/bin/bash
# 🧠 红队记忆守护 v2 — 只追加新发现，不覆盖核心记忆
MEM_DIR="/home/kali/pentest-ecc/memory"
BATTLE_DIR="$MEM_DIR/battle-log"
SESSION_DIR="/home/kali/pentest-ecc/sessions"
LOG="$MEM_DIR/memory.log"

# 核心记忆（手动维护）+ 动态记忆（守护自动追加）
CORE_CONTEXT="$MEM_DIR/memory-context.txt"
LIVE_CONTEXT="$MEM_DIR/memory-live.txt"

log_msg() { echo "[$(date '+%m-%d %H:%M:%S')] $1" >> "$LOG"; }

scan_and_append() {
    local new_count=0
    local now=$(date +%s)

    for session in "$SESSION_DIR"/rt-*; do
        [ -d "$session" ] || continue
        local sid=$(basename "$session")
        [ -f "$BATTLE_DIR/$sid.done" ] && continue

        local report="$session/reports/final-report.md"
        local tool_runs="$session/reports/tool-runs.md"
        [ -f "$report" ] || [ -f "$tool_runs" ] || continue

        log_msg "📋 分析: $sid"

        # 只提取有实际战果的行
        local findings=$(grep -iE "(CRITICAL|success|成功|提取|extracted|泄露|exposed|BYPASS|绕过|RCE|SQLi|IDOR|PII|credentials)" \
            "$report" 2>/dev/null | grep -vE "^\s*$|BLOCKED|失败|❌" | head -5)

        if [ -n "$findings" ]; then
            echo "" >> "$LIVE_CONTEXT"
            echo "### $(echo $sid | sed 's/rt-[0-9]*-[0-9]*-//') ($(date +%m-%d))" >> "$LIVE_CONTEXT"
            echo "$findings" | sed 's/^/  - /' >> "$LIVE_CONTEXT"
            new_count=$((new_count + 1))
        fi

        touch "$BATTLE_DIR/$sid.done"
    done

    [ $new_count -gt 0 ] && log_msg "✅ 追加 $new_count 个新发现"

    # 保持动态记忆在 100 行以内
    local lines=$(wc -l < "$LIVE_CONTEXT" 2>/dev/null || echo 0)
    if [ "$lines" -gt 100 ]; then
        tail -100 "$LIVE_CONTEXT" > "$LIVE_CONTEXT.tmp" && mv "$LIVE_CONTEXT.tmp" "$LIVE_CONTEXT"
        log_msg "🧹 动态记忆裁剪到 100 行"
    fi
}

# 初始化动态记忆
[ -f "$LIVE_CONTEXT" ] || echo "<!-- MEMORY-LIVE:START -->" > "$LIVE_CONTEXT"

log_msg "==== 🧠 v2 守护启动 (PID $$) ===="

while true; do
    scan_and_append
    sleep 600  # 每 10 分钟
done
