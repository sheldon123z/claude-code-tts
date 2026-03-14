#!/bin/bash
# Claude Code Stop Hook: 检测任务总结标记，预合成 + 延迟播放
# 流程：检测到标记 → 立即开始 TTS 合成（存临时文件）同时启动倒计时
#       倒计时结束 → 播放已合成好的音频（零延迟）
#       用户在倒计时内输入 → cancel-tts.sh kill 本进程，清理临时文件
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

    # TTS 配置
    SERVER="${TTS_SERVER_URL:-http://localhost:58201}"
    MODEL="${TTS_MODEL:-edge-tts}"
    VOICE="${TTS_VOICE:-Serena}"
    PAYLOAD=$(printf '{"model":"%s","input":"%s","voice":"%s"}' "$MODEL" "$(echo "$SUMMARY" | sed 's/"/\\"/g')" "$VOICE")

    # 后台进程：合成与倒计时并行，倒计时结束后立即播放
    (
        TMPFILE=$(mktemp /tmp/tts_XXXXXX.mp3)

        # 被 kill 时清理子进程和临时文件
        cleanup() {
            kill "$CURL_PID" "$SLEEP_PID" 2>/dev/null
            rm -f "$TMPFILE" "$PID_FILE"
        }
        trap cleanup TERM
        trap 'rm -f "$TMPFILE"' EXIT

        # 并行：TTS 合成 + 倒计时
        curl -s -X POST "$SERVER/v1/audio/speech" \
            -H "Content-Type: application/json" \
            -d "$PAYLOAD" \
            -o "$TMPFILE" 2>/dev/null &
        CURL_PID=$!

        sleep "$TTS_DELAY" &
        SLEEP_PID=$!

        # 等待两者都完成（合成通常几秒，倒计时30秒）
        wait $CURL_PID 2>/dev/null
        wait $SLEEP_PID 2>/dev/null

        # 两者都完成 + 未被 kill = 用户未输入，播放
        if [[ -s "$TMPFILE" ]]; then
            if command -v ffplay &>/dev/null; then
                ffplay -nodisp -autoexit -loglevel quiet "$TMPFILE" 2>/dev/null
            elif command -v mpv &>/dev/null; then
                mpv --no-video --really-quiet "$TMPFILE" 2>/dev/null
            elif command -v afplay &>/dev/null; then
                afplay "$TMPFILE" 2>/dev/null
            fi
        fi

        rm -f "$PID_FILE"
    ) &

    # 记录后台进程 PID，供 cancel-tts.sh 取消
    echo $! > "$PID_FILE"
fi

# 始终批准停止
printf '{"decision":"approve"}\n'
