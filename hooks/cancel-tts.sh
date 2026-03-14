#!/bin/bash
# Claude Code UserPromptSubmit Hook: 用户有新输入时取消待定的 TTS 通知
# 用户在 TTS_DELAY 秒内回来操作 = 注意力在屏幕上，无需语音提醒

PID_FILE="/tmp/claude-tts-pending.pid"

# 读取并丢弃 stdin（hook 规范要求）
cat > /dev/null

if [[ -f "$PID_FILE" ]]; then
    PID=$(cat "$PID_FILE" 2>/dev/null)
    if [[ -n "$PID" ]]; then
        kill "$PID" 2>/dev/null || true
    fi
    rm -f "$PID_FILE"
fi
