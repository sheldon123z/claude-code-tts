#!/bin/bash
# TTS 健康检查 & 测试工具
# 用法: bash check-tts.sh [server_url]

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SERVER="${TTS_SERVER_URL:-${1:-http://127.0.0.1:58201}}"

echo "=== TTS Server Health Check ==="
echo "Server: $SERVER"
echo

# 健康检查
echo "--- Health ---"
health=$(curl -s "$SERVER/health" 2>/dev/null)
if [ $? -ne 0 ]; then
    echo "ERROR: Cannot connect to $SERVER"
    exit 1
fi
echo "$health" | python3 -m json.tool 2>/dev/null || echo "$health"

# 语音列表
echo
echo "--- Available Voices ---"
curl -s "$SERVER/v1/voices" | python3 -c "
import json, sys
data = json.load(sys.stdin)
for backend, info in data.items():
    voices = info.get('voices', [])
    print(f'  {backend}: {\", \".join(voices)}')
" 2>/dev/null

# 播放器检测
echo
echo "--- Audio Player ---"
if command -v ffplay &>/dev/null; then
    echo "Found: ffplay (streaming)"
elif command -v mpv &>/dev/null; then
    echo "Found: mpv (streaming)"
elif command -v afplay &>/dev/null; then
    echo "Found: afplay (file-based)"
else
    echo "WARNING: No audio player found (need ffplay, mpv, or afplay)"
fi

# 合成测试
echo
echo "--- Quick Test ---"
"$SCRIPT_DIR/tts-play.sh" "TTS服务测试成功"
if [ $? -eq 0 ]; then
    echo "OK: Audio played successfully"
else
    echo "FAIL: Audio playback failed"
fi
