#!/bin/bash
# 🧬 实时进化监听器 v3 — 监控 tool-runs.md 变化，自动触发进化
# 每15秒扫描所有活跃会话，发现 [EVOLVE] 新标记立即执行 evolution-v2.py

WATCH_DIR="/home/kali/pentest-ecc/sessions"
EVO_SCRIPT="/home/kali/pentest-ecc/self-evolve-v2/evolution-v2.py"
STATE_FILE="/tmp/evolution-watcher-state.json"
LOG="/tmp/evolution-watcher.log"

log() { echo "[$(date '+%m-%d %H:%M:%S')] $1" >> "$LOG"; }

# 加载已处理状态
declare -A processed
if [ -f "$STATE_FILE" ]; then
    while IFS='=' read -r key val; do
        processed["$key"]="$val"
    done < "$STATE_FILE"
fi

save_state() {
    > "$STATE_FILE"
    for k in "${!processed[@]}"; do
        echo "$k=${processed[$k]}" >> "$STATE_FILE"
    done
}

log "══════════ 🧬 进化监听器 v3 启动 (PID $$) ═══════════"

while true; do
    sleep 15
    
    # 扫描所有会话的工具记录
    for report in "$WATCH_DIR"/rt-*/reports/tool-runs.md; do
        [ -f "$report" ] || continue
        session_id=$(echo "$report" | grep -oP 'rt-\d{8}-\d{6}-[^/]+' || true)
        [ -z "$session_id" ] && continue
        
        # 计算当前文件的指纹 (最后10行的md5)
        fingerprint=$(tail -10 "$report" 2>/dev/null | md5sum | awk '{print $1}')
        last_fp="${processed[$session_id]:-}"
        
        if [ "$fingerprint" != "$last_fp" ]; then
            # 统计本次新增的 [EVOLVE] 行
            evolve_lines=$(grep -c "\[EVOLVE" "$report" 2>/dev/null || echo 0)
            
            log "🔍 $session_id: 新进化标记 → 触发进化 (${evolve_lines} 条EVOLVE)"
            
            # 执行进化脚本
            output=$(cd /home/kali/pentest-ecc/self-evolve-v2 && python3 "$EVO_SCRIPT" scan 2>&1 | tail -3)
            output2=$(cd /home/kali/pentest-ecc/self-evolve-v2 && python3 "$EVO_SCRIPT" inject 2>&1 | tail -3)
            
            log "   scan: $output"
            log "   inject: $output2"
            
            # 更新指纹
            processed["$session_id"]="$fingerprint"
            save_state
            
            # 验证结果
            tech_count=$(python3 -c "import sqlite3; c=sqlite3.connect('/home/kali/pentest-ecc/self-evolve-v2/evolution-v2.db'); print(c.execute('select count(*) from technique_scores').fetchone()[0])" 2>/dev/null)
            log "   ✅ 进化完成 — 技术库: ${tech_count} 条"
        fi
    done
done
