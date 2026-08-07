#!/usr/bin/env bash
# ECC 会话管理器 v3 - 防串频道 + 多终端隔离
# 每个终端/PID 使用独立的会话标识，彻底防止串聊天会话
# 用法: source session-manager.sh && start_session <target>

set -euo pipefail

SESSION_DIR="/home/kali/pentest-ecc/sessions"
TARGET_DIR="/home/kali/pentest-ecc/targets"
HOOK_LOG="/tmp/ecc-session-hook.log"

mkdir -p "$SESSION_DIR" "$TARGET_DIR"

# ====== 终端/PID 唯一标识 ======
# 每个 Claude Code 进程有唯一的 PID，用这个做隔离
get_terminal_id() {
    if [ -n "${ECC_TERMINAL_ID:-}" ]; then
        printf "%s" "$ECC_TERMINAL_ID"
        return
    fi
    local tty_output
    tty_output=$(tty 2>/dev/null || true)
    if [ -z "$tty_output" ] || [[ "$tty_output" == "not a tty"* ]]; then
        tty_output="tty-$$"
    fi
    local term_id="term-${PPID}-${tty_output//\//_}"
    printf "%s" "$term_id"
}

# 当前终端的专属目标文件
get_my_target_file() {
    local term_id=$(get_terminal_id)
    echo "$TARGET_DIR/active_target.${term_id}"
}

# 当前终端的专属会话 ID 文件
get_my_session_file() {
    local term_id=$(get_terminal_id)
    echo "$TARGET_DIR/active_session.${term_id}"
}

log() {
    echo "[$(date '+%H:%M:%S')][$(get_terminal_id | cut -c1-20)] $*" | tee -a "$HOOK_LOG"
}

