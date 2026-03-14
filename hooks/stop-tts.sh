#!/bin/bash
# Claude Code Stop Hook: 检测任务总结标记，预合成 + 延迟播放
# 关键设计：
#   1. 读完 stdin 后立即输出 approve + exit，绝不阻塞 Claude Code
#   2. 所有处理交给完全脱离的后台进程（关闭所有 FD）
#   3. TTS 进程轮询 transcript 行数变化来检测用户新消息

set -uo pipefail

PID_FILE="/tmp/claude-tts-pending.pid"
TTS_DELAY="${TTS_DELAY:-10}"
DEBUG_LOG="/tmp/claude-tts-debug.log"

# 必须先读完 stdin
EVENT=$(cat)

# 保存 event 到临时文件供后台进程使用
TMPEVT=$(mktemp /tmp/tts_evt_XXXXXX.json)
echo "$EVENT" > "$TMPEVT"

# 提取 transcript_path 用于活动检测
TRANSCRIPT_PATH=$(echo "$EVENT" | jq -r '.transcript_path // empty' 2>/dev/null)

# 完全脱离的后台进程：关闭所有 FD，disown
bash -c '
    TMPEVT="$1"
    TRANSCRIPT_PATH="$2"
    PID_FILE="$3"
    TTS_DELAY="$4"
    DEBUG_LOG="$5"

    echo "=== $(date) ===" >> "$DEBUG_LOG"

    # 提取当前回复内容
    LAST_ASSISTANT_TEXT=$(jq -r "
        .last_assistant_message
        | if type == \"string\" then .
          elif type == \"object\" then .content | if type == \"array\" then map(select(.type == \"text\")) | map(.text) | join(\"\n\") elif type == \"string\" then . else empty end
          else empty end" "$TMPEVT" 2>/dev/null)
    rm -f "$TMPEVT"

    if [[ -z "$LAST_ASSISTANT_TEXT" ]]; then
        echo "EXIT: empty text" >> "$DEBUG_LOG"
        exit 0
    fi

    SUMMARY=$(echo "$LAST_ASSISTANT_TEXT" | sed -n "s/.*【任务完成总结】\(.*\)\[\[END_SUMMARY\]\].*/\1/p" | tail -1)
    echo "SUMMARY=$SUMMARY" >> "$DEBUG_LOG"

    if [[ -z "$SUMMARY" ]]; then
        exit 0
    fi

    # 取消之前的待定通知
    if [[ -f "$PID_FILE" ]]; then
        OLD_PID=$(cat "$PID_FILE" 2>/dev/null)
        kill "$OLD_PID" 2>/dev/null || true
        rm -f "$PID_FILE"
    fi

    # 等待 3 秒让 Claude Code 把当前回复写入 transcript，再记录基线
    sleep 3

    BASELINE_LINES=0
    if [[ -n "$TRANSCRIPT_PATH" && -f "$TRANSCRIPT_PATH" ]]; then
        BASELINE_LINES=$(wc -l < "$TRANSCRIPT_PATH" 2>/dev/null || echo 0)
    fi
    echo "BASELINE_LINES=$BASELINE_LINES" >> "$DEBUG_LOG"

    # TTS 合成
    SERVER="${TTS_SERVER_URL:-http://localhost:58201}"
    MODEL="${TTS_MODEL:-edge-tts}"
    VOICE="${TTS_VOICE:-Serena}"
    PAYLOAD=$(printf "{\"model\":\"%s\",\"input\":\"%s\",\"voice\":\"%s\"}" "$MODEL" "$(echo "$SUMMARY" | sed "s/\"/\\\\\"/g")" "$VOICE")

    TMPFILE=$(mktemp /tmp/tts_XXXXXX.mp3)
    echo $$ > "$PID_FILE"

    # 立即开始合成
    curl -s -X POST "$SERVER/v1/audio/speech" \
        -H "Content-Type: application/json" \
        -d "$PAYLOAD" \
        -o "$TMPFILE" 2>/dev/null &
    CURL_PID=$!

    # 剩余等待时间（已经等了 3 秒）
    REMAINING=$((TTS_DELAY - 3))
    if [[ "$REMAINING" -lt 1 ]]; then
        REMAINING=1
    fi

    # 轮询：每秒检查 transcript 行数是否增加（用户有新消息）
    CANCELLED=false
    for i in $(seq 1 "$REMAINING"); do
        sleep 1
        if [[ -n "$TRANSCRIPT_PATH" && -f "$TRANSCRIPT_PATH" ]]; then
            CURRENT_LINES=$(wc -l < "$TRANSCRIPT_PATH" 2>/dev/null || echo 0)
            if [[ "$CURRENT_LINES" -gt "$BASELINE_LINES" ]]; then
                echo "CANCELLED: new messages ($BASELINE_LINES -> $CURRENT_LINES lines)" >> "$DEBUG_LOG"
                CANCELLED=true
                break
            fi
        fi
    done

    # 等待合成完成
    wait $CURL_PID 2>/dev/null

    if [[ "$CANCELLED" == "true" ]]; then
        rm -f "$TMPFILE" "$PID_FILE"
        exit 0
    fi

    # 播放
    if [[ -s "$TMPFILE" ]]; then
        echo "PLAYING audio" >> "$DEBUG_LOG"
        if command -v ffplay &>/dev/null; then
            ffplay -nodisp -autoexit -loglevel quiet "$TMPFILE" 2>/dev/null
        elif command -v mpv &>/dev/null; then
            mpv --no-video --really-quiet "$TMPFILE" 2>/dev/null
        elif command -v afplay &>/dev/null; then
            afplay "$TMPFILE" 2>/dev/null
        fi
    fi

    rm -f "$TMPFILE" "$PID_FILE"
' _ "$TMPEVT" "$TRANSCRIPT_PATH" "$PID_FILE" "$TTS_DELAY" "$DEBUG_LOG" </dev/null >/dev/null 2>&1 &
disown $! 2>/dev/null

# 立即输出 approve 并退出
printf '{"decision":"approve"}\n'
exit 0
