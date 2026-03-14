#!/bin/bash
# Claude Code Stop Hook: 检测任务总结标记并触发 TTS 播放
# 从 stdin 读取 hook event JSON，提取 transcript，匹配总结标记，后台播放

set -uo pipefail

PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"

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
    # 后台播放，不阻塞 Claude Code
    "$PLUGIN_ROOT/scripts/tts-play.sh" "$SUMMARY" &>/dev/null &
fi

# 始终批准停止
printf '{"decision":"approve"}\n'
