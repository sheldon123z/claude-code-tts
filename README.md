# claude-code-tts

Claude Code 任务完成语音通知插件。当 Claude Code 完成任务时，自动通过局域网 TTS 服务播报语音总结。

## 工作原理

1. **Skill** 定义智能决策树，指导 Claude 在合适时机输出总结标记
2. **Stop Hook** 在 Claude 回复结束时，从 transcript 中提取总结标记
3. **tts-play.sh** 通过 `curl | ffplay` 管道流式调用 TTS API 播放语音，零磁盘占用

## 安装

将插件目录添加到 Claude Code 配置：

```bash
# 方式1: 在项目 .claude/settings.json 中添加
{
  "enabledPlugins": ["/path/to/claude-code-tts"]
}

# 方式2: 符号链接到插件目录
ln -s /path/to/claude-code-tts ~/.claude/plugins/claude-code-tts
```

## 配置

在 `~/.zshrc` 或 `~/.bashrc` 中设置环境变量：

```bash
export TTS_SERVER_URL="http://192.168.x.x:58201"  # 局域网 TTS 服务器地址（必需）
export TTS_MODEL="edge-tts"                        # TTS 模型（可选，默认 edge-tts）
export TTS_VOICE="Serena"                          # 语音名称（可选，默认 Serena）
```

## 依赖

- **TTS 服务器**: [openclaw-voice-assist](https://github.com/sheldon123z/openclaw-voice-assist) 的 tts-server 组件
- **音频播放器** (任一): ffplay (推荐) / mpv / afplay (macOS 内置)
- **jq**: JSON 解析工具
- **curl**: HTTP 客户端

## 测试

```bash
# 测试 TTS 播放
TTS_SERVER_URL=http://192.168.110.219:58201 ./scripts/tts-play.sh "测试语音播放"

# 健康检查
TTS_SERVER_URL=http://192.168.110.219:58201 bash scripts/check-tts.sh
```

## 项目结构

```
claude-code-tts/
├── .claude-plugin/
│   └── plugin.json          # 插件清单
├── skills/
│   └── tts-task-notify/
│       └── SKILL.md         # Skill 定义（决策树 + 总结格式）
├── hooks/
│   ├── hooks.json           # Hook 配置
│   └── stop-tts.sh          # Stop hook：检测标记 → 后台播放
├── scripts/
│   ├── tts-play.sh          # 核心播放：curl TTS API | ffplay
│   └── check-tts.sh         # 健康检查 & 测试工具
├── CLAUDE.md                # 项目开发指南
└── README.md
```