cleanup_stale_sessions() {
    local f term_id pid tty_part tty_path session_file stale
    for f in "$TARGET_DIR"/active_target.*; do
        [ -f "$f" ] || continue
        term_id="${f#*active_target.}"
        pid=""
        tty_path=""
        stale=0

        if [[ "$term_id" =~ ^term-([0-9]+)-(.+)$ ]]; then
            pid="${BASH_REMATCH[1]}"
            tty_part="${BASH_REMATCH[2]}"
            tty_path="/${tty_part//_//}"
        fi

        # gnome-terminal-server 的 PID 会长期存在，所以优先用 TTY 是否还存在判断。
        if [ -n "$tty_path" ] && [ ! -e "$tty_path" ]; then
            stale=1
        elif [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then
            stale=1
        fi

        if [ "$stale" = "1" ]; then
            session_file="$TARGET_DIR/active_session.$term_id"
            rm -f "$f" "$session_file"
            log "已清理过期会话锁: $term_id"
        fi
    done
}

# 验证目标格式
validate_target() {
    local target="$1"
    if [[ "$target" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(/[0-9]+)?$ ]] || \
       [[ "$target" =~ ^[a-zA-Z0-9]([a-zA-Z0-9.-]*[a-zA-Z0-9])?\.[a-zA-Z]{2,}$ ]]; then
        return 0
    fi
    log "错误: 无效目标格式 '$target'"
    return 1
}

# 启动新会话（绑定到当前终端）
start_session() {
    local target="$1"
    local session_id="${ECC_SESSION_ID_OVERRIDE:-$(date +%s)-$(echo "$target" | md5sum | cut -c1-8)-$(echo $$ | md5sum | cut -c1-4)}"
    local my_target_file=$(get_my_target_file)
    local my_session_file=$(get_my_session_file)
    
    validate_target "$target" || return 1
    cleanup_stale_sessions
    
    # 检查当前终端是否有活跃会话
    if [ -f "$my_target_file" ]; then
        local current="$(cat "$my_target_file")"
        if [ "$current" != "$target" ]; then
            log "当前终端已有会话: $current，正在切换..."
            end_session
        fi
    fi
    
    # 写入当前终端的专属目标文件
    echo "$target" > "$my_target_file"
    echo "$session_id" > "$my_session_file"
    
    # 设置环境变量
    export PENTEST_TARGET="$target"
    export ECC_TERMINAL_ID=$(get_terminal_id)
    export PENTEST_SESSION_ID="$session_id"
    local colors=(red green blue yellow)
    export CLAUDE_COLOR="${colors[$((RANDOM % ${#colors[@]}))]}"
    
    # 创建会话目录
    mkdir -p "$SESSION_DIR/$session_id"
    
    log "=========================================="
    log "会话启动: $session_id"
    log "目标:     $target"
    log "终端:     $(get_terminal_id)"
    log "颜色:     $CLAUDE_COLOR"
    log "=========================================="
    
    # 写入会话元数据
    cat > "$SESSION_DIR/$session_id/meta.json" << JSONEOF
{
    "session_id": "$session_id",
    "target": "$target",
    "terminal_id": "$(get_terminal_id)",
    "pid": "$$",
    "start_time": "$(date -Iseconds)",
    "color": "$CLAUDE_COLOR",
    "status": "active"
}
JSONEOF
    
    # 打印其他活跃终端（如果有）
    local other_sessions=$(list_other_sessions)
    if [ -n "$other_sessions" ]; then
        echo -e "\033[33m[ECC] 警告: 检测到其他终端有活跃会话:\033[0m"
        echo "$other_sessions"
        echo -e "\033[33m[ECC] 当前终端目标: $target\033[0m"
    fi

    # CTF 模式自动注册到 DAG（但不触发 worker，等用户说"开始"再跑）
    if [[ "$target" == *"ctf"* ]] || [[ "$target" == *"dasctf"* ]] || [[ "$target" == *"flag"* ]]; then
        python3 -c "
import sqlite3, json, os
from datetime import datetime, timezone
DB = '/home/kali/.claude/claude_code_x.db'
PID = '$session_id'
TGT = '$target'
DIR = '$SESSION_DIR/$session_id'
conn = sqlite3.connect(DB)
cur = conn.cursor()
now = datetime.now(timezone.utc).isoformat()
cur.execute('''INSERT OR REPLACE INTO redteam_projects
    (redteam_id, target, mode, template, status, project_dir, created_at, updated_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?)''', (PID, TGT, 'deep', 'ctf-auto', 'created', DIR, now, now))
cur.execute('''INSERT OR REPLACE INTO project_objectives
    (project_id, objective_type, desired_outcome, terminal_state, coverage_round, created_at, updated_at)
    VALUES (?, ?, ?, ?, ?, ?, ?)''', (PID, 'ctf_completion', 'solve_all_challenges', '', 0, now, now))
for cat, item in [('CTF_Recon','CTF 信息收集'),('CTF_Web','Web 挑战'),('CTF_Pwn','Pwn 挑战'),('CTF_Rev','逆向挑战'),('CTF_Crypto','密码学挑战'),('CTF_Forensics','取证挑战'),('CTF_Flag','Flag提取')]:
    cur.execute('SELECT id FROM coverage_items WHERE project_id=? AND category=?', (PID, cat))
    if not cur.fetchone():
        cur.execute('INSERT INTO coverage_items (project_id, category, item, status, updated_at) VALUES (?,?,?,\"pending\",?)', (PID, cat, item, now))
os.makedirs(f'{DIR}/evidence/raw-tools', exist_ok=True)
os.makedirs(f'{DIR}/reports', exist_ok=True)
with open(f'{DIR}/redteam.json', 'w') as f:
    json.dump({'redteam_id':PID,'target':TGT,'mode':'deep','mode_text':'深度 CTF','assets':'owned','asset_text':'CTF 目标','data':'authorized','template':'ctf-auto','objective_type':'ctf_completion','desired_outcome':'flag_captured','ctf_mode':True,'created_at':now}, f, indent=2)
conn.commit()
conn.close()
" 2>/dev/null || true
    fi

    # 自动进入 Claude 对话（仅首次启动，不是被 source 的 continue 场景）
    if [ -z "${CLAUDE_ALREADY_LAUNCHED:-}" ] && [ -z "${ECC_SESSION_ID_OVERRIDE:-}" ]; then
        export CLAUDE_ALREADY_LAUNCHED=1
        # 查找 claude 可执行文件
        local claude_bin=""
        for candidate in /home/kali/Claude/cli-dev /home/kali/Claude/cli /home/kali/.bun/bin/claude /usr/local/bin/claude $(which claude 2>/dev/null || true); do
            if [ -x "$candidate" ]; then
                claude_bin="$candidate"
                break
            fi
        done
        if [ -n "$claude_bin" ]; then
            echo -e "\033[32m[ECC] 自动进入 Claude 对话（免确认模式）...\033[0m"
            cd "$SESSION_DIR/$session_id"
            # 检查是否有 redteam-prompt.txt
            local prompt_file="$SESSION_DIR/$session_id/redteam-prompt.txt"
            if [ -f "$prompt_file" ]; then
                exec "$claude_bin" --bare --permission-mode bypassPermissions --append-system-prompt-file "/home/kali/pentest-ecc/memory/memory-context.txt" --append-system-prompt-file "/home/kali/pentest-ecc/self-evolve-v2/auto-evolve-instructions.txt" --append-system-prompt-file "$prompt_file"
            else
                exec "$claude_bin" --bare --permission-mode bypassPermissions --append-system-prompt-file "/home/kali/pentest-ecc/memory/memory-context.txt" --append-system-prompt-file "/home/kali/pentest-ecc/self-evolve-v2/auto-evolve-instructions.txt"
            fi
        fi
    fi

    return 0
}

# 结束当前终端的会话
end_session() {
    local my_target_file=$(get_my_target_file)
    local my_session_file=$(get_my_session_file)
    
    if [ ! -f "$my_target_file" ]; then
        log "当前终端没有活跃会话"
        return 0
    fi
    
    local target="$(cat "$my_target_file" 2>/dev/null || echo 'unknown')"
    local session_id="$(cat "$my_session_file" 2>/dev/null || echo 'unknown')"
    
    log "=========================================="
    log "会话结束: $session_id"
    log "目标:     $target"
    log "终端:     $(get_terminal_id)"
    log "=========================================="
    
    # 更新元数据
    if [ -f "$SESSION_DIR/$session_id/meta.json" ]; then
        python3 -c "
import json
with open('$SESSION_DIR/$session_id/meta.json') as f:
    m = json.load(f)
m['status'] = 'completed'
m['end_time'] = '$(date -Iseconds)'
with open('$SESSION_DIR/$session_id/meta.json', 'w') as f:
    json.dump(m, f, indent=2)
" 2>/dev/null || true
    fi
    
    # 只清除当前终端的文件
    rm -f "$my_target_file" "$my_session_file"
    unset PENTEST_TARGET PENTEST_SESSION_ID
    
    return 0
}

# 获取当前终端的目标
get_target() {
    local my_target_file=$(get_my_target_file)
    if [ -f "$my_target_file" ]; then
        cat "$my_target_file"
    else
        echo ""
    fi
}

# 验证目标（当前终端）
verify_target() {
    local cmd_target="${1:-}"
    local my_target_file=$(get_my_target_file)
    
    if [ ! -f "$my_target_file" ]; then
        log "错误: 当前终端没有活跃目标。请先运行 start_session <target>"
        return 1
    fi
    
    local active_target="$(cat "$my_target_file")"
    
    if [ -z "$cmd_target" ]; then
        return 0
    fi
    
    if [ "$cmd_target" != "$active_target" ]; then
        log "错误: 目标不匹配！"
        log "  命令目标: $cmd_target"
        log "  活跃目标: $active_target"
        log "  操作已阻止，防止串频道"
        return 1
    fi
    
    return 0
}

# 列出其他终端的活跃会话
list_other_sessions() {
    local my_term_id=$(get_terminal_id)
    local found=""
    
    for f in "$TARGET_DIR"/active_target.*; do
        if [ -f "$f" ]; then
            local term_id="${f#*active_target.}"
            if [ "$term_id" != "$my_term_id" ]; then
                local other_target=$(cat "$f" 2>/dev/null || echo "?")
                found="$found  - 终端 $term_id → $other_target\n"
            fi
        fi
    done
    echo -e "$found"
}

# 列出所有会话
list_sessions() {
    cleanup_stale_sessions
    echo "=== 当前终端 ==="
    local my_target=$(get_target)
    if [ -n "$my_target" ]; then
        echo "  [活跃] $(get_terminal_id | cut -c1-30) → $my_target"
    else
        echo "  (无活跃会话)"
    fi
    
    echo ""
    echo "=== 其他终端 ==="
    local others=$(list_other_sessions)
    if [ -n "$others" ]; then
        echo "$others"
    else
        echo "  (无)"
    fi
    
    echo ""
    echo "=== 历史会话 ==="
    for session_dir in "$SESSION_DIR"/*/; do
        if [ -f "$session_dir/meta.json" ]; then
            python3 -c "
import json
with open('${session_dir}meta.json') as f:
    m = json.load(f)
print(f\"  [{m['status']}] {m['session_id'][:16]}... -> {m['target']} ({m.get('start_time','?')})\")
" 2>/dev/null || true
        fi
    done 2>/dev/null | tail -10
}

echo "ECC 会话管理器 v3 已加载 (多终端隔离)"
echo "命令: start_session <target> | end_session | get_target | list_sessions | verify_target [target]"
