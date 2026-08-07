#!/usr/bin/env bash
# 会话边界守卫 - 防止串频道
# 检查当前操作是否在正确的会话上下文中执行
# v3: 使用终端专属目标文件

set -euo pipefail

TARGET_DIR="/home/kali/pentest-ecc/targets"
GUARD_LOG="/tmp/ecc-session-guard.log"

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

get_my_target_file() {
    local term_id=$(get_terminal_id)
    echo "$TARGET_DIR/active_target.${term_id}"
}

log() {
    echo "[$(date '+%H:%M:%S')][GUARD] $*" >> "$GUARD_LOG"
}

# 检查环境变量一致性（使用终端专属文件）
check_env_consistency() {
    local env_target="${PENTEST_TARGET:-}"
    local my_target_file=$(get_my_target_file)
    local file_target=""

    if [ -f "$my_target_file" ]; then
        file_target=$(cat "$my_target_file")
    fi

    # 如果环境变量和文件都不存在，允许
    if [ -z "$env_target" ] && [ -z "$file_target" ]; then
        return 0
    fi

    # 如果环境变量和文件不一致，报错
    if [ -n "$env_target" ] && [ -n "$file_target" ]; then
        if [ "$env_target" != "$file_target" ]; then
            log "串频道检测! 环境变量='$env_target' 文件='$file_target'"
            echo -e "\033[31m[ECC] 错误: 检测到会话不一致！\033[0m" >&2
            echo -e "\033[31m[ECC]   环境变量 PENTEST_TARGET=$env_target\033[0m" >&2
            echo -e "\033[31m[ECC]   目标文件=$file_target\033[0m" >&2
            echo -e "\033[33m[ECC]   这可能是因为串频道导致的上下文污染\033[0m" >&2
            echo -e "\033[33m[ECC]   请运行: end_session 后重新 start_session\033[0m" >&2
            return 1
        fi
    fi

    return 0
}

main() {
    check_env_consistency || return $?
    return 0
}

main
