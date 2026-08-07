#!/usr/bin/env bash
# 会话日志记录器 - 记录所有工具调用到会话日志
# v3: 使用终端专属目标文件

set -euo pipefail

SESSION_DIR="/home/kali/pentest-ecc/sessions"
TARGET_DIR="/home/kali/pentest-ecc/targets"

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

TARGET_FILE="$TARGET_DIR/active_target.$(get_terminal_id)"
SESSION_FILE="$TARGET_DIR/active_session.$(get_terminal_id)"

if [ ! -f "$SESSION_FILE" ] || [ ! -f "$TARGET_FILE" ]; then
    exit 0
fi

session_id=$(cat "$SESSION_FILE" 2>/dev/null || echo "unknown")
target=$(cat "$TARGET_FILE" 2>/dev/null || echo "unknown")
tool="${CLAUDE_TOOL_NAME:-unknown}"
input_preview=$(echo "${CLAUDE_TOOL_INPUT:-}" | head -c 200)

mkdir -p "$SESSION_DIR/$session_id"

# 追加到会话日志
echo "[$(date -Iseconds)] tool=$tool target=$target input=${input_preview}" >> "$SESSION_DIR/$session_id/tool.log"

# 更新调用计数
count_file="$SESSION_DIR/$session_id/call_count"
echo $(($(cat "$count_file" 2>/dev/null || echo 0) + 1)) > "$count_file"
