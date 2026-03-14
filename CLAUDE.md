# CLAUDE.md

## 项目概述

claude-code-tts 是 Claude Code 的任务完成语音通知插件。通过 Stop hook 自动检测回复中的总结标记 `【任务完成总结】...[[END_SUMMARY]]`，延迟 30 秒后播放语音通知。若用户在 30 秒内有新输入（说明注意力在屏幕上），自动取消播放。

## 架构

```
Claude Code 回复 → Stop hook 匹配标记 → 后台进程启动
                                          ├── curl 合成音频 → 临时文件（立即开始）
                                          └── sleep 30s 倒计时（并行）
                                                ↓
                                          两者都完成 → 播放临时文件
                                                ↑
                                    UserPromptSubmit hook
                                    用户有输入 → kill 进程 + 清理临时文件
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
- `TTS_DELAY` — 延迟播放秒数（默认 10）

## 开发注意事项

- Stop hook 必须始终输出 `{"decision":"approve"}` 以避免阻塞 Claude Code
- TTS 播放通过后台延迟进程执行（sleep + play），PID 写入 `/tmp/claude-tts-pending.pid`
- UserPromptSubmit hook 通过 kill PID 取消待定播放
- 播放器回退链：ffplay → mpv → 临时文件+afplay
- 总结标记格式 `【任务完成总结】...[[END_SUMMARY]]` 是 Skill 和 Hook 的契约
- hook 通过 `${CLAUDE_PLUGIN_ROOT}` 定位脚本，确保路径可移植
