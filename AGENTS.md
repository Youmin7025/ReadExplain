# ReadExplain — 项目说明

本文件是 ReadExplain 的长期维护上下文，供 AI 编程助手和贡献者参考。环境与构建历史见 `docs/DEVELOPMENT.md`。

## 定位

macOS 菜单栏英文阅读辅助工具：选中英文即可朗读，`Option + E` 在屏幕右上角弹出解释浮窗，可选接入 DeepSeek／OpenAI 等 LLM 生成学术解释。当前为 v0.1.0 原型，单进程、无后台索引、无数据库。

## 技术栈

- Swift 6 + SwiftUI，macOS 14+
- 单文件实现：`Sources/ReadExplain/main.swift`（约 3700 行）
- 应用标识：`local.readexplain.prototype`，菜单栏常驻（`LSUIElement`）
- URL scheme：`readexplain://speak-selection`、`readexplain://explain-selection`、`readexplain://repeat-speech`

## 构建与运行

```bash
Scripts/run.sh
```

该脚本会构建 release、打包 `.build/ReadExplain.app`、重启应用。脚本固化了本机验证过的两个 workaround：

- `--build-system native`：Swift 6.4 默认的 swiftbuild 在部分环境下初始化失败。
- `-Xswiftc -load-plugin-library -Xswiftc <Xcode 的 libSwiftUIMacros.dylib>`：SwiftUI 宏插件只随 Xcode 提供。

其他环境可能不需要这些参数；`Scripts/build_app_bundle.sh` 是更早的打包脚本，日常以 `Scripts/run.sh` 为准。详细踩坑记录见 `docs/DEVELOPMENT.md`。

## 代码结构

`Sources/ReadExplain/main.swift` 按顺序分为：

- **基础模型与文案**：`SelectionSnapshot`、`AcademicExplanation`、`LLMProvider`（10 家服务商的 base URL／模型／推荐列表）、`InterfaceLanguage`、`SystemVoiceLanguageCatalog`、`L10n`（中英双语文案）、`ExplanationSection` 与 `PromptTemplateLibrary`（内置提示词模板、按提示词条目解析段落顺序）。
- **API Key 存储**：`EncryptedAPIKeyStore`。AES-GCM 密文写入 `~/Library/Application Support/ReadExplain/api-key-<provider>.enc`，32 字节密钥存 Keychain（service `local.academicreader.prototype`，account `api-key-encryption-key`）；兼容旧明文 Keychain 与早期 `api-key.key` 明文密钥迁移。
- **设置模型与编辑器**：`AppSettings`（UserDefaults 持久化，`@Published` 驱动 UI）、`SettingsDraft`（编辑缓冲，保存才生效）、`PromptTextEditor`（NSTextView 包装，修复 Cmd+A/C/V/X/Z）。
- **选区读取**：`SelectionReader`。核心顺序是「等待鼠标／Option 释放 → AX 读取（FocusedElement、FocusedWindow、Windows 三入口，BFS）→ 剪贴板探测（写入 marker → 注入 Cmd+C → 轮询 changeCount → 恢复剪贴板）→ 浏览器 AppleScript 取上下文 → PDFKit 按文档 URL 取上下文」。含选区合法性校验（≤120 字符、≤12 词、必须是英文字母／希腊字母、标点与连字归一化）。
- **朗读**：`SpeechService`，`AVSpeechSynthesizer`，支持重复上一次朗读。
- **LLM 解释**：`ExplanationService`。OpenAI 走 Responses API + `json_schema` 严格输出；其余 9 家走 `chat/completions` + `json_object`。输出字段含 `wordFormation`（词根／词源／构词拆解，旧响应缺失时按 nil 兼容）。提示词模板变量替换（`{{term}}`／`{{context}}`／`{{sentence}}`／`{{source_app}}`／`{{target_language}}`／`{{domain_hint}}`），响应容错（去 Markdown 代码围栏）、错误信息脱敏。
- **浮窗**：`OverlayController` + `ExplanationView`。`NSPanel`（`.nonactivatingPanel`、`.statusBar` level、全空间可见），固定 380×280 右上角，点击外部或任意按键关闭（0.35s 防误触）；渲染顺序按提示词中的编号条目动态排列（翻译／词根拆解／结合上下文解释／学术解释），无编号或识别不足两段时回退默认顺序。
- **设置窗口**：`SettingsWindowController` + `SettingsView`，720×640，分语言／模型／界面三段；切换服务商会加载该服务商已存 Key 与模型。
- **应用入口**：`AppDelegate`。菜单栏 `R&E`、Carbon 全局热键 `Option-S/E/R`、全局＋本地鼠标／键盘事件监视（Option-click 与 Option+选区触发）、URL scheme 处理、启动时辅助功能授权检查。

## 维护约定

- 改之前先读 `main.swift` 现有实现，按项目现有写法改；只改本次要改的地方，不顺手重构。
- 改完必须真实构建，用真实输出说明结果；跑不通就说清卡在哪。
- 如果应用正在运行，不要直接跑 `Scripts/run.sh`（开头会 `pkill -x ReadExplain`）；只跑 `swift build` 验证，需要重启应用时先确认。
- 不提交密钥、Keychain 内容或用户选区数据；错误信息与日志中不要出现 API Key。
- 构建产物 `.build/` 不入库；`Support/AppIcon.icns` 等资源入库。
- 历史环境与构建问题按日期追加到 `docs/DEVELOPMENT.md`。

## 版本控制

- 主分支 `main`；远端 `origin` 指向 `git@github.com:Youmin7025/ReadExplain.git`。
- 公开仓库：<https://github.com/Youmin7025/ReadExplain>
- `.gitignore` 排除 `.build/`、`DerivedData/`、`.swiftpm/`、`.DS_Store`、Xcode 用户状态与本地密钥／日志。
- 提交信息用中文或英文均可，说明改动与验证方式。

## 已知状态

- 辅助功能授权状态无法从命令行读取（TCC 受保护），需用户目视确认菜单栏 `R&E` 与浮窗。
- 运行态检查：`pgrep -x ReadExplain`、`open readexplain://repeat-speech`。
- API Key 以 AES-GCM 加密存放在 `~/Library/Application Support/ReadExplain/`，加密密钥在 Keychain（service `local.academicreader.prototype`）。
- 权限面：辅助功能（读选区／全局事件）、自动化（AppleScript 控制 Safari／Chrome／Edge／Brave／Arc 与 Preview）、语音。浏览器上下文依赖 Safari 的「允许 Apple 事件中的 JavaScript」。
- 无单元测试、无 CI、无 lint 配置；验证以构建 + 手动运行为主。
- 待评估点：`legacyAppSupportDirectory` 与 `appSupportDirectory` 相同（迁移逻辑冗余）；`deleteKeychainEncryptionKey` 未被调用；`response_format: json_object` 对所有非 OpenAI 服务商统一发送，部分兼容端点可能拒绝；学术段落显隐依赖提示词关键词硬编码判断。
