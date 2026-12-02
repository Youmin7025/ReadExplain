# 开发笔记

记录构建环境、踩坑与版本变化，按日期追加。面向贡献者，不是用户文档。

## 2026-08-18 受限环境构建

- 在某些受限沙箱内直接执行 `Scripts/build_app_bundle.sh` 会失败：clang ModuleCache 写入 `/var/folders` 被拒、SwiftPM 嵌套 `sandbox-exec` 被拒。
- 可行构建方式：

  ```bash
  export TMPDIR="$PWD/.build/tmp" CLANG_MODULE_CACHE_PATH="$PWD/.build/module-cache"
  swift build -c release --disable-sandbox --cache-path "$PWD/.build/swiftpm-cache"
  # 打包步骤同 Scripts/build_app_bundle.sh 第 14-17 行
  ```

- `swift --disable-sandbox Scripts/generate_app_icon.swift` 不支持该参数；`Support/AppIcon.icns` 已存在，可直接复用。

## 2026-09-18 Swift 6.4 构建

- `xcode-select -p` 指向 `/Library/Developer/CommandLineTools` 时，Swift 6.4 默认构建系统（swiftbuild）初始化报 `Unknown error parsing property list`；加 `--build-system native` 后可正常构建。
- SwiftUI 宏插件不在 CLT 中，只在 Xcode 内：`/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/usr/lib/swift/host/plugins/libSwiftUIMacros.dylib`。需要 `-Xswiftc -load-plugin-library -Xswiftc <该路径>` 加载，否则报 `SwiftUIMacros.StateMacro ... not found` 并连带大量 `self is immutable` 错误。
- 新增 `Scripts/run.sh`：一键构建 + 打包 `.app` + 重启应用，已把上述两个 workaround 固化。
- 未采用的其他路径：`DEVELOPER_DIR` 指向 Xcode 会要求同意 Xcode 许可（`sudo xcodebuild -license`）；`swiftc` 直编单文件因宏插件同样不可行。

## 2026-10-30 构建复核

- 复核 9/18 的构建路径仍然有效：`Scripts/run.sh` 直接成功，产出 `.build/ReadExplain.app` 并自动重启。
- 修正 README 的 URL scheme 文档：`Info.plist` 实际注册的是 `readexplain://`，原文档写的 `academicreader://` 是历史遗留，已改正。
- 已确认的运行态检查项：`pgrep -x ReadExplain`、`open readexplain://repeat-speech` 不崩溃。辅助功能授权状态无法从命令行读取（TCC.db 受保护），只能由用户目视确认菜单栏 `R&E` 与浮窗。

## 2026-12-01 首次维护扫描

- 通读 `main.swift`，梳理模块边界与数据流，写入 `AGENTS.md` 的「代码结构」。
- 基线构建验证：`swift build -c release --disable-sandbox --build-system native` + Xcode SwiftUI 宏插件，约 59s 成功（编译 43.84s）。
- 运行环境：macOS 27.2.1、Swift 6.4.2、`xcode-select -p` 指向 CommandLineTools，Xcode 宏插件路径存在。
- 验证构建时如果应用已在运行，不要直接跑 `Scripts/run.sh`（会杀掉运行实例）；只跑 `swift build`。

## 2026-12-01 修复：自定义提示词词根拆解不显示

- 现象：用户在设置中使用三段式自定义提示词（翻译／上下文解释／词根拆解），浮窗只显示前两段。
- 根因：输出 schema 只有 7 个固定字段，词根拆解无落点；且 `shouldAllowAcademicSection` 对「偏学术风格」返回 false，模型若塞入 `academicExplanation` 会被强制清空；浮窗只渲染三节。
- 修复：`AcademicExplanation` 新增 `wordFormation: String?`（旧响应缺失兼容）；OpenAI `json_schema` 的 properties/required 与 chat 端系统指令同步新增字段及映射；浮窗在上下文解释后新增「词根拆解」节。
- 验证：`swift build -c release` 通过（6.44s 增量编译）。

## 2026-12-01 修复：浮窗段落顺序不跟随提示词

- 现象：把提示词第 2/3 条对调并保存后，浮窗仍按旧顺序显示。
- 根因：提示词顺序只影响模型生成内容的组织，浮窗按固定字段顺序渲染。
- 修复：新增 `ExplanationSection` 与 `PromptTemplateLibrary.sectionOrder(for:)`，按提示词中的编号条目识别翻译／词根／上下文解释／学术段并按条目顺序渲染；无编号或识别不足两段时回退默认顺序。
- 验证：`swift build` 通过（6.77s）；解析器对三段式模板输出 translation → wordFormation → context → academic，对默认模板保持默认顺序。

## 2026-12-02 提速与输出约束

- 增加 AX 快速路径：选区能从 Accessibility 直接读到且上下文足够时，跳过 `Cmd+C` 注入和第二次全树遍历。
- AX 搜索范围从所有窗口收窄为焦点元素／焦点窗口，节点上限 `1800 → 800`、深度 `14 → 12`。
- 剪贴板探测上限 `0.9s → 0.6s`，轮询 `30ms → 15ms`。
- LLM 请求加输出上限：chat 端 `max_tokens: 2000`，OpenAI Responses 端 `max_output_tokens: 2000`；系统指令要求总输出尽量 1000 token 以内，避免 JSON 被截断。
- 注意：`max_tokens` 过小会导致 JSON 截断并报 “The data couldn't be read because it isn't in the correct format.”；调整时需同时检查 `finish_reason`。
