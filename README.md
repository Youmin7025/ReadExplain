# ReadExplain（朗读和解释）

macOS 菜单栏英文阅读辅助工具：选中英文单词或短语即可朗读，按 `Option + E` 在屏幕右上角弹出结合上下文的解释浮窗。朗读使用 macOS 原生英文语音（AVSpeechSynthesizer），离线可用；解释可选接入 DeepSeek、OpenAI 及其他 OpenAI 兼容服务，用自定义提示词生成学术解释。

[English](README.en.md)

![ReadExplain 解释浮窗](docs/images/screenshot.png)

## 功能

- 选中英文即可朗读，不打开窗口。
- 朗读调用 macOS 原生语音合成（AVSpeechSynthesizer），不依赖网络或第三方 TTS 服务。
- 默认锁定英文发音（en-US / en-GB / en-AU），可在设置中切换朗读语言。
- 按 `Option + E` 在屏幕右上角弹出解释浮窗。
- 浮窗保持置顶，点击外部或按任意键关闭。
- 默认中文菜单与设置，可在设置中切换英文。
- 可调整解释浮窗透明度。
- 按 `Option + R` 重读上一个词。
- 按 `Option + S` 朗读当前选区。
- Option + 单击可在选词时快速朗读。
- Option + 鼠标选区可自动朗读选中的词并打开解释浮窗；可在设置中关闭。
- 可选 DeepSeek、OpenAI 等服务，提示词模板可自行编辑。
- 解释段落的顺序跟随提示词中的编号条目；调整条目顺序后，浮窗顺序同步变化。

## 系统要求

- macOS 14 及以上。
- 构建需要 Swift 6 / Xcode 16 及以上；构建脚本使用 Xcode 自带的 SwiftUI 宏插件。

## 构建与运行

```bash
Scripts/run.sh
```

脚本会构建 release、打包 `.build/ReadExplain.app`，并重启应用。脚本包含两个在开发机验证过的 workaround：

- `--build-system native`：Swift 6.4 的默认构建系统在部分环境下初始化失败。
- `-Xswiftc -load-plugin-library -Xswiftc <libSwiftUIMacros.dylib 路径>`：SwiftUI 宏插件只随 Xcode 提供。

其他环境可能不需要这些参数。`Scripts/build_app_bundle.sh` 是较早的打包脚本，日常以 `Scripts/run.sh` 为准。

快速调试也可以直接运行：

```bash
swift run ReadExplain
```

但 URL scheme 只在 `.app` bundle 中生效。

首次启动需要在系统设置中授予辅助功能权限；这是读取选区和全局快捷键所必需的。如果复制选区失败，还需要授予输入监控权限。

## 选区读取方式

ReadExplain 先尝试用 Accessibility 读取当前选区及其上下文。如果信息不足，则临时用 `Command + C` 复制选区，拒绝过期的剪贴板内容，并恢复原来的剪贴板。复制出的文本必须像合理的英文或学术词条（最多 120 字符、12 个单词，拉丁或希腊字母）。浏览器上下文通过 AppleScript 获取，PDF 上下文用 PDFKit 读取。

## LLM 设置

点击菜单栏的 `朗解` 或 `R&E`，选择 `设置...` 或 `Settings...`。

默认服务商是 DeepSeek。设置中支持 DeepSeek、OpenAI、Qwen、Kimi（Moonshot）、Kimi（中国）、Kimi Code、SiliconFlow、MiniMax、智谱 GLM 和 OpenRouter。API Key 本身不能可靠地判断服务商，请先选择实际的服务商。Kimi Code 适用于在 Kimi Code 控制台创建的 Key，或配置了 `ANTHROPIC_BASE_URL=https://api.kimi.com/coding/` 的 Key；该服务商使用 OpenAI 兼容端点 `https://api.kimi.com/coding/v1` 和固定模型 ID `kimi-for-coding`。

每个服务商最多保存一个 API Key。切换服务商时会重新加载该服务商已保存的 Key；在 `获取模型 / Fetch Models` 成功之前，模型下拉框会保持清空。

API Key 输入框是隐藏的。如果宿主应用拦截了普通键盘粘贴，可以使用 `Paste` 按钮。每个服务商的 API Key 都用 AES-GCM 加密，存放在 `~/Library/Application Support/ReadExplain/api-key-<provider>.enc`；AES 加密密钥作为通用密码项存放在 macOS Keychain，service 为 `local.academicreader.prototype`，account 为 `api-key-encryption-key`。应用在首次成功读取后会在内存中缓存该密钥。错误信息会脱敏处理形似 API Key 的字符串。

提示词模板会作为模型指令发送。ReadExplain 会自动把当前选中的词、来源应用、目标解释语言和上下文作为独立输入附加发送，因此模板里不需要重复这些内容。模板仍可使用以下变量：

- `{{term}}`
- `{{context}}`
- `{{sentence}}`
- `{{source_app}}`
- `{{target_language}}`
- `{{domain_hint}}`

如果没有配置 API Key，应用仍会朗读选中的文本，并显示本地备用解释，不会发起网络请求。

## 隐私

ReadExplain 会把选中的词、一小段上下文、来源应用名称和目标语言发送给你配置的 LLM 服务商。没有配置 API Key 时不会发起任何请求。API Key 只留在本机：Key 材料用 AES-GCM 加密，加密密钥存放在 macOS Keychain。应用没有后台索引、统计分析、数据库或常驻辅助进程。

## 自动化 URL

`.app` bundle 注册了以下 URL，供 BetterTouchTool、Raycast、Keyboard Maestro 等工具调用（scheme 在 `Support/Info.plist` 中声明）：

- `readexplain://speak-selection`
- `readexplain://explain-selection`
- `readexplain://repeat-speech`

## 项目结构

- `Sources/ReadExplain/main.swift`：全部应用逻辑——菜单栏、快捷键、选区读取、TTS、浮窗、设置、LLM 调用、Keychain 与加密存储。
- `Scripts/run.sh`：构建 + 打包 + 重启。
- `Scripts/build_app_bundle.sh`：较早的构建 + 打包脚本。
- `Scripts/generate_app_icon.swift`：图标生成器；`Support/AppIcon.icns` 已入库。
- `Support/Info.plist`：bundle 信息与 URL scheme。
- `AGENTS.md`：项目约定与代码结构。
- `docs/DEVELOPMENT.md`：构建历史与环境笔记。

## 反馈

请开 GitHub Issue：<https://github.com/Youmin7025/ReadExplain/issues>。

## 许可证

MIT。见 [LICENSE](LICENSE)。
