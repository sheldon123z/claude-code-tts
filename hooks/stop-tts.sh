#!/bin/bash
# Claude Code Stop Hook: 检测任务总结标记，延迟播放 TTS
# 逻辑：检测到标记 → 启动后台延迟进程（默认30秒）→ 若用户在此期间有输入则取消播放
# 配合 cancel-tts.sh (UserPromptSubmit hook) 实现"用户不在时才提醒"

set -uo pipefail

PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
PID_FILE="/tmp/claude-tts-pending.pid"
TTS_DELAY="${TTS_DELAY:-30}"

# 读取 hook event JSON
EVENT=$(cat)

# 获取对话记录路径
TRANSCRIPT_PATH=$(echo "$EVENT" | jq -r '.transcript_path // empty' 2>/dev/null)

if [[ -z "$TRANSCRIPT_PATH" || ! -f "$TRANSCRIPT_PATH" ]]; then
    printf '{"decision":"approve"}\n'
    exit 0
fi

# 提取最后一条 assistant 消息的文本内容
LAST_ASSISTANT_TEXT=$(
    grep '"role":"assistant"' "$TRANSCRIPT_PATH" 2>/dev/null \
    | tail -1 \
    | jq -r '.message.content | if type == "array" then map(select(.type == "text")) | map(.text) | join("\n") elif type == "string" then . else empty end' 2>/dev/null
)

if [[ -z "$LAST_ASSISTANT_TEXT" ]]; then
    printf '{"decision":"approve"}\n'
    exit 0
fi

# 匹配总结标记: 【任务完成总结】...[[END_SUMMARY]]
SUMMARY=$(echo "$LAST_ASSISTANT_TEXT" | grep -oP '【任务完成总结】\K.*?(?=\[\[END_SUMMARY\]\])' 2>/dev/null | tail -1)

if [[ -n "$SUMMARY" ]]; then
    # 取消之前未播放的待定通知（如果有）
    if [[ -f "$PID_FILE" ]]; then
        OLD_PID=$(cat "$PID_FILE" 2>/dev/null)
        kill "$OLD_PID" 2>/dev/null || true
        rm -f "$PID_FILE"
    fi

    # 启动后台延迟播放进程
    (
        sleep "$TTS_DELAY"
        # sleep 结束后仍存活 = 用户未输入，播放通知
        "$PLUGIN_ROOT/scripts/tts-play.sh" "$SUMMARY" &>/dev/null
        rm -f "$PID_FILE"
    ) &

    # 记录后台进程 PID，供 cancel-tts.sh 取消
    echo $! > "$PID_FILE"
fi

# 始终批准停止
printf '{"decision":"approve"}\n'
