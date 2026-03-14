# CLAUDE.md

## 项目概述

claude-code-tts 是 Claude Code 的任务完成语音通知插件。通过 Stop hook 自动检测回复中的总结标记 `【任务完成总结】...[[END_SUMMARY]]`，调用局域网 TTS 服务合成语音并流式播放。

## 架构

```
Claude Code 回复 → Stop hook 读取 transcript → 正则匹配总结标记 → tts-play.sh 后台播放
                                                                        ↓
                                                            curl TTS API | ffplay 流式播放
```

## 常用命令

```bash
# 测试播放
TTS_SERVER_URL=http://192.168.110.219:58201 ./scripts/tts-play.sh "测试语音"

# 健康检查
TTS_SERVER_URL=http://192.168.110.219:58201 bash scripts/check-tts.sh
```

## 配置

环境变量：
- `TTS_SERVER_URL` — TTS 服务地址（必需）
- `TTS_MODEL` — TTS 模型（默认 edge-tts）
- `TTS_VOICE` — 语音名称（默认 Serena）

## 开发注意事项

- Stop hook 必须始终输出 `{"decision":"approve"}` 以避免阻塞 Claude Code
- TTS 播放在后台执行，不阻塞主流程
- 播放器回退链：ffplay → mpv → 临时文件+afplay
- 总结标记格式 `【任务完成总结】...[[END_SUMMARY]]` 是 Skill 和 Hook 的契约
- hook 通过 `${CLAUDE_PLUGIN_ROOT}` 定位脚本，确保路径可移植
