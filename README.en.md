# ReadExplain

[中文](README.md) | English

A small macOS menu bar app for reading academic English: select a word or phrase, hear it spoken, and get a contextual explanation in the top-right corner. Speech uses macOS native English voices (AVSpeechSynthesizer) and works offline; explanations optionally use DeepSeek, OpenAI, or other OpenAI-compatible providers with a user-editable prompt.

选中英文即可朗读，`Option + E` 在屏幕右上角弹出解释浮窗；可选接入 DeepSeek／OpenAI 等 LLM 生成学术解释。

![ReadExplain explanation panel](docs/images/screenshot.png)

## Features

- Speak selected English text without opening a window.
- Uses macOS native speech synthesis (AVSpeechSynthesizer) — no network or third-party TTS service.
- Defaults to an English voice (en-US / en-GB / en-AU); the reading language can be changed in Settings.
- Show an explanation panel in the top-right corner with `Option + E`.
- Keep the explanation panel on top until you click outside it or type any key.
- Use Chinese as the default menu/settings language, with an English switch in Settings.
- Adjust explanation panel opacity in Settings.
- Repeat the last spoken term with `Option + R`.
- Speak the current selection with `Option + S`.
- Option-click can trigger quick speech while selecting a word.
- Option + mouse selection can automatically speak the selected word and open the explanation panel; this can be disabled in Settings.
- Optional DeepSeek or OpenAI integration with a user-editable prompt template.
- Explanation sections follow the order of the numbered items in your prompt.

## Requirements

- macOS 14 or later.
- Swift 6 / Xcode 16 or later for building. The build script uses the SwiftUI macro plugin that ships with Xcode.

## Build and run

```bash
Scripts/run.sh
```

The script builds a release binary, assembles `.build/ReadExplain.app`, and restarts the app. It includes two workarounds validated on the development machine:

- `--build-system native`, because Swift 6.4's default build system can fail to initialize in some environments.
- `-Xswiftc -load-plugin-library -Xswiftc <path to libSwiftUIMacros.dylib>`, because the SwiftUI macro plugin is only available inside Xcode.

Your environment may not need these flags. `Scripts/build_app_bundle.sh` is an older packaging script; `Scripts/run.sh` is the supported entry point.

For a quick debug run you can also use `swift run ReadExplain`, but the URL scheme only works from the `.app` bundle.

On first launch, grant Accessibility permission in System Settings. This is required for reading selected text and global shortcuts. If copying the selected text does not work, also grant Input Monitoring permission.

## How selection is read

ReadExplain first tries Accessibility to read the current selection and its context. If that is insufficient, it temporarily copies the selection with `Command + C`, rejects stale clipboard values, and restores the previous pasteboard items. Copied text must look like a reasonable English or academic term (at most 120 characters, 12 words, Latin or Greek letters). Browser context is obtained through AppleScript when available; PDF context is read with PDFKit.

## LLM settings

Open the menu bar item named `朗解` or `R&E`, then choose `设置...` or `Settings...`.

The default provider is DeepSeek. Settings include DeepSeek, OpenAI, Qwen, Kimi (Moonshot), Kimi (China), Kimi Code, SiliconFlow, MiniMax, Zhipu GLM, and OpenRouter. API keys do not reliably identify the provider, so choose the actual API provider first. Use `Kimi Code` for keys created in the Kimi Code console or configured with `ANTHROPIC_BASE_URL=https://api.kimi.com/coding/`; this provider uses the OpenAI-compatible endpoint `https://api.kimi.com/coding/v1` and the fixed model ID `kimi-for-coding`.

ReadExplain stores at most one API key per provider. Switching providers reloads that provider's saved key, if any, and clears the model dropdown until `获取模型 / Fetch Models` succeeds for the current provider and key.

The API key field is hidden. Use the `Paste` button if normal keyboard paste is intercepted by the host app. Each provider's API key is encrypted with AES-GCM and stored under `~/Library/Application Support/ReadExplain/api-key-<provider>.enc`; the AES encryption key is stored as a generic password item in macOS Keychain under service `local.academicreader.prototype` and account `api-key-encryption-key`. The app caches that key in memory after the first successful Keychain read. Error messages redact API-key shaped strings.

The prompt template is sent as the model instruction. ReadExplain automatically sends the current selected term, source app, target explanation language, and context as a separate input payload, so the template does not need to repeat those lines. The template can still use these optional variables:

- `{{term}}`
- `{{context}}`
- `{{sentence}}`
- `{{source_app}}`
- `{{target_language}}`
- `{{domain_hint}}`

If no API key is configured, the app still speaks selected text and shows a local fallback explanation, without any network request.

## Privacy

ReadExplain sends the selected term, a short context window, the source app name, and the target language to the LLM provider you configure. No request is made when no API key is set. API keys stay on your Mac: the key material is encrypted with AES-GCM and the encryption key lives in macOS Keychain. There is no background indexing, analytics, database, or persistent helper process.

## Automation URLs

The `.app` bundle registers these URLs for tools like BetterTouchTool, Raycast, or Keyboard Maestro (scheme declared in `Support/Info.plist`):

- `readexplain://speak-selection`
- `readexplain://explain-selection`
- `readexplain://repeat-speech`

## Project layout

- `Sources/ReadExplain/main.swift` — all app logic: menu bar, hot keys, selection reading, TTS, overlay, settings, LLM calls, Keychain and encrypted storage.
- `Scripts/run.sh` — build + bundle + restart.
- `Scripts/build_app_bundle.sh` — older build + bundle script.
- `Scripts/generate_app_icon.swift` — icon generator; `Support/AppIcon.icns` is already checked in.
- `Support/Info.plist` — bundle metadata and URL scheme.
- `AGENTS.md` — project conventions and code map.
- `docs/DEVELOPMENT.md` — build history and environment notes.

## Feedback

Please open a GitHub Issue: <https://github.com/Youmin7025/ReadExplain/issues>.

## License

MIT. See [LICENSE](LICENSE).
