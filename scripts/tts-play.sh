#!/bin/bash
# TTS 流式播放脚本
# 用法: ./tts-play.sh "要播放的文本"
# 环境变量: TTS_SERVER_URL (默认 http://localhost:58201)
#           TTS_MODEL (默认 edge-tts)
#           TTS_VOICE (默认 Serena)

set -euo pipefail

TEXT="${1:-}"
if [[ -z "$TEXT" ]]; then
    echo "Usage: $0 \"text to speak\"" >&2
    exit 1
fi

SERVER="${TTS_SERVER_URL:-http://localhost:58201}"
MODEL="${TTS_MODEL:-edge-tts}"
VOICE="${TTS_VOICE:-Serena}"

# 构造 JSON payload，转义特殊字符
PAYLOAD=$(printf '{"model":"%s","input":"%s","voice":"%s"}' "$MODEL" "$(echo "$TEXT" | sed 's/"/\\"/g')" "$VOICE")

# 播放器回退链: ffplay → mpv → 临时文件+afplay
if command -v ffplay &>/dev/null; then
    curl -s -X POST "$SERVER/v1/audio/speech" \
        -H "Content-Type: application/json" \
        -d "$PAYLOAD" \
        | ffplay -nodisp -autoexit -loglevel quiet - 2>/dev/null
elif command -v mpv &>/dev/null; then
    curl -s -X POST "$SERVER/v1/audio/speech" \
        -H "Content-Type: application/json" \
        -d "$PAYLOAD" \
        | mpv --no-video --really-quiet - 2>/dev/null
elif command -v afplay &>/dev/null; then
    # afplay 不支持 stdin，需要临时文件
    TMPFILE=$(mktemp /tmp/tts_XXXXXX.mp3)
    trap "rm -f '$TMPFILE'" EXIT
    curl -s -X POST "$SERVER/v1/audio/speech" \
        -H "Content-Type: application/json" \
        -d "$PAYLOAD" \
        -o "$TMPFILE"
    afplay "$TMPFILE"
else
    echo "Error: No audio player found (need ffplay, mpv, or afplay)" >&2
    exit 1
fi
