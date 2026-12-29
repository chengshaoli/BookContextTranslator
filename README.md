# 语境译读（BookContextTranslator）

专为 macOS **图书（Apple Books）** 打造的原生菜单栏上下文翻译与英语精读助手。

## 核心特点

- **原生毛玻璃悬浮窗**：支持在 Apple Books **全屏阅读**状态下直接贴靠书页弹出，按 `Esc` 或点击外部收起，也支持一键固定窗口。
- **Apple Books 摘录智能清理**：自动去除 Apple Books 复制时附带的「摘录来自……此材料可能受版权保护 / Excerpt From...」尾巴，并自动提取书名作为上下文传给大模型。
- **语境翻译 + 难词/熟词僻义精讲**：划选整句或短段落后，按全局快捷键（默认 `⌥T`，可在设置中切换为 `⌥D` 等）即可流式输出：
  1. 贴合上下文的自然译文；
  2. 句中难词、短语与熟词僻义精讲；
  3. 长难句与逻辑结构点拨（简单句自动省略）。
- **原生英语语音发音**：基于 macOS `AVFoundation`，支持整句/选中文本一键朗读（`⌘L`）、美音/英音快捷切换、语速调节，并在难词列表中自动为每个英文词/短语提供单点发音按钮。
- **无痕剪贴板恢复**：模拟取词后自动恢复你原本的剪贴板内容。
- **通用模型支持**：内置 DeepSeek、OpenAI、Google Gemini、本地免费 Ollama 及任意 OpenAI 兼容接口（API Key 仅保存在本机 macOS 偏好设置中，不写入代码）。

## 快速构建与使用

要求：macOS 13+，已安装 Xcode Command Line Tools。

```bash
chmod +x scripts/build_app.sh
./scripts/build_app.sh
open dist/BookContextTranslator.app
```

首次启动后：
1. 在弹出的设置窗口中选择模型服务商（如 DeepSeek / OpenAI / Gemini / Ollama），填写 API Key 并点击「测试连接」。
2. 点击「前往开启」授权 **系统设置 → 隐私与安全性 → 辅助功能**（授权后即可在 Apple Books 中划词直按快捷键翻译；暂不授权也可先 `⌘C` 再按快捷键）。
3. 在 Apple Books 中划选一句或一段英文，按下快捷键即可弹出毛玻璃语境翻译卡片。
