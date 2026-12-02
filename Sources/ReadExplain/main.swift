import AppKit
import ApplicationServices
import AVFoundation
import Carbon
import Combine
import CryptoKit
import PDFKit
import Security
import SwiftUI

struct SelectionSnapshot {
    let term: String
    let context: String
    let sourceApp: String
}

struct AcademicExplanation: Codable, Equatable {
    var term: String
    var pronunciationHint: String
    var meaningInContext: String
    var academicExplanation: String
    var wordFormation: String? = nil
    var sentenceTranslation: String
    var domain: String
    var confidence: Double

    static func localFallback(for selection: SelectionSnapshot) -> AcademicExplanation {
        AcademicExplanation(
            term: selection.term,
            pronunciationHint: "使用系统英文语音朗读",
            meaningInContext: "尚未配置 LLM API Key。当前只完成了选词、朗读和浮窗流程。",
            academicExplanation: selection.context.isEmpty
                ? "读取到了选中文本，但没有从当前应用获得足够上下文。"
                : "上下文已读取，可在设置中配置 API Key 与提示词后生成学术解释。",
            sentenceTranslation: "",
            domain: selection.sourceApp,
            confidence: 0
        )
    }
}

enum LLMProvider: String, CaseIterable, Identifiable {
    case deepSeek = "DeepSeek"
    case openAI = "OpenAI"
    case qwen = "Qwen"
    case moonshot = "Moonshot"
    case moonshotCN = "Moonshot CN"
    case kimiCode = "Kimi Code"
    case siliconFlow = "SiliconFlow"
    case minimax = "MiniMax"
    case zhipu = "Zhipu GLM"
    case openRouter = "OpenRouter"

    var id: String { rawValue }

    var storageKey: String {
        rawValue
            .lowercased()
            .replacingOccurrences(of: #"[^a-z0-9]+"#, with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }

    var defaultModel: String {
        switch self {
        case .deepSeek:
            return "deepseek-chat"
        case .openAI:
            return "gpt-5.2"
        case .qwen:
            return "qwen-plus"
        case .moonshot, .moonshotCN:
            return "kimi-k2.6"
        case .kimiCode:
            return "kimi-for-coding"
        case .siliconFlow:
            return "deepseek-ai/DeepSeek-V3"
        case .minimax:
            return "MiniMax-M2.7"
        case .zhipu:
            return "glm-5.1"
        case .openRouter:
            return "openrouter/auto"
        }
    }

    var displayName: String {
        switch self {
        case .moonshot:
            return "Kimi Platform (Global)"
        case .moonshotCN:
            return "Kimi Platform (China)"
        case .kimiCode:
            return "Kimi Code"
        case .zhipu:
            return "Zhipu GLM"
        default:
            return rawValue
        }
    }

    var baseURL: URL {
        switch self {
        case .deepSeek:
            return URL(string: "https://api.deepseek.com")!
        case .openAI:
            return URL(string: "https://api.openai.com/v1")!
        case .qwen:
            return URL(string: "https://dashscope.aliyuncs.com/compatible-mode/v1")!
        case .moonshot:
            return URL(string: "https://api.moonshot.ai/v1")!
        case .moonshotCN:
            return URL(string: "https://api.moonshot.cn/v1")!
        case .kimiCode:
            return URL(string: "https://api.kimi.com/coding/v1")!
        case .siliconFlow:
            return URL(string: "https://api.siliconflow.cn/v1")!
        case .minimax:
            return URL(string: "https://api.minimax.io/v1")!
        case .zhipu:
            return URL(string: "https://open.bigmodel.cn/api/paas/v4")!
        case .openRouter:
            return URL(string: "https://openrouter.ai/api/v1")!
        }
    }

    var chatCompletionsURL: URL {
        baseURL.appendingPathComponent("chat/completions")
    }

    var modelsURL: URL {
        baseURL.appendingPathComponent("models")
    }

    var responsesURL: URL {
        baseURL.appendingPathComponent("responses")
    }

    var recommendedModels: [String] {
        switch self {
        case .deepSeek:
            return ["deepseek-chat", "deepseek-reasoner"]
        case .openAI:
            return ["gpt-5.2", "gpt-4o", "gpt-4o-mini"]
        case .qwen:
            return ["qwen-plus", "qwen-max", "qwen-turbo"]
        case .moonshot, .moonshotCN:
            return ["kimi-k2.6", "kimi-latest", "moonshot-v1-8k", "moonshot-v1-32k"]
        case .kimiCode:
            return ["kimi-for-coding"]
        case .siliconFlow:
            return ["deepseek-ai/DeepSeek-V3", "deepseek-ai/DeepSeek-R1", "Qwen/Qwen2.5-72B-Instruct"]
        case .minimax:
            return ["MiniMax-M2.7", "MiniMax-M2.5"]
        case .zhipu:
            return ["glm-5.1", "glm-4.7", "glm-4.5-air", "glm-4"]
        case .openRouter:
            return ["openrouter/auto", "moonshotai/kimi-k2.6", "deepseek/deepseek-chat", "openai/gpt-5.2"]
        }
    }
}

enum InterfaceLanguage: String, CaseIterable, Identifiable {
    case chinese = "zh-Hans"
    case english = "en"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .chinese:
            return "中文"
        case .english:
            return "English"
        }
    }
}

struct VoiceLanguageOption: Identifiable, Hashable {
    let code: String
    let displayName: String

    var id: String { code }
}

enum SystemVoiceLanguageCatalog {
    static func options(interfaceLanguage: InterfaceLanguage, including additionalCodes: [String] = []) -> [VoiceLanguageOption] {
        var codes = Set(AVSpeechSynthesisVoice.speechVoices().map(\.language))
        for code in additionalCodes where !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            codes.insert(normalizeLegacyLanguageCode(code))
        }

        if codes.isEmpty {
            codes = ["en-US", "zh-CN"]
        }

        return codes
            .map { code in
                VoiceLanguageOption(code: code, displayName: displayName(for: code, interfaceLanguage: interfaceLanguage))
            }
            .sorted { lhs, rhs in
                lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
            }
    }

    static func defaultReadingLanguage() -> String {
        preferredCode(candidates: ["en-US", "en-GB", "en-AU"], fallback: "en-US")
    }

    static func defaultExplanationLanguage() -> String {
        preferredCode(candidates: ["zh-CN", "zh-Hans", "zh-TW", "zh-HK"], fallback: "zh-CN")
    }

    static func promptLanguageName(for code: String, interfaceLanguage: InterfaceLanguage) -> String {
        let normalized = normalizeLegacyLanguageCode(code)
        return displayName(for: normalized, interfaceLanguage: interfaceLanguage)
    }

    static func normalizeLegacyLanguageCode(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        switch trimmed.lowercased() {
        case "中文", "chinese", "mandarin":
            return defaultExplanationLanguage()
        case "英文", "english":
            return defaultReadingLanguage()
        default:
            return trimmed
        }
    }

    private static func preferredCode(candidates: [String], fallback: String) -> String {
        let available = Set(AVSpeechSynthesisVoice.speechVoices().map(\.language))
        for candidate in candidates where available.contains(candidate) {
            return candidate
        }
        return available.sorted().first ?? fallback
    }

    private static func displayName(for code: String, interfaceLanguage: InterfaceLanguage) -> String {
        let locale = Locale(identifier: interfaceLanguage.rawValue)
        let languageName = locale.localizedString(forIdentifier: code) ?? code
        return "\(languageName) (\(code))"
    }
}

enum L10n {
    static func text(_ key: String, language: InterfaceLanguage) -> String {
        switch language {
        case .chinese:
            return chinese[key] ?? english[key] ?? key
        case .english:
            return english[key] ?? chinese[key] ?? key
        }
    }

    private static let chinese: [String: String] = [
        "appTitle": "朗读和解释",
        "statusTitle": "R&E",
        "speakSelection": "朗读选中内容",
        "explainSelection": "解释选中内容",
        "repeatSpeech": "重复朗读",
        "settings": "设置...",
        "requestPermission": "请求辅助功能权限",
        "quit": "退出",
        "accessibilityTitle": "需要辅助功能权限",
        "accessibilityBody": "请在系统设置中允许此程序控制电脑，用于读取选中文本和监听快捷键。",
        "missingPermissionTitle": "缺少权限",
        "missingPermissionBody": "需要辅助功能权限才能读取选中文本。",
        "missingSelectionTitle": "未读取到选中词",
        "missingSelectionBody": "请先在浏览器、Preview 或 PDF 阅读器里选中英文单词或短语。",
        "generating": "正在生成解释...",
        "unknownAction": "未知动作",
        "hotKeyFailure": "快捷键注册失败",
        "hotKeyHandlerFailure": "无法安装系统快捷键处理器，仍可使用菜单和 Option-click。",
        "hotKeyRegisterFailure": "%@ 无法注册，错误码：%@",
        "languageSettings": "语言设置",
        "modelSettings": "解释模型设置",
        "interfaceSettings": "界面设置",
        "llmSection": "LLM",
        "provider": "服务商",
        "apiKey": "API Key",
        "paste": "粘贴",
        "clear": "清除",
        "saveSettings": "保存设置",
        "settingsSavedTitle": "设置已保存",
        "settingsSavedBody": "新的设置已生效，并会在下次启动时自动加载。",
        "model": "模型",
        "providerHelp": "API Key 不能可靠判断服务商；请选择实际接口服务商。",
        "loadModels": "获取模型",
        "loadingModels": "正在获取...",
        "modelLoadMissingKey": "请先输入 API Key。",
        "modelLoadSuccess": "已获取 %@ 个模型。",
        "modelLoadFailure": "获取模型失败：%@",
        "kimiCodeModelLoadSuccess": "Kimi Code 使用固定模型 ID kimi-for-coding；底层模型由服务端自动升级。",
        "kimiCodeModelNote": "Kimi Code API 不提供可切换的 Kimi 模型列表。调用时应使用固定模型 ID kimi-for-coding；要选择 kimi-k2.6 等模型，请改用 Kimi Platform 供应商及对应 API Key。",
        "targetLanguage": "解释语言",
        "deepSeekNote": "API Key 不会明文保存；密文保存在应用数据目录，加密密钥保存在 macOS Keychain。",
        "promptSection": "提示词模板",
        "promptPreset": "模板",
        "usePreset": "套用模板",
        "resetPrompt": "恢复默认",
        "insertVariable": "插入变量",
        "promptHelp": "这里写给大模型的任务要求会完整发送。{{term}}、{{context}} 等变量会在发送前替换；程序也会附带当前输入数据。",
        "promptVariables": "可选变量：{{term}}, {{context}}, {{sentence}}, {{source_app}}, {{target_language}}, {{domain_hint}}",
        "speechSection": "朗读",
        "voiceLanguage": "朗读语言",
        "speechRate": "语速",
        "optionClickSpeak": "启用 Option-click 快速朗读",
        "optionSelectionExplain": "启用 Option + 鼠标选词后自动朗读并解释",
        "readingSection": "阅读",
        "interfaceLanguage": "界面语言",
        "contextRadius": "上下文范围：%@ 字符",
        "panelOpacity": "解释窗口透明度：%@%%",
        "panelBehavior": "解释窗口会置顶显示，直到点击窗口外或输入任意按键。",
        "discardChanges": "放弃修改"
    ]

    private static let english: [String: String] = [
        "appTitle": "ReadExplain",
        "statusTitle": "R&E",
        "speakSelection": "Speak Selection",
        "explainSelection": "Explain Selection",
        "repeatSpeech": "Repeat Speech",
        "settings": "Settings...",
        "requestPermission": "Request Accessibility Permission",
        "quit": "Quit",
        "accessibilityTitle": "Accessibility Permission Required",
        "accessibilityBody": "Allow this app to control your computer in System Settings so it can read selected text and listen for shortcuts.",
        "missingPermissionTitle": "Missing Permission",
        "missingPermissionBody": "Accessibility permission is required to read selected text.",
        "missingSelectionTitle": "No Selection Found",
        "missingSelectionBody": "Select an English word or phrase in your browser, Preview, or PDF reader first.",
        "generating": "Generating explanation...",
        "unknownAction": "Unknown Action",
        "hotKeyFailure": "Shortcut Registration Failed",
        "hotKeyHandlerFailure": "Could not install the system shortcut handler. Menu actions and Option-click are still available.",
        "hotKeyRegisterFailure": "%@ could not be registered. Error code: %@",
        "languageSettings": "Language Settings",
        "modelSettings": "Explanation Model Settings",
        "interfaceSettings": "Interface Settings",
        "llmSection": "LLM",
        "provider": "Provider",
        "apiKey": "API Key",
        "paste": "Paste",
        "clear": "Clear",
        "saveSettings": "Save Settings",
        "settingsSavedTitle": "Settings Saved",
        "settingsSavedBody": "The new settings are active and will be loaded automatically next time.",
        "model": "Model",
        "providerHelp": "API keys do not reliably identify the provider; choose the actual API provider.",
        "loadModels": "Fetch Models",
        "loadingModels": "Fetching...",
        "modelLoadMissingKey": "Enter an API key first.",
        "modelLoadSuccess": "Fetched %@ models.",
        "modelLoadFailure": "Failed to fetch models: %@",
        "kimiCodeModelLoadSuccess": "Kimi Code uses the fixed model ID kimi-for-coding; the backend upgrades the underlying model automatically.",
        "kimiCodeModelNote": "The Kimi Code API does not expose switchable Kimi model IDs. Use the fixed model ID kimi-for-coding; select a Kimi Platform provider and matching API key to choose models such as kimi-k2.6.",
        "targetLanguage": "Explanation language",
        "deepSeekNote": "The API key is never stored in plaintext; ciphertext stays in app data and its encryption key stays in macOS Keychain.",
        "promptSection": "Prompt Template",
        "promptPreset": "Template",
        "usePreset": "Use Template",
        "resetPrompt": "Reset Default",
        "insertVariable": "Insert variable",
        "promptHelp": "The task instruction here is sent in full. Variables such as {{term}} and {{context}} are replaced before sending, and the app also attaches the current input data.",
        "promptVariables": "Optional variables: {{term}}, {{context}}, {{sentence}}, {{source_app}}, {{target_language}}, {{domain_hint}}",
        "speechSection": "Speech",
        "voiceLanguage": "Reading language",
        "speechRate": "Speech rate",
        "optionClickSpeak": "Enable Option-click quick speak",
        "optionSelectionExplain": "Enable Option + mouse selection auto speak and explain",
        "readingSection": "Reading",
        "interfaceLanguage": "Interface language",
        "contextRadius": "Context radius: %@ characters",
        "panelOpacity": "Explanation panel opacity: %@%%",
        "panelBehavior": "The explanation panel stays on top until you click outside it or type any key.",
        "discardChanges": "Discard Changes"
    ]
}

enum ExplanationSection: String, CaseIterable, Hashable {
    case translation
    case context
    case wordFormation
    case academic

    static let defaultOrder: [ExplanationSection] = [.translation, .context, .wordFormation, .academic]
}

enum PromptTemplateLibrary {
    struct Preset: Identifiable, Hashable {
        let id: String
        let title: String
        let template: String
    }

    static let academicID = "academic"
    static let translationID = "translation"
    static let beginnerID = "beginner"

    static func defaultTemplate(language: InterfaceLanguage) -> String {
        presets(language: language).first?.template ?? presets(language: .chinese)[0].template
    }

    static func presets(language: InterfaceLanguage) -> [Preset] {
        switch language {
        case .chinese:
            return [
                Preset(
                    id: academicID,
                    title: "学术解释",
                    template: """
                    请结合上下文解释 {{term}} 在这句话中的学术含义。
                    请使用 {{target_language}}，优先给出上下文含义、学术领域解释、整句翻译和常见用法。
                    """
                ),
                Preset(
                    id: translationID,
                    title: "上下文翻译",
                    template: """
                    请使用 {{target_language}} 翻译并解释下面的学术文本。
                    重点说明 {{term}} 在上下文中的准确含义，不要只给字典释义。
                    """
                ),
                Preset(
                    id: beginnerID,
                    title: "简明解释",
                    template: """
                    请用适合初学者理解的 {{target_language}} 解释 {{term}}。
                    先给一句话解释，再说明它在上下文中的意思，最后给一个常见用法。

                    上下文：{{context}}
                    """
                )
            ]
        case .english:
            return [
                Preset(
                    id: academicID,
                    title: "Academic explanation",
                    template: """
                    Explain the academic meaning of {{term}} in this context.
                    Use {{target_language}}. Prioritize meaning in context, domain-specific explanation, full sentence translation, and common usage.
                    """
                ),
                Preset(
                    id: translationID,
                    title: "Context translation",
                    template: """
                    Translate and explain the academic text below in {{target_language}}.
                    Focus on the precise contextual meaning of {{term}}, not only a dictionary definition.
                    """
                ),
                Preset(
                    id: beginnerID,
                    title: "Plain explanation",
                    template: """
                    Explain {{term}} in {{target_language}} for a beginner.
                    Start with a one-sentence meaning, then explain its contextual meaning, then give one common usage.

                    Context: {{context}}
                    """
                )
            ]
        }
    }

    static func sectionOrder(for template: String) -> [ExplanationSection] {
        var ordered: [ExplanationSection] = []
        var hasListItem = false

        for line in template.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard isListItem(trimmed) else {
                continue
            }
            hasListItem = true
            guard let section = sectionKind(for: trimmed),
                  !ordered.contains(section) else {
                continue
            }
            ordered.append(section)
        }

        guard hasListItem, ordered.count >= 2 else {
            return ExplanationSection.defaultOrder
        }

        for section in ExplanationSection.defaultOrder where !ordered.contains(section) {
            ordered.append(section)
        }
        return ordered
    }

    private static func isListItem(_ line: String) -> Bool {
        line.range(
            of: #"^\s*(?:\d+[.)、]|[一二三四五六七八九十]+[.)、]|[-*•])\s*"#,
            options: .regularExpression
        ) != nil
    }

    private static func sectionKind(for line: String) -> ExplanationSection? {
        let lowercased = line.lowercased()
        if ["词根", "词源", "构词", "root", "etymolog", "morpholog"].contains(where: { lowercased.contains($0) }) {
            return .wordFormation
        }
        if ["翻译", "translate", "translation"].contains(where: { lowercased.contains($0) }) {
            return .translation
        }
        if ["学术解释", "学术含义", "专业解释", "academic explanation", "academic meaning", "scholarly"].contains(where: { lowercased.contains($0) }) {
            return .academic
        }
        if ["上下文", "解释", "含义", "meaning", "explain", "context"].contains(where: { lowercased.contains($0) }) {
            return .context
        }
        return nil
    }
}

@MainActor
enum EncryptedAPIKeyStore {
    private static let service = "local.academicreader.prototype"
    private static let encryptionKeyAccount = "api-key-encryption-key"
    private static let legacyPlaintextAPIKeyAccount = "llm-api-key"
    private static let encryptedFileName = "api-key.enc"
    private static let localEncryptionKeyFileName = "api-key.key"
    private static var cachedEncryptionKey: SymmetricKey?

    static func loadAPIKey(provider: LLMProvider) -> String? {
        if let key = loadKeychainEncryptionKey(createIfMissing: false) {
            if let value = decryptAPIKey(at: encryptedAPIKeyURL(for: provider), using: key) {
                return value
            }

            if let legacyValue = decryptAPIKey(at: currentAppLegacyEncryptedAPIKeyURL, using: key)
                ?? decryptAPIKey(at: legacyEncryptedAPIKeyURL, using: key) {
                saveAPIKey(legacyValue, provider: provider)
                try? FileManager.default.removeItem(at: currentAppLegacyEncryptedAPIKeyURL)
                try? FileManager.default.removeItem(at: legacyEncryptedAPIKeyURL)
                return legacyValue
            }
        }

        if let migratedLocalValue = migrateLocalAPIKeyIfAvailable(provider: provider) {
            return migratedLocalValue
        }

        if let plaintextValue = loadLegacyPlaintextAPIKeyFromKeychain() {
            _ = saveAPIKey(plaintextValue, provider: provider)
            deleteLegacyPlaintextAPIKeyFromKeychain()
            return plaintextValue
        }

        return nil
    }

    @discardableResult
    static func saveAPIKey(_ value: String, provider: LLMProvider) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            deleteAPIKeyMaterial(provider: provider)
            return true
        }

        guard let key = loadKeychainEncryptionKey(createIfMissing: true),
              let sealedBox = try? AES.GCM.seal(Data(trimmed.utf8), using: key),
              let encryptedData = sealedBox.combined else {
            return false
        }

        do {
            try FileManager.default.createDirectory(at: appSupportDirectory, withIntermediateDirectories: true)
            let url = encryptedAPIKeyURL(for: provider)
            try encryptedData.write(to: url, options: [.atomic])
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            try? FileManager.default.removeItem(at: localEncryptionKeyURL)
            try? FileManager.default.removeItem(at: legacyEncryptedAPIKeyURL)
            deleteLegacyPlaintextAPIKeyFromKeychain()
            return true
        } catch {
            return false
        }
    }

    static func loadLegacyPlaintextAPIKeyFromKeychain() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: legacyPlaintextAPIKeyAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else {
            return nil
        }

        return value
    }

    static func deleteLegacyPlaintextAPIKeyFromKeychain() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: legacyPlaintextAPIKeyAccount
        ]
        SecItemDelete(query as CFDictionary)
    }

    private static var appSupportDirectory: URL {
        let baseURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return baseURL.appendingPathComponent("ReadExplain", isDirectory: true)
    }

    private static var legacyAppSupportDirectory: URL {
        let baseURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return baseURL.appendingPathComponent("ReadExplain", isDirectory: true)
    }

    private static func encryptedAPIKeyURL(for provider: LLMProvider) -> URL {
        appSupportDirectory.appendingPathComponent("api-key-\(provider.storageKey).enc", isDirectory: false)
    }

    private static var legacyEncryptedAPIKeyURL: URL {
        legacyAppSupportDirectory.appendingPathComponent(encryptedFileName, isDirectory: false)
    }

    private static var currentAppLegacyEncryptedAPIKeyURL: URL {
        appSupportDirectory.appendingPathComponent(encryptedFileName, isDirectory: false)
    }

    private static var localEncryptionKeyURL: URL {
        appSupportDirectory.appendingPathComponent(localEncryptionKeyFileName, isDirectory: false)
    }

    private static func deleteAPIKeyMaterial(provider: LLMProvider) {
        try? FileManager.default.removeItem(at: encryptedAPIKeyURL(for: provider))
    }

    private static func decryptAPIKey(at url: URL, using key: SymmetricKey) -> String? {
        guard let encryptedData = try? Data(contentsOf: url),
              let sealedBox = try? AES.GCM.SealedBox(combined: encryptedData),
              let decryptedData = try? AES.GCM.open(sealedBox, using: key),
              let value = String(data: decryptedData, encoding: .utf8) else {
            return nil
        }
        return value
    }

    private static func migrateLocalAPIKeyIfAvailable(provider: LLMProvider) -> String? {
        guard let localKey = loadLocalEncryptionKeyForMigration() else {
            return nil
        }

        if let value = decryptAPIKey(at: currentAppLegacyEncryptedAPIKeyURL, using: localKey)
            ?? decryptAPIKey(at: legacyEncryptedAPIKeyURL, using: localKey) {
            if saveAPIKey(value, provider: provider) {
                try? FileManager.default.removeItem(at: currentAppLegacyEncryptedAPIKeyURL)
                try? FileManager.default.removeItem(at: localEncryptionKeyURL)
                return value
            }
        }

        return nil
    }

    private static func loadLocalEncryptionKeyForMigration() -> SymmetricKey? {
        if let data = try? Data(contentsOf: localEncryptionKeyURL), data.count == 32 {
            return SymmetricKey(data: data)
        }

        return nil
    }

    private static func loadKeychainEncryptionKey(createIfMissing: Bool) -> SymmetricKey? {
        if let cachedEncryptionKey {
            return cachedEncryptionKey
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: encryptionKeyAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecSuccess, let data = item as? Data {
            if data.count == 32 {
                return cacheKey(from: data)
            }
            guard createIfMissing else {
                return nil
            }
        }

        guard createIfMissing else {
            return nil
        }

        var keyData = Data(count: 32)
        let randomResult = keyData.withUnsafeMutableBytes { buffer in
            SecRandomCopyBytes(kSecRandomDefault, 32, buffer.baseAddress!)
        }
        guard randomResult == errSecSuccess else {
            return nil
        }

        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: encryptionKeyAccount,
            kSecAttrLabel as String: "ReadExplain API Key Encryption Key",
            kSecAttrDescription as String: "Encryption key used by ReadExplain to decrypt the locally stored LLM API key.",
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: keyData
        ]

        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        if addStatus == errSecDuplicateItem {
            let updateQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: encryptionKeyAccount
            ]
            let updateAttributes: [String: Any] = [
                kSecValueData as String: keyData,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            ]
            guard SecItemUpdate(updateQuery as CFDictionary, updateAttributes as CFDictionary) == errSecSuccess else {
                return nil
            }
        } else if addStatus != errSecSuccess {
            return nil
        }

        return cacheKey(from: keyData)
    }

    private static func deleteKeychainEncryptionKey() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: encryptionKeyAccount
        ]
        SecItemDelete(query as CFDictionary)
    }

    private static func cacheKey(from data: Data) -> SymmetricKey {
        let key = SymmetricKey(data: data)
        cachedEncryptionKey = key
        return key
    }
}

@MainActor
final class AppSettings: ObservableObject {
    @Published var interfaceLanguageRawValue: String

    @Published var llmProviderRawValue: String

    @Published var apiKey: String

    @Published var model: String

    @Published var promptTemplate: String

    @Published var targetLanguage: String

    @Published var voiceLanguage: String

    @Published var speechRate: Double

    @Published var enableOptionClickSpeak: Bool

    @Published var enableOptionSelectionExplain: Bool

    @Published var contextRadius: Int

    @Published var overlayOpacity: Double

    private let defaults = UserDefaults.standard

    var interfaceLanguage: InterfaceLanguage {
        InterfaceLanguage(rawValue: interfaceLanguageRawValue) ?? .chinese
    }

    var llmProvider: LLMProvider {
        LLMProvider(rawValue: llmProviderRawValue) ?? .deepSeek
    }

    func localized(_ key: String) -> String {
        L10n.text(key, language: interfaceLanguage)
    }

    var explanationSectionOrder: [ExplanationSection] {
        let template = promptTemplate.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveTemplate = template.isEmpty
            ? PromptTemplateLibrary.defaultTemplate(language: interfaceLanguage)
            : template
        return PromptTemplateLibrary.sectionOrder(for: effectiveTemplate)
    }

    func storedAPIKey(for provider: LLMProvider) -> String {
        EncryptedAPIKeyStore.loadAPIKey(provider: provider) ?? ""
    }

    func storedModel(for provider: LLMProvider) -> String {
        defaults.string(forKey: Self.modelDefaultsKey(for: provider)) ?? ""
    }

    func apply(_ draft: SettingsDraft) {
        interfaceLanguageRawValue = draft.interfaceLanguageRawValue
        llmProviderRawValue = draft.llmProviderRawValue
        apiKey = draft.apiKey
        model = draft.model
        promptTemplate = draft.promptTemplate
        targetLanguage = draft.targetLanguage
        voiceLanguage = draft.voiceLanguage
        speechRate = draft.speechRate
        enableOptionClickSpeak = draft.enableOptionClickSpeak
        enableOptionSelectionExplain = draft.enableOptionSelectionExplain
        contextRadius = draft.contextRadius
        overlayOpacity = draft.overlayOpacity
        save()
    }

    init() {
        let storedProvider = defaults.string(forKey: "llmProvider")
        let storedModel = defaults.string(forKey: "model")
        let legacyAPIKey = defaults.string(forKey: "apiKey") ?? defaults.string(forKey: "openAIAPIKey") ?? ""
        let initialInterfaceLanguageRawValue = defaults.string(forKey: "interfaceLanguage") ?? InterfaceLanguage.chinese.rawValue
        let initialInterfaceLanguage = InterfaceLanguage(rawValue: initialInterfaceLanguageRawValue) ?? .chinese
        interfaceLanguageRawValue = initialInterfaceLanguageRawValue
        let initialProviderRawValue = storedProvider ?? LLMProvider.deepSeek.rawValue
        llmProviderRawValue = initialProviderRawValue
        let initialProvider = LLMProvider(rawValue: initialProviderRawValue) ?? .deepSeek
        let encryptedAPIKey = EncryptedAPIKeyStore.loadAPIKey(provider: initialProvider)
        let initialAPIKey = encryptedAPIKey ?? legacyAPIKey
        apiKey = initialAPIKey
        if encryptedAPIKey == nil, !initialAPIKey.isEmpty {
            EncryptedAPIKeyStore.saveAPIKey(initialAPIKey, provider: initialProvider)
        }
        defaults.removeObject(forKey: "apiKey")
        defaults.removeObject(forKey: "openAIAPIKey")
        if initialAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            model = ""
        } else {
            model = defaults.string(forKey: Self.modelDefaultsKey(for: initialProvider)) ?? storedModel ?? ""
        }
        promptTemplate = defaults.string(forKey: "promptTemplate")
            ?? PromptTemplateLibrary.defaultTemplate(language: initialInterfaceLanguage)
        targetLanguage = SystemVoiceLanguageCatalog.normalizeLegacyLanguageCode(defaults.string(forKey: "targetLanguage") ?? SystemVoiceLanguageCatalog.defaultExplanationLanguage())
        voiceLanguage = SystemVoiceLanguageCatalog.normalizeLegacyLanguageCode(defaults.string(forKey: "voiceLanguage") ?? SystemVoiceLanguageCatalog.defaultReadingLanguage())
        speechRate = defaults.object(forKey: "speechRate") as? Double ?? 0.46
        enableOptionClickSpeak = defaults.object(forKey: "enableOptionClickSpeak") as? Bool ?? true
        enableOptionSelectionExplain = defaults.object(forKey: "enableOptionSelectionExplain") as? Bool ?? true
        contextRadius = defaults.object(forKey: "contextRadius") as? Int ?? 360
        overlayOpacity = defaults.object(forKey: "overlayOpacity") as? Double ?? 0.92
    }

    private func save() {
        defaults.set(interfaceLanguageRawValue, forKey: "interfaceLanguage")
        defaults.set(llmProviderRawValue, forKey: "llmProvider")
        let provider = llmProvider
        let trimmedAPIKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        EncryptedAPIKeyStore.saveAPIKey(trimmedAPIKey, provider: provider)
        defaults.removeObject(forKey: "apiKey")
        defaults.removeObject(forKey: "openAIAPIKey")
        defaults.removeObject(forKey: "model")
        if trimmedAPIKey.isEmpty {
            defaults.removeObject(forKey: Self.modelDefaultsKey(for: provider))
        } else {
            defaults.set(model, forKey: Self.modelDefaultsKey(for: provider))
        }
        defaults.set(promptTemplate, forKey: "promptTemplate")
        defaults.set(targetLanguage, forKey: "targetLanguage")
        defaults.set(voiceLanguage, forKey: "voiceLanguage")
        defaults.set(speechRate, forKey: "speechRate")
        defaults.removeObject(forKey: "autoHideSeconds")
        defaults.set(enableOptionClickSpeak, forKey: "enableOptionClickSpeak")
        defaults.set(enableOptionSelectionExplain, forKey: "enableOptionSelectionExplain")
        defaults.set(contextRadius, forKey: "contextRadius")
        defaults.set(overlayOpacity, forKey: "overlayOpacity")
    }

    private static func modelDefaultsKey(for provider: LLMProvider) -> String {
        "model.\(provider.storageKey)"
    }
}

struct SettingsDraft: Equatable {
    var interfaceLanguageRawValue: String
    var llmProviderRawValue: String
    var apiKey: String
    var model: String
    var promptTemplate: String
    var targetLanguage: String
    var voiceLanguage: String
    var speechRate: Double
    var enableOptionClickSpeak: Bool
    var enableOptionSelectionExplain: Bool
    var contextRadius: Int
    var overlayOpacity: Double

    @MainActor
    init(settings: AppSettings) {
        interfaceLanguageRawValue = settings.interfaceLanguageRawValue
        llmProviderRawValue = settings.llmProviderRawValue
        apiKey = settings.apiKey
        model = settings.model
        promptTemplate = settings.promptTemplate
        targetLanguage = settings.targetLanguage
        voiceLanguage = settings.voiceLanguage
        speechRate = settings.speechRate
        enableOptionClickSpeak = settings.enableOptionClickSpeak
        enableOptionSelectionExplain = settings.enableOptionSelectionExplain
        contextRadius = settings.contextRadius
        overlayOpacity = settings.overlayOpacity
    }

    var interfaceLanguage: InterfaceLanguage {
        InterfaceLanguage(rawValue: interfaceLanguageRawValue) ?? .chinese
    }

    var llmProvider: LLMProvider {
        LLMProvider(rawValue: llmProviderRawValue) ?? .deepSeek
    }
}

struct PromptVariableButton: Identifiable {
    let label: String
    let token: String

    var id: String { token }
}

final class PromptEditorTextView: NSTextView {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if handleEditShortcut(event) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if handleEditShortcut(event) {
            return
        }
        super.keyDown(with: event)
    }

    private func handleEditShortcut(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard flags.contains(.command),
              !flags.contains(.control),
              !flags.contains(.option),
              let key = event.charactersIgnoringModifiers?.lowercased() else {
            return false
        }

        switch key {
        case "a":
            selectAll(nil)
        case "c":
            copy(nil)
        case "v":
            paste(nil)
        case "x":
            cut(nil)
        case "z":
            if flags.contains(.shift) {
                undoManager?.redo()
            } else {
                undoManager?.undo()
            }
        default:
            return false
        }

        return true
    }
}

struct PromptTextEditor: NSViewRepresentable {
    @Binding var text: String
    @Binding var insertionToken: String?

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false

        let textView = PromptEditorTextView()
        textView.delegate = context.coordinator
        textView.string = text
        textView.font = NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        textView.drawsBackground = false
        textView.isRichText = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.allowsUndo = true
        textView.textContainerInset = NSSize(width: 7, height: 7)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(
            width: scrollView.contentSize.width,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.setSelectedRange(NSRange(location: textView.string.utf16.count, length: 0))

        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView else {
            return
        }

        if textView.string != text, !context.coordinator.isApplyingProgrammaticChange {
            let selectedRange = textView.selectedRange()
            textView.string = text
            textView.font = NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            textView.setSelectedRange(clampedRange(selectedRange, in: textView.string))
        }

        guard let token = insertionToken, !token.isEmpty else {
            return
        }

        context.coordinator.isApplyingProgrammaticChange = true
        textView.window?.makeFirstResponder(textView)
        textView.insertText(token, replacementRange: textView.selectedRange())
        let updatedText = textView.string
        context.coordinator.isApplyingProgrammaticChange = false

        DispatchQueue.main.async {
            text = updatedText
            insertionToken = nil
        }
    }

    private func clampedRange(_ range: NSRange, in value: String) -> NSRange {
        let length = value.utf16.count
        let location = min(max(0, range.location), length)
        let maxLength = max(0, length - location)
        return NSRange(location: location, length: min(range.length, maxLength))
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PromptTextEditor
        var isApplyingProgrammaticChange = false

        init(_ parent: PromptTextEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard !isApplyingProgrammaticChange,
                  let textView = notification.object as? NSTextView else {
                return
            }
            parent.text = textView.string
        }
    }
}

@MainActor
final class SelectionReader {
    private var isReadingSelection = false

    func isTrustedForAccessibility(prompt: Bool) -> Bool {
        let options = ["AXTrustedCheckOptionPrompt": prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    func readSelection(contextRadius: Int, waitForOptionRelease: Bool = true) async -> SelectionSnapshot? {
        guard !Task.isCancelled else {
            return nil
        }

        guard !isReadingSelection else {
            return nil
        }

        isReadingSelection = true
        defer {
            isReadingSelection = false
        }

        guard await waitForSelectionGestureToFinish(waitForOptionRelease: waitForOptionRelease) else {
            return nil
        }

        let axSelectionBeforeCopy = readFromAccessibility(contextRadius: contextRadius)

        // 快速路径：AX 已拿到合法选区且上下文足够，跳过 Cmd+C 注入与二次 AX 遍历。
        if let axSelection = axSelectionBeforeCopy,
           contextQualityScore(axSelection.context, term: axSelection.term) > 1 {
            return axSelection
        }

        if let copiedSelection = await readFromClipboardFallback(contextRadius: contextRadius) {
            if let axSelection = bestAccessibilityContext(
                for: copiedSelection.term,
                candidates: [axSelectionBeforeCopy]
            ), contextQualityScore(axSelection.context, term: copiedSelection.term) > 1 {
                return SelectionSnapshot(
                    term: copiedSelection.term,
                    context: axSelection.context,
                    sourceApp: copiedSelection.sourceApp
                )
            }

            let axSelectionAfterCopy = readFromAccessibility(
                contextRadius: contextRadius,
                matchingTerm: copiedSelection.term
            )
            if let axSelection = bestAccessibilityContext(
                for: copiedSelection.term,
                candidates: [axSelectionAfterCopy]
            ) {
                return SelectionSnapshot(
                    term: copiedSelection.term,
                    context: axSelection.context,
                    sourceApp: copiedSelection.sourceApp
                )
            }
            if let appContext = readAppSpecificContext(
                term: copiedSelection.term,
                sourceApp: copiedSelection.sourceApp,
                contextRadius: contextRadius
            ) {
                return SelectionSnapshot(
                    term: copiedSelection.term,
                    context: normalizeContext(appContext),
                    sourceApp: copiedSelection.sourceApp
                )
            }
            return copiedSelection
        }

        return axSelectionBeforeCopy
    }

    private func bestAccessibilityContext(for term: String, candidates: [SelectionSnapshot?]) -> SelectionSnapshot? {
        candidates
            .compactMap { $0 }
            .filter { selectionsMatchForContext(term, $0.term) }
            .max { lhs, rhs in
                contextQualityScore(lhs.context, term: term) < contextQualityScore(rhs.context, term: term)
            }
    }

    private func contextQualityScore(_ context: String, term: String) -> Int {
        let normalizedContext = normalizeContext(context)
        let normalizedTerm = normalizeContext(term)
        guard !normalizedContext.isEmpty else {
            return 0
        }

        if normalizedContext.localizedCaseInsensitiveCompare(normalizedTerm) == .orderedSame {
            return 1
        }

        let wordCount = normalizedContext.split(whereSeparator: { $0.isWhitespace }).count
        return normalizedContext.count + wordCount * 20
    }

    private func readFromAccessibility(contextRadius: Int, matchingTerm: String? = nil) -> SelectionSnapshot? {
        guard let app = NSWorkspace.shared.frontmostApplication else {
            return nil
        }

        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        let sourceApp = app.localizedName ?? "Unknown App"
        let roots = accessibilitySearchRoots(for: appElement)
        let candidates = accessibilitySelectionCandidates(
            from: roots,
            sourceApp: sourceApp,
            contextRadius: contextRadius,
            matchingTerm: matchingTerm
        )

        return candidates.max { lhs, rhs in
            let term = matchingTerm ?? lhs.term
            return contextQualityScore(lhs.context, term: term) < contextQualityScore(rhs.context, term: term)
        }
    }

    private func accessibilitySearchRoots(for appElement: AXUIElement) -> [AXUIElement] {
        var roots: [AXUIElement] = []
        if let focusedElement = copyElementAttribute(kAXFocusedUIElementAttribute as CFString, from: appElement) {
            roots.append(focusedElement)
        }
        if let focusedWindow = copyElementAttribute(kAXFocusedWindowAttribute as CFString, from: appElement) {
            roots.append(focusedWindow)
        }
        if roots.isEmpty {
            roots.append(contentsOf: copyElementArrayAttribute(kAXWindowsAttribute as CFString, from: appElement))
        }
        if roots.isEmpty {
            roots.append(appElement)
        }
        return uniqueElements(roots)
    }

    private func accessibilitySelectionCandidates(
        from roots: [AXUIElement],
        sourceApp: String,
        contextRadius: Int,
        matchingTerm: String?
    ) -> [SelectionSnapshot] {
        let maxDepth = 12
        let maxNodes = 800
        let childAttributes: [CFString] = [
            kAXChildrenAttribute as CFString,
            "AXVisibleChildren" as CFString,
            "AXContents" as CFString
        ]
        var queue: [(element: AXUIElement, depth: Int)] = roots.map { (element: $0, depth: 0) }
        var visited = Set<CFHashCode>()
        var candidates: [SelectionSnapshot] = []

        while !queue.isEmpty, visited.count < maxNodes {
            let current = queue.removeFirst()
            let identity = CFHash(current.element)
            guard !visited.contains(identity) else {
                continue
            }
            visited.insert(identity)

            let role = copyStringAttribute(kAXRoleAttribute as CFString, from: current.element) ?? ""
            if shouldSkipAccessibilitySubtree(role: role) {
                continue
            }

            if let snapshot = selectionSnapshot(
                from: current.element,
                sourceApp: sourceApp,
                contextRadius: contextRadius,
                matchingTerm: matchingTerm
            ) {
                candidates.append(snapshot)
            }

            guard current.depth < maxDepth else {
                continue
            }

            for attribute in childAttributes {
                for child in copyElementArrayAttribute(attribute, from: current.element) {
                    queue.append((element: child, depth: current.depth + 1))
                }
            }
        }

        return candidates
    }

    private func shouldSkipAccessibilitySubtree(role: String) -> Bool {
        switch role {
        case "AXMenuBar", "AXMenu", "AXMenuItem", "AXMenuBarItem":
            return true
        default:
            return false
        }
    }

    private func selectionSnapshot(
        from element: AXUIElement,
        sourceApp: String,
        contextRadius: Int,
        matchingTerm: String?
    ) -> SelectionSnapshot? {
        let selectedRange = copySelectedRange(from: element)
        let selectedText = copyStringAttribute(
            kAXSelectedTextAttribute as CFString,
            from: element
        ) ?? selectedRange.flatMap {
            copyStringForRange(from: element, range: $0)
        }

        if let term = normalizeSelection(selectedText), !term.isEmpty {
            if let matchingTerm, !selectionsMatchForContext(term, matchingTerm) {
                if let context = textContextFromElement(currentElement: element, term: matchingTerm, radius: contextRadius) {
                    return SelectionSnapshot(
                        term: matchingTerm,
                        context: normalizeContext(context),
                        sourceApp: sourceApp
                    )
                }
                return nil
            }

            let fullText = copyStringAttribute(kAXValueAttribute as CFString, from: element) ?? ""
            let context = accessibilityContextSnippet(
                from: element,
                fullText: fullText,
                selectedRange: selectedRange,
                term: term,
                radius: contextRadius
            )

            return SelectionSnapshot(
                term: term,
                context: normalizeContext(context.isEmpty ? term : context),
                sourceApp: sourceApp
            )
        }

        if let matchingTerm,
           let context = textContextFromElement(currentElement: element, term: matchingTerm, radius: contextRadius) {
            return SelectionSnapshot(
                term: matchingTerm,
                context: normalizeContext(context),
                sourceApp: sourceApp
            )
        }

        return nil
    }

    private func textContextFromElement(currentElement element: AXUIElement, term: String, radius: Int) -> String? {
        let attributes: [CFString] = [
            kAXValueAttribute as CFString,
            kAXTitleAttribute as CFString,
            kAXDescriptionAttribute as CFString,
            "AXHelp" as CFString
        ]

        for attribute in attributes {
            guard let text = copyStringAttribute(attribute, from: element),
                  let context = contextAroundFirstOccurrence(of: term, in: text, radius: max(radius, 700)),
                  contextQualityScore(context, term: term) > 1 else {
                continue
            }
            return context
        }

        return nil
    }

    private func readFromClipboardFallback(contextRadius: Int) async -> SelectionSnapshot? {
        let frontmostApplication = NSWorkspace.shared.frontmostApplication
        let sourceProcessIdentifier = frontmostApplication?.processIdentifier
        let sourceApp = frontmostApplication?.localizedName ?? "Unknown App"
        let pasteboard = NSPasteboard.general
        let previousItems: [NSPasteboardItem] = pasteboard.pasteboardItems?.map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) {
                    copy.setData(data, forType: type)
                }
            }
            return copy
        } ?? []

        let marker = "ReadExplainSelectionProbe-\(UUID().uuidString)"
        pasteboard.clearContents()
        guard pasteboard.setString(marker, forType: .string) else {
            restorePasteboard(pasteboard, items: previousItems)
            return nil
        }
        defer {
            restorePasteboard(pasteboard, items: previousItems)
        }

        let markerChangeCount = pasteboard.changeCount
        await postCopyShortcut()

        let deadline = Date().addingTimeInterval(0.6)
        while Date() < deadline {
            guard !Task.isCancelled else {
                return nil
            }

            if let sourceProcessIdentifier,
               NSWorkspace.shared.frontmostApplication?.processIdentifier != sourceProcessIdentifier {
                return nil
            }

            if pasteboard.changeCount != markerChangeCount,
               let copied = pasteboard.string(forType: .string),
               copied != marker,
               let term = normalizeSelection(copied),
               !term.isEmpty {
                return SelectionSnapshot(
                    term: term,
                    context: normalizeContext(contextFromCopiedSelection(term, radius: contextRadius)),
                    sourceApp: sourceApp
                )
            }
            try? await Task.sleep(for: .milliseconds(15))
        }

        return nil
    }

    private func selectionsMatchForContext(_ lhs: String, _ rhs: String) -> Bool {
        guard let left = normalizeSelection(lhs),
              let right = normalizeSelection(rhs) else {
            return false
        }

        return left.lowercased() == right.lowercased()
    }

    private func contextFromCopiedSelection(_ copied: String, radius: Int) -> String {
        let normalized = normalizeContext(copied)
        if normalized.count <= max(80, radius * 2) {
            return normalized
        }
        return String(normalized.prefix(max(80, radius * 2)))
    }

    private func readAppSpecificContext(term: String, sourceApp: String, contextRadius: Int) -> String? {
        if let browserContext = readBrowserSelectionContext(sourceApp: sourceApp),
           contextQualityScore(browserContext, term: term) > 1 {
            return browserContext
        }

        if let documentContext = readPDFDocumentContext(sourceApp: sourceApp, term: term, contextRadius: contextRadius),
           contextQualityScore(documentContext, term: term) > 1 {
            return documentContext
        }

        return nil
    }

    private func readBrowserSelectionContext(sourceApp: String) -> String? {
        guard let script = browserContextAppleScript(sourceApp: sourceApp) else {
            return nil
        }
        return runAppleScript(script)
    }

    private func browserContextAppleScript(sourceApp: String) -> String? {
        let lowercasedApp = sourceApp.lowercased()
        let javascript = appleScriptQuotedString(browserContextJavaScript())

        if lowercasedApp.contains("safari") {
            return """
            tell application "Safari"
                if not (exists front window) then return ""
                return do JavaScript \(javascript) in current tab of front window
            end tell
            """
        }

        let chromiumAppNames = [
            "google chrome": "Google Chrome",
            "chrome": "Google Chrome",
            "microsoft edge": "Microsoft Edge",
            "edge": "Microsoft Edge",
            "brave": "Brave Browser",
            "arc": "Arc"
        ]

        for (needle, applicationName) in chromiumAppNames where lowercasedApp.contains(needle) {
            return """
            tell application "\(applicationName)"
                if not (exists front window) then return ""
                return execute active tab of front window javascript \(javascript)
            end tell
            """
        }

        return nil
    }

    private func browserContextJavaScript() -> String {
        """
        (function() {
          var selection = window.getSelection && window.getSelection();
          if (!selection || selection.rangeCount === 0) { return ""; }
          var selected = String(selection.toString() || "").trim();
          if (!selected) { return ""; }
          var range = selection.getRangeAt(0);
          var node = range.commonAncestorContainer;
          if (node && node.nodeType === Node.TEXT_NODE) { node = node.parentElement; }
          var element = node && node.nodeType === Node.ELEMENT_NODE ? node : null;
          function clean(value) { return String(value || "").replace(/\\s+/g, " ").trim(); }
          function textOf(value) { return clean((value && (value.innerText || value.textContent)) || ""); }
          var blockTags = {P:1, LI:1, TD:1, TH:1, BLOCKQUOTE:1, FIGCAPTION:1, ARTICLE:1, SECTION:1};
          var block = element;
          while (block && block !== document.body) {
            var text = textOf(block);
            if (blockTags[block.tagName] || (text.length >= 80 && text.toLowerCase().indexOf(selected.toLowerCase()) >= 0)) { break; }
            block = block.parentElement;
          }
          var context = textOf(block) || textOf(document.body);
          var lowerContext = context.toLowerCase();
          var lowerSelected = selected.toLowerCase();
          var index = lowerContext.indexOf(lowerSelected);
          if (index >= 0) {
            var start = Math.max(0, index - 700);
            var end = Math.min(context.length, index + selected.length + 700);
            return context.slice(start, end);
          }
          return context.slice(0, 1400);
        })();
        """
    }

    private func readPDFDocumentContext(sourceApp: String, term: String, contextRadius: Int) -> String? {
        let lowercasedApp = sourceApp.lowercased()
        guard lowercasedApp.contains("preview")
            || lowercasedApp.contains("预览")
            || lowercasedApp.contains("acrobat")
            || lowercasedApp.contains("pdf")
            || lowercasedApp.contains("zotero") else {
            return nil
        }

        guard let documentURL = frontmostDocumentURL(),
              documentURL.pathExtension.lowercased() == "pdf",
              let document = PDFDocument(url: documentURL),
              let text = document.string else {
            return nil
        }

        return contextAroundFirstOccurrence(of: term, in: text, radius: max(contextRadius, 700))
    }

    private func frontmostDocumentURL() -> URL? {
        guard let app = NSWorkspace.shared.frontmostApplication else {
            return nil
        }

        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        let roots = accessibilitySearchRoots(for: appElement)
        let attributeNames: [CFString] = [
            kAXDocumentAttribute as CFString,
            "AXURL" as CFString,
            "AXFilename" as CFString
        ]
        var queue: [(element: AXUIElement, depth: Int)] = roots.map { (element: $0, depth: 0) }
        var visited = Set<CFHashCode>()

        while !queue.isEmpty, visited.count < 220 {
            let current = queue.removeFirst()
            let identity = CFHash(current.element)
            guard !visited.contains(identity) else {
                continue
            }
            visited.insert(identity)

            for attribute in attributeNames {
                if let value = copyAttribute(attribute, from: current.element),
                   let url = documentURL(from: value) {
                    return url
                }
            }

            guard current.depth < 6 else {
                continue
            }
            for attribute in [kAXChildrenAttribute as CFString, "AXVisibleChildren" as CFString, "AXContents" as CFString] {
                for child in copyElementArrayAttribute(attribute, from: current.element) {
                    queue.append((element: child, depth: current.depth + 1))
                }
            }
        }

        return nil
    }

    private func contextAroundFirstOccurrence(of term: String, in text: String, radius: Int) -> String? {
        let trimmedTerm = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTerm.isEmpty,
              let range = text.range(of: trimmedTerm, options: [.caseInsensitive, .diacriticInsensitive]) else {
            return nil
        }

        let prefixDistance = text.distance(from: text.startIndex, to: range.lowerBound)
        let suffixDistance = text.distance(from: range.upperBound, to: text.endIndex)
        let start = text.index(range.lowerBound, offsetBy: -min(radius, prefixDistance))
        let end = text.index(range.upperBound, offsetBy: min(radius, suffixDistance))
        return String(text[start..<end])
    }

    private func runAppleScript(_ source: String) -> String? {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else {
            return nil
        }
        let output = script.executeAndReturnError(&error)
        guard error == nil else {
            return nil
        }
        return output.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func appleScriptQuotedString(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
        return "\"\(escaped)\""
    }

    private func copyAttribute(_ attribute: CFString, from element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard result == .success else {
            return nil
        }
        return value
    }

    private func documentURL(from value: CFTypeRef) -> URL? {
        if CFGetTypeID(value) == CFURLGetTypeID(),
           let url = value as? URL {
            return url
        }

        guard let string = value as? String else {
            return nil
        }
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }

        if let url = URL(string: trimmed), url.isFileURL {
            return url
        }
        if trimmed.hasPrefix("/") {
            return URL(fileURLWithPath: trimmed)
        }
        return nil
    }

    private func copyElementAttribute(_ attribute: CFString, from element: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard result == .success, let value,
              CFGetTypeID(value) == AXUIElementGetTypeID() else {
            return nil
        }
        return (value as! AXUIElement)
    }

    private func copyElementArrayAttribute(_ attribute: CFString, from element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard result == .success, let value else {
            return []
        }

        if CFGetTypeID(value) == AXUIElementGetTypeID() {
            return [(value as! AXUIElement)]
        }

        guard let values = value as? [AnyObject] else {
            return []
        }

        return values.compactMap { item -> AXUIElement? in
            let value = item as CFTypeRef
            guard CFGetTypeID(value) == AXUIElementGetTypeID() else {
                return nil
            }
            return (value as! AXUIElement)
        }
    }

    private func uniqueElements(_ elements: [AXUIElement]) -> [AXUIElement] {
        var seen = Set<CFHashCode>()
        var unique: [AXUIElement] = []
        for element in elements {
            let identity = CFHash(element)
            guard !seen.contains(identity) else {
                continue
            }
            seen.insert(identity)
            unique.append(element)
        }
        return unique
    }

    private func copyStringAttribute(_ attribute: CFString, from element: AXUIElement) -> String? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard result == .success else {
            return nil
        }
        return value as? String
    }

    private func copyIntAttribute(_ attribute: CFString, from element: AXUIElement) -> Int? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard result == .success else {
            return nil
        }

        if let number = value as? NSNumber {
            return number.intValue
        }
        return nil
    }

    private func copySelectedRange(from element: AXUIElement) -> CFRange? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(
            element,
            kAXSelectedTextRangeAttribute as CFString,
            &value
        )
        guard result == .success, let axValue = value else {
            return nil
        }

        var range = CFRange()
        let success = AXValueGetValue(axValue as! AXValue, .cfRange, &range)
        return success ? range : nil
    }

    private func copyStringForRange(from element: AXUIElement, range: CFRange) -> String? {
        var mutableRange = range
        guard let rangeValue = AXValueCreate(.cfRange, &mutableRange) else {
            return nil
        }

        var value: CFTypeRef?
        let result = AXUIElementCopyParameterizedAttributeValue(
            element,
            kAXStringForRangeParameterizedAttribute as CFString,
            rangeValue,
            &value
        )
        guard result == .success else {
            return nil
        }

        return value as? String
    }

    private func accessibilityContextSnippet(
        from element: AXUIElement,
        fullText: String,
        selectedRange: CFRange?,
        term: String,
        radius: Int
    ) -> String {
        if let selectedRange {
            let characterCount = copyIntAttribute("AXNumberOfCharacters" as CFString, from: element)
            for effectiveRadius in contextRadiusCandidates(radius) {
                let location = max(0, selectedRange.location - effectiveRadius)
                let requestedLength = selectedRange.length + effectiveRadius * 2
                let length = characterCount.map { max(0, min(requestedLength, $0 - location)) } ?? requestedLength
                guard length > selectedRange.length else {
                    continue
                }
                let contextRange = CFRange(
                    location: location,
                    length: length
                )
                if let rangedContext = copyStringForRange(from: element, range: contextRange),
                   contextQualityScore(rangedContext, term: term) > 1 {
                    return rangedContext
                }
            }
        }

        let valueContext = contextSnippet(from: fullText, selectedRange: selectedRange, radius: radius)
        if contextQualityScore(valueContext, term: term) > 1 {
            return valueContext
        }

        return ""
    }

    private func contextRadiusCandidates(_ radius: Int) -> [Int] {
        let candidates = [radius, radius / 2, 240, 120, 60]
            .map { max(20, $0) }
        return Array(Set(candidates)).sorted(by: >)
    }

    private func contextSnippet(from text: String, selectedRange: CFRange?, radius: Int) -> String {
        guard !text.isEmpty else {
            return ""
        }

        let textLength = text.utf16.count
        guard let selectedRange,
              selectedRange.location >= 0,
              selectedRange.length >= 0,
              selectedRange.location < textLength else {
            return String(text.prefix(max(0, radius * 2)))
        }

        let startOffset = max(0, selectedRange.location - radius)
        let endOffset = min(textLength, selectedRange.location + selectedRange.length + radius)
        guard let start = stringIndex(in: text, utf16Offset: startOffset),
              let end = stringIndex(in: text, utf16Offset: endOffset),
              start <= end else {
            return String(text.prefix(max(0, radius * 2)))
        }
        return String(text[start..<end])
    }

    private func stringIndex(in text: String, utf16Offset: Int) -> String.Index? {
        let boundedOffset = min(max(0, utf16Offset), text.utf16.count)
        let utf16Index = text.utf16.index(text.utf16.startIndex, offsetBy: boundedOffset)
        return String.Index(utf16Index, within: text)
    }

    private func normalizeSelection(_ text: String?) -> String? {
        guard let text else {
            return nil
        }
        let wrappingCharacters = CharacterSet.whitespacesAndNewlines.union(
            CharacterSet(charactersIn: "\"“”‘’'`.,;:!?()[]{}<>")
        )
        let normalized = normalizeContext(text)
            .trimmingCharacters(in: wrappingCharacters)

        guard isPlausibleAcademicSelection(normalized) else {
            return nil
        }

        return normalized
    }

    private func isPlausibleAcademicSelection(_ text: String) -> Bool {
        guard !text.isEmpty, text.count <= 120 else {
            return false
        }

        let words = text
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
        guard !words.isEmpty, words.count <= 12 else {
            return false
        }

        let hasEnglishOrGreekLetter = text.unicodeScalars.contains { scalar in
            isEnglishOrGreekLetter(scalar)
        }
        guard hasEnglishOrGreekLetter else {
            return false
        }

        let allowedCharacters = text.unicodeScalars.allSatisfy { scalar in
            isAllowedSelectionScalar(scalar)
        }
        guard allowedCharacters else {
            return false
        }

        let sentenceEndingCharacters = CharacterSet(charactersIn: ".!?。！？")
        let hasSentenceEnding = text.unicodeScalars.contains { scalar in
            sentenceEndingCharacters.contains(scalar)
        }
        if hasSentenceEnding, words.count > 4 {
            return false
        }

        return true
    }

    private func isEnglishOrGreekLetter(_ scalar: Unicode.Scalar) -> Bool {
        let value = scalar.value
        return (65...90).contains(value)
            || (97...122).contains(value)
            || (0x00C0...0x024F).contains(value)
            || (0x1E00...0x1EFF).contains(value)
            || (0x0370...0x03FF).contains(value)
            || (0xFB00...0xFB06).contains(value)
    }

    private func isAllowedSelectionScalar(_ scalar: Unicode.Scalar) -> Bool {
        let value = scalar.value
        if (48...57).contains(value)
            || (0x2070...0x209F).contains(value)
            || isEnglishOrGreekLetter(scalar) {
            return true
        }

        if CharacterSet.whitespacesAndNewlines.contains(scalar) {
            return true
        }

        let allowedSymbols = CharacterSet(charactersIn: "-‐‑‒–—'’/()+.,^_&+=")
        return allowedSymbols.contains(scalar)
    }

    private func normalizeContext(_ text: String) -> String {
        text
            .replacingOccurrences(of: "ﬀ", with: "ff")
            .replacingOccurrences(of: "ﬁ", with: "fi")
            .replacingOccurrences(of: "ﬂ", with: "fl")
            .replacingOccurrences(of: "ﬃ", with: "ffi")
            .replacingOccurrences(of: "ﬄ", with: "ffl")
            .replacingOccurrences(of: "ﬅ", with: "st")
            .replacingOccurrences(of: "ﬆ", with: "st")
            .replacingOccurrences(of: "\u{00AD}", with: "")
            .replacingOccurrences(of: "\u{200B}", with: "")
            .replacingOccurrences(of: "\u{2060}", with: "")
            .replacingOccurrences(of: "-\n", with: "")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func postCopyShortcut() async {
        let keyCodeForC: CGKeyCode = 8
        let source = CGEventSource(stateID: .hidSystemState)
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCodeForC, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCodeForC, keyDown: false)

        keyDown?.flags = .maskCommand
        keyUp?.flags = .maskCommand
        keyDown?.post(tap: .cgSessionEventTap)
        try? await Task.sleep(for: .milliseconds(35))
        keyUp?.post(tap: .cgSessionEventTap)
    }

    private func waitForSelectionGestureToFinish(waitForOptionRelease: Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(1.5)
        while Date() < deadline {
            guard !Task.isCancelled else {
                return false
            }

            let flags = NSEvent.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let mouseButtons = NSEvent.pressedMouseButtons
            let leftMouseIsPressed = (mouseButtons & 1) != 0
            let optionIsReady = !waitForOptionRelease || !flags.contains(.option)
            if optionIsReady, !leftMouseIsPressed {
                return true
            }
            try? await Task.sleep(for: .milliseconds(25))
        }
        return false
    }

    private func restorePasteboard(_ pasteboard: NSPasteboard, items: [NSPasteboardItem]) {
        pasteboard.clearContents()
        if !items.isEmpty {
            pasteboard.writeObjects(items)
        }
    }
}

@MainActor
final class SpeechService {
    private let synthesizer = AVSpeechSynthesizer()
    private var lastUtteranceText = ""

    func speak(_ text: String, language: String, rate: Double) {
        let cleanText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanText.isEmpty else {
            return
        }

        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        lastUtteranceText = cleanText
        let utterance = AVSpeechUtterance(string: cleanText)
        utterance.voice = AVSpeechSynthesisVoice(language: language)
        utterance.rate = Float(rate)
        synthesizer.speak(utterance)
    }

    func repeatLast(language: String, rate: Double) {
        speak(lastUtteranceText, language: language, rate: rate)
    }
}

@MainActor
final class ExplanationService {
    enum ExplanationError: Error {
        case missingText
        case invalidResponse
    }

    func explain(selection: SelectionSnapshot, settings: AppSettings) async -> AcademicExplanation {
        let apiKey = settings.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else {
            return AcademicExplanation.localFallback(for: selection)
        }

        do {
            let instructionPrompt = renderInstructionPrompt(selection: selection, settings: settings)
            let inputPayload = renderSelectionInputPayload(selection: selection, settings: settings)
            let allowsAcademicSection = shouldAllowAcademicSection(settings: settings)

            switch settings.llmProvider {
            case .openAI:
                return try await requestOpenAIExplanation(
                    selection: selection,
                    apiKey: apiKey,
                    model: settings.model,
                    instructionPrompt: instructionPrompt,
                    inputPayload: inputPayload,
                    allowsAcademicSection: allowsAcademicSection
                )
            case .deepSeek, .qwen, .moonshot, .moonshotCN, .kimiCode, .siliconFlow, .minimax, .zhipu, .openRouter:
                return try await requestChatCompletionExplanation(
                    provider: settings.llmProvider,
                    selection: selection,
                    apiKey: apiKey,
                    model: settings.model,
                    instructionPrompt: instructionPrompt,
                    inputPayload: inputPayload,
                    allowsAcademicSection: allowsAcademicSection
                )
            }
        } catch {
            var fallback = AcademicExplanation.localFallback(for: selection)
            fallback.meaningInContext = "LLM 请求失败：\(redactSecrets(error.localizedDescription, secrets: [apiKey]))"
            return fallback
        }
    }

    func fetchModels(provider: LLMProvider, apiKey: String) async throws -> [String] {
        let trimmedAPIKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedAPIKey.isEmpty else {
            throw ExplanationError.missingText
        }

        return try await requestModelList(provider: provider, apiKey: trimmedAPIKey)
    }

    private func requestModelList(provider: LLMProvider, apiKey: String) async throws -> [String] {
        var request = URLRequest(url: provider.modelsURL)
        request.httpMethod = "GET"
        request.timeoutInterval = 25
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        if let httpResponse = response as? HTTPURLResponse,
           !(200..<300).contains(httpResponse.statusCode) {
            let message = providerErrorMessage(provider: provider.rawValue, statusCode: httpResponse.statusCode, data: data, apiKey: apiKey)
            throw NSError(domain: provider.rawValue, code: httpResponse.statusCode, userInfo: [NSLocalizedDescriptionKey: message])
        }

        let models = extractModelIDs(from: data)
        guard !models.isEmpty else {
            throw ExplanationError.invalidResponse
        }
        return models
    }

    private func requestChatCompletionExplanation(
        provider: LLMProvider,
        selection: SelectionSnapshot,
        apiKey: String,
        model: String,
        instructionPrompt: String,
        inputPayload: String,
        allowsAcademicSection: Bool
    ) async throws -> AcademicExplanation {
        var request = URLRequest(url: provider.chatCompletionsURL)
        request.httpMethod = "POST"
        request.timeoutInterval = 35
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let systemInstruction = responseFormatInstruction()

        let body: [String: Any] = [
            "model": normalizedModel(model, provider: provider),
            "messages": [
                [
                    "role": "system",
                    "content": systemInstruction
                ],
                [
                    "role": "user",
                    "content": renderLLMUserMessage(
                        instructionPrompt: instructionPrompt,
                        inputPayload: inputPayload
                    )
                ]
            ],
            "max_tokens": 2000,
            "response_format": [
                "type": "json_object"
            ]
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)

        if let httpResponse = response as? HTTPURLResponse,
           !(200..<300).contains(httpResponse.statusCode) {
            let message = providerErrorMessage(provider: provider.rawValue, statusCode: httpResponse.statusCode, data: data, apiKey: apiKey)
            throw NSError(domain: provider.rawValue, code: httpResponse.statusCode, userInfo: [NSLocalizedDescriptionKey: message])
        }

        guard let outputText = extractChatCompletionText(from: data),
              let decodedData = stripJSONCodeFence(outputText).data(using: .utf8) else {
            throw ExplanationError.missingText
        }

        let decoded = try JSONDecoder().decode(AcademicExplanation.self, from: decodedData)
        return AcademicExplanation(
            term: decoded.term.isEmpty ? selection.term : decoded.term,
            pronunciationHint: decoded.pronunciationHint,
            meaningInContext: decoded.meaningInContext,
            academicExplanation: allowsAcademicSection ? decoded.academicExplanation : "",
            wordFormation: decoded.wordFormation,
            sentenceTranslation: decoded.sentenceTranslation,
            domain: decoded.domain,
            confidence: decoded.confidence
        )
    }

    private func requestOpenAIExplanation(
        selection: SelectionSnapshot,
        apiKey: String,
        model: String,
        instructionPrompt: String,
        inputPayload: String,
        allowsAcademicSection: Bool
    ) async throws -> AcademicExplanation {
        var request = URLRequest(url: LLMProvider.openAI.responsesURL)
        request.httpMethod = "POST"
        request.timeoutInterval = 35
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let schema: [String: Any] = [
            "type": "object",
            "additionalProperties": false,
            "properties": [
                "term": ["type": "string"],
                "pronunciationHint": ["type": "string"],
                "meaningInContext": ["type": "string"],
                "academicExplanation": ["type": "string"],
                "wordFormation": ["type": "string"],
                "sentenceTranslation": ["type": "string"],
                "domain": ["type": "string"],
                "confidence": ["type": "number"]
            ],
            "required": [
                "term",
                "pronunciationHint",
                "meaningInContext",
                "academicExplanation",
                "wordFormation",
                "sentenceTranslation",
                "domain",
                "confidence"
            ]
        ]

        let body: [String: Any] = [
            "model": normalizedModel(model, provider: .openAI),
            "input": [
                [
                    "role": "system",
                    "content": responseFormatInstruction()
                ],
                [
                    "role": "user",
                    "content": renderLLMUserMessage(
                        instructionPrompt: instructionPrompt,
                        inputPayload: inputPayload
                    )
                ]
            ],
            "max_output_tokens": 2000,
            "text": [
                "format": [
                    "type": "json_schema",
                    "name": "academic_term_explanation",
                    "strict": true,
                    "schema": schema
                ]
            ]
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)

        if let httpResponse = response as? HTTPURLResponse,
           !(200..<300).contains(httpResponse.statusCode) {
            let message = providerErrorMessage(provider: "OpenAI", statusCode: httpResponse.statusCode, data: data, apiKey: apiKey)
            throw NSError(domain: "OpenAI", code: httpResponse.statusCode, userInfo: [NSLocalizedDescriptionKey: message])
        }

        guard let outputText = extractResponseOutputText(from: data),
              let decodedData = outputText.data(using: .utf8) else {
            throw ExplanationError.missingText
        }

        let decoded = try JSONDecoder().decode(AcademicExplanation.self, from: decodedData)
        return AcademicExplanation(
            term: decoded.term.isEmpty ? selection.term : decoded.term,
            pronunciationHint: decoded.pronunciationHint,
            meaningInContext: decoded.meaningInContext,
            academicExplanation: allowsAcademicSection ? decoded.academicExplanation : "",
            wordFormation: decoded.wordFormation,
            sentenceTranslation: decoded.sentenceTranslation,
            domain: decoded.domain,
            confidence: decoded.confidence
        )
    }

    private func normalizedModel(_ model: String, provider: LLMProvider) -> String {
        let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? provider.defaultModel : trimmed
    }

    private func responseFormatInstruction() -> String {
        """
        Follow the user-configured prompt in the user message exactly as the semantic task.
        Do not add tasks, sections, examples, meanings, or academic explanations that the user-configured prompt did not ask for.
        The user-configured prompt has already had variables such as {{term}} and {{context}} replaced.
        Use only the current input data as context. Do not invent a different sentence or unrelated example.
        Map only the user-requested answer into these JSON fields:
        - sentenceTranslation: content corresponding to the user's translation or definition request; otherwise use an empty string.
        - meaningInContext: content corresponding to the user's contextual explanation request; otherwise use an empty string.
        - academicExplanation: use an empty string unless the user-configured prompt explicitly asks for a separate academic or domain-specific explanation section.
        - wordFormation: content corresponding to the user's word root, etymology, or morphological breakdown request; otherwise use an empty string. Put word formation content only in this field, never in academicExplanation.
        Do not put section headings inside field values. The app renders fixed section headings.
        Return only one valid JSON object with exactly these keys:
        term, pronunciationHint, meaningInContext, academicExplanation, wordFormation, sentenceTranslation, domain, confidence.
        confidence must be a number from 0 to 1. Do not wrap the JSON in Markdown.
        Keep the whole response concise: aim for 1000 tokens or fewer (roughly 700 Chinese characters). Do not repeat the term or copy the context verbatim.
        """
    }

    private func shouldAllowAcademicSection(settings: AppSettings) -> Bool {
        let rawTemplate = settings.promptTemplate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? PromptTemplateLibrary.defaultTemplate(language: settings.interfaceLanguage)
            : settings.promptTemplate
        let markers = [
            "学术解释",
            "学术含义",
            "学术领域解释",
            "学术领域的解释",
            "学术上的解释",
            "学术角度",
            "专业解释",
            "专业含义",
            "专业领域解释",
            "专业领域的解释",
            "专业角度",
            "academic explanation",
            "academic meaning",
            "scholarly explanation",
            "domain-specific explanation",
            "domain specific explanation",
            "field-specific explanation",
            "field specific explanation",
            "specialized explanation"
        ]
        return markers.contains { marker in
            rawTemplate.localizedCaseInsensitiveContains(marker)
        }
    }

    private func renderLLMUserMessage(instructionPrompt: String, inputPayload: String) -> String {
        """
        User-configured prompt:
        \(instructionPrompt)

        Current input data:
        \(inputPayload)
        """
    }

    private func extractChatCompletionText(from data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = object["choices"] as? [[String: Any]],
              let firstChoice = choices.first,
              let message = firstChoice["message"] as? [String: Any] else {
            return nil
        }

        return message["content"] as? String
    }

    private func extractModelIDs(from data: Data) -> [String] {
        let json = try? JSONSerialization.jsonObject(with: data)
        let modelObjects: [[String: Any]]

        if let object = json as? [String: Any] {
            if let dataModels = object["data"] as? [[String: Any]] {
                modelObjects = dataModels
            } else if let models = object["models"] as? [[String: Any]] {
                modelObjects = models
            } else {
                modelObjects = []
            }
        } else if let array = json as? [[String: Any]] {
            modelObjects = array
        } else {
            modelObjects = []
        }

        let ids = modelObjects.compactMap { object -> String? in
            let rawID = object["id"] as? String
                ?? object["name"] as? String
                ?? object["model"] as? String
            let id = rawID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return id.isEmpty ? nil : id
        }

        return Array(Set(ids)).sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    private func stripJSONCodeFence(_ text: String) -> String {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") {
            trimmed = trimmed
                .replacingOccurrences(of: "^```(?:json)?\\s*", with: "", options: .regularExpression)
                .replacingOccurrences(of: "\\s*```$", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    private func renderInstructionPrompt(selection: SelectionSnapshot, settings: AppSettings) -> String {
        let targetLanguageName = SystemVoiceLanguageCatalog.promptLanguageName(
            for: settings.targetLanguage,
            interfaceLanguage: settings.interfaceLanguage
        )
        let rawTemplate = settings.promptTemplate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? PromptTemplateLibrary.defaultTemplate(language: settings.interfaceLanguage)
            : settings.promptTemplate
        let contextText = promptContextText(selection: selection, settings: settings)
        return rawTemplate
            .replacingOccurrences(of: "{{term}}", with: selection.term)
            .replacingOccurrences(of: "{{context}}", with: contextText)
            .replacingOccurrences(of: "{{sentence}}", with: contextText)
            .replacingOccurrences(of: "{{source_app}}", with: selection.sourceApp)
            .replacingOccurrences(of: "{{target_language}}", with: targetLanguageName)
            .replacingOccurrences(of: "{{domain_hint}}", with: "")
    }

    private func renderSelectionInputPayload(selection: SelectionSnapshot, settings: AppSettings) -> String {
        let targetLanguageName = SystemVoiceLanguageCatalog.promptLanguageName(
            for: settings.targetLanguage,
            interfaceLanguage: settings.interfaceLanguage
        )

        let contextText = promptContextText(selection: selection, settings: settings)
        return """
        Selected term or phrase: \(selection.term)
        Source app: \(selection.sourceApp)
        Target explanation language: \(targetLanguageName)
        Context: \(contextText)
        """
    }

    private func promptContextText(selection: SelectionSnapshot, settings: AppSettings) -> String {
        let context = selection.context.trimmingCharacters(in: .whitespacesAndNewlines)
        let term = selection.term.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !context.isEmpty,
              context.localizedCaseInsensitiveCompare(term) != .orderedSame else {
            let sourceApp = selection.sourceApp.lowercased()
            switch settings.interfaceLanguage {
            case .chinese:
                if sourceApp.contains("chrome") || sourceApp.contains("safari") {
                    return "未读取到上下文；当前浏览器没有通过 macOS Accessibility 暴露页面正文。"
                }
                if sourceApp.contains("preview") || sourceApp.contains("预览") || sourceApp.contains("pdf") || sourceApp.contains("zotero") {
                    return "未读取到上下文；当前 PDF 阅读器没有通过 macOS Accessibility 暴露选中词周围文本。"
                }
                return "未读取到上下文；当前只读取到了选中词或短句。"
            case .english:
                if sourceApp.contains("chrome") || sourceApp.contains("safari") {
                    return "Context unavailable; the current browser did not expose page text through macOS Accessibility."
                }
                if sourceApp.contains("preview") || sourceApp.contains("pdf") || sourceApp.contains("zotero") {
                    return "Context unavailable; the current PDF reader did not expose text around the selected term through macOS Accessibility."
                }
                return "Context unavailable; only the selected term or phrase was read."
            }
        }

        return context
    }

    private func extractResponseOutputText(from data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        if let outputText = object["output_text"] as? String {
            return outputText
        }

        guard let output = object["output"] as? [[String: Any]] else {
            return nil
        }

        for item in output {
            guard let content = item["content"] as? [[String: Any]] else {
                continue
            }
            for contentItem in content {
                if let text = contentItem["text"] as? String {
                    return text
                }
            }
        }

        return nil
    }

    private func providerErrorMessage(provider: String, statusCode: Int, data: Data, apiKey: String) -> String {
        var message = "HTTP \(statusCode)"
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let error = object["error"] as? [String: Any],
               let errorMessage = error["message"] as? String {
                message = errorMessage
            } else if let errorMessage = object["message"] as? String {
                message = errorMessage
            }
        } else if let raw = String(data: data, encoding: .utf8), !raw.isEmpty {
            message = String(raw.prefix(260))
        }

        return "\(provider) HTTP \(statusCode): \(redactSecrets(message, secrets: [apiKey]))"
    }

    private func redactSecrets(_ text: String, secrets: [String]) -> String {
        var redacted = text
        for secret in secrets {
            let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                redacted = redacted.replacingOccurrences(of: trimmed, with: "[redacted]")
            }
        }

        redacted = redacted.replacingOccurrences(
            of: #"(?i)authorization\s*:\s*bearer\s+[A-Za-z0-9_\-\.]+"#,
            with: "Authorization: Bearer [redacted]",
            options: .regularExpression
        )
        redacted = redacted.replacingOccurrences(
            of: #"sk-[A-Za-z0-9_\-]{8,}"#,
            with: "sk-[redacted]",
            options: .regularExpression
        )
        return redacted
    }
}

@MainActor
final class OverlayController {
    private var panel: NSPanel?
    private var ignoreDismissEventsUntil = Date.distantPast

    var isVisible: Bool {
        guard let panel else {
            return false
        }
        return panel.isVisible
    }

    func show(
        explanation: AcademicExplanation,
        opacity: Double,
        language: InterfaceLanguage = .chinese,
        showsSectionTitles: Bool = true,
        sectionOrder: [ExplanationSection] = ExplanationSection.defaultOrder
    ) {
        let view = ExplanationView(
            explanation: explanation,
            opacity: opacity,
            language: language,
            showsSectionTitles: showsSectionTitles,
            sectionOrder: sectionOrder
        )
        let hostingController = NSHostingController(rootView: view)
        let size = NSSize(width: 380, height: 280)

        let panel = panel ?? makePanel(size: size)
        panel.contentViewController = hostingController
        panel.setContentSize(size)
        positionInTopRight(panel)
        panel.orderFrontRegardless()
        self.panel = panel
        ignoreDismissEventsUntil = Date().addingTimeInterval(0.35)
    }

    func showMessage(_ title: String, body: String) {
        show(
            explanation: AcademicExplanation(
                term: title,
                pronunciationHint: "",
                meaningInContext: body,
                academicExplanation: "",
                sentenceTranslation: "",
                domain: "",
                confidence: 0
            ),
            opacity: 0.96,
            showsSectionTitles: false
        )
    }

    func dismiss() {
        panel?.orderOut(nil)
    }

    func shouldDismissForMouseDown(_ event: NSEvent) -> Bool {
        guard acceptsDismissEvent else {
            return false
        }

        guard let panel else {
            return false
        }

        let location = NSEvent.mouseLocation
        return !panel.frame.contains(location)
    }

    func shouldDismissForKeyDown(_ event: NSEvent) -> Bool {
        acceptsDismissEvent
    }

    private var acceptsDismissEvent: Bool {
        isVisible && Date() >= ignoreDismissEventsUntil
    }

    private func makePanel(size: NSSize) -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        return panel
    }

    private func positionInTopRight(_ panel: NSPanel) {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let margin: CGFloat = 22
        let frame = panel.frame
        let origin = NSPoint(
            x: visibleFrame.maxX - frame.width - margin,
            y: visibleFrame.maxY - frame.height - margin
        )
        panel.setFrameOrigin(origin)
    }
}

private enum ExplanationParagraphSegmenter {
    private static let inlineListMarkerPattern = #"\s+(?=(?:[1-9]\d{0,1}[.)、]|[一二三四五六七八九十]+[.)、]|[①②③④⑤⑥⑦⑧⑨])(?:\s|[\p{Han}A-Za-z]))"#

    static func paragraphs(from text: String) -> [String] {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(
                of: inlineListMarkerPattern,
                with: "\n",
                options: .regularExpression
            )

        return normalized
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

private struct ExplanationParagraphText: View {
    let text: String
    let font: Font

    private var paragraphs: [String] {
        ExplanationParagraphSegmenter.paragraphs(from: text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                Text(paragraph)
                    .font(font)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ExplanationSectionView: View {
    let title: String
    let text: String
    let font: Font
    let showsTitle: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if showsTitle {
                Text(title)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
            }
            ExplanationParagraphText(text: text, font: font)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ExplanationView: View {
    let explanation: AcademicExplanation
    let opacity: Double
    let language: InterfaceLanguage
    let showsSectionTitles: Bool
    var sectionOrder: [ExplanationSection] = ExplanationSection.defaultOrder

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(explanation.term)
                    .font(.system(size: 24, weight: .semibold))
                    .lineLimit(2)
                Spacer()
                if !explanation.domain.isEmpty {
                    Text(explanation.domain)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if !explanation.pronunciationHint.isEmpty {
                Text(explanation.pronunciationHint)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(sectionOrder, id: \.self) { section in
                        sectionView(for: section)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .textSelection(.enabled)
        }
        .padding(18)
        .frame(width: 380, height: 280, alignment: .topLeading)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(.white.opacity(0.22), lineWidth: 1)
        )
        .opacity(opacity)
    }

    @ViewBuilder
    private func sectionView(for section: ExplanationSection) -> some View {
        switch section {
        case .translation:
            if !explanation.sentenceTranslation.isEmpty {
                ExplanationSectionView(
                    title: sectionTitle("translation"),
                    text: explanation.sentenceTranslation,
                    font: .system(size: 15, weight: .medium),
                    showsTitle: showsSectionTitles
                )
            }
        case .context:
            if !explanation.meaningInContext.isEmpty {
                ExplanationSectionView(
                    title: sectionTitle("context"),
                    text: explanation.meaningInContext,
                    font: .system(size: 14, weight: .regular),
                    showsTitle: showsSectionTitles
                )
            }
        case .wordFormation:
            if let wordFormation = explanation.wordFormation,
               !wordFormation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ExplanationSectionView(
                    title: sectionTitle("wordFormation"),
                    text: wordFormation,
                    font: .system(size: 13),
                    showsTitle: showsSectionTitles
                )
            }
        case .academic:
            if !explanation.academicExplanation.isEmpty {
                ExplanationSectionView(
                    title: sectionTitle("academic"),
                    text: explanation.academicExplanation,
                    font: .system(size: 13),
                    showsTitle: showsSectionTitles
                )
                .foregroundStyle(.secondary)
            }
        }
    }

    private func sectionTitle(_ key: String) -> String {
        switch (language, key) {
        case (.chinese, "translation"):
            return "翻译"
        case (.chinese, "context"):
            return "结合上下文解释"
        case (.chinese, "academic"):
            return "学术解释"
        case (.chinese, "wordFormation"):
            return "词根拆解"
        case (.english, "translation"):
            return "Translation"
        case (.english, "context"):
            return "Contextual Meaning"
        case (.english, "academic"):
            return "Academic Explanation"
        case (.english, "wordFormation"):
            return "Word Formation"
        default:
            return key
        }
    }
}

@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private let settings: AppSettings
    private var cancellables: Set<AnyCancellable> = []

    init(settings: AppSettings) {
        self.settings = settings
        settings.$interfaceLanguageRawValue
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.window?.title = settings.localized("appTitle")
            }
            .store(in: &cancellables)
    }

    func show() {
        if let window {
            if !window.isVisible {
                window.contentViewController = NSHostingController(rootView: SettingsView(settings: settings))
            }
            window.title = settings.localized("appTitle")
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let view = SettingsView(settings: settings)
        let controller = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: controller)
        window.title = settings.localized("appTitle")
        window.setContentSize(NSSize(width: 720, height: 640))
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = window
    }
}

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @State private var draft: SettingsDraft
    @State private var didSave = false
    @State private var selectedPromptPresetID = PromptTemplateLibrary.academicID
    @State private var voiceLanguageOptions: [VoiceLanguageOption]
    @State private var promptInsertionToken: String?
    @State private var availableModels: [String]
    @State private var isFetchingModels = false
    @State private var modelFetchMessage = ""
    @State private var modelFetchTask: Task<Void, Never>?
    private let labelWidth: CGFloat = 148

    init(settings: AppSettings) {
        self.settings = settings
        let initialDraft = SettingsDraft(settings: settings)
        _draft = State(initialValue: initialDraft)
        _voiceLanguageOptions = State(initialValue: SystemVoiceLanguageCatalog.options(
            interfaceLanguage: settings.interfaceLanguage,
            including: [initialDraft.voiceLanguage, initialDraft.targetLanguage]
        ))
        _availableModels = State(initialValue: [])
    }

    private var language: InterfaceLanguage {
        settings.interfaceLanguage
    }

    private func text(_ key: String) -> String {
        L10n.text(key, language: language)
    }

    private var promptPresets: [PromptTemplateLibrary.Preset] {
        PromptTemplateLibrary.presets(language: language)
    }

    private var promptVariableButtons: [PromptVariableButton] {
        switch language {
        case .chinese:
            return [
                PromptVariableButton(label: "选中词", token: "{{term}}"),
                PromptVariableButton(label: "上下文", token: "{{context}}"),
                PromptVariableButton(label: "来源", token: "{{source_app}}"),
                PromptVariableButton(label: "解释语言", token: "{{target_language}}")
            ]
        case .english:
            return [
                PromptVariableButton(label: "Term", token: "{{term}}"),
                PromptVariableButton(label: "Context", token: "{{context}}"),
                PromptVariableButton(label: "Source", token: "{{source_app}}"),
                PromptVariableButton(label: "Language", token: "{{target_language}}")
            ]
        }
    }

    private func draftBinding<Value>(_ keyPath: WritableKeyPath<SettingsDraft, Value>) -> Binding<Value> {
        Binding(
            get: {
                draft[keyPath: keyPath]
            },
            set: { newValue in
                draft[keyPath: keyPath] = newValue
                markDirty()
            }
        )
    }

    private var providerBinding: Binding<String> {
        Binding(
            get: {
                draft.llmProviderRawValue
            },
            set: { newValue in
                guard newValue != draft.llmProviderRawValue else {
                    return
                }
                draft.llmProviderRawValue = newValue
                let provider = LLMProvider(rawValue: newValue) ?? .deepSeek
                draft.apiKey = settings.storedAPIKey(for: provider)
                draft.model = draft.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? ""
                    : settings.storedModel(for: provider)
                resetModelFetchState(clearModel: false)
                markDirty()
            }
        )
    }

    private var apiKeyBinding: Binding<String> {
        Binding(
            get: {
                draft.apiKey
            },
            set: { newValue in
                guard newValue != draft.apiKey else {
                    return
                }
                draft.apiKey = newValue
                resetModelFetchState(clearModel: true)
                markDirty()
            }
        )
    }

    private func markDirty() {
        if didSave {
            didSave = false
        }
    }

    private func refreshVoiceLanguageOptions() {
        voiceLanguageOptions = SystemVoiceLanguageCatalog.options(
            interfaceLanguage: language,
            including: [draft.voiceLanguage, draft.targetLanguage]
        )
    }

    private func resetModelFetchState(clearModel: Bool) {
        modelFetchTask?.cancel()
        modelFetchTask = nil
        isFetchingModels = false
        modelFetchMessage = ""
        availableModels = []
        if clearModel {
            draft.model = ""
        }
    }

    private func setPromptTemplate(_ value: String) {
        draft.promptTemplate = value
        markDirty()
    }

    private func applySelectedPromptPreset() {
        guard let preset = promptPresets.first(where: { $0.id == selectedPromptPresetID }) else {
            return
        }
        setPromptTemplate(preset.template)
    }

    private func insertPromptVariable(_ token: String) {
        promptInsertionToken = token
        markDirty()
    }

    private func saveDraft() {
        NSApp.keyWindow?.makeFirstResponder(nil)
        if draft.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let firstModel = availableModels.first {
            draft.model = firstModel
        }
        settings.apply(draft)
        refreshVoiceLanguageOptions()
        didSave = true
    }

    private func fetchAvailableModels() {
        let apiKey = draft.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else {
            modelFetchMessage = text("modelLoadMissingKey")
            return
        }

        let provider = draft.llmProvider
        modelFetchTask?.cancel()
        isFetchingModels = true
        modelFetchMessage = text("loadingModels")
        availableModels = []

        modelFetchTask = Task { @MainActor in
            do {
                let models = try await ExplanationService().fetchModels(provider: provider, apiKey: apiKey)
                guard !Task.isCancelled else {
                    return
                }
                availableModels = models
                if let firstModel = models.first {
                    draft.model = firstModel
                    markDirty()
                }
                modelFetchMessage = provider == .kimiCode
                    ? text("kimiCodeModelLoadSuccess")
                    : String(format: text("modelLoadSuccess"), "\(models.count)")
            } catch {
                guard !Task.isCancelled else {
                    return
                }
                modelFetchMessage = String(
                    format: text("modelLoadFailure"),
                    redactSecret(in: error.localizedDescription, secret: apiKey)
                )
            }
            isFetchingModels = false
        }
    }

    private func redactSecret(in text: String, secret: String) -> String {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return text
        }

        return text
            .replacingOccurrences(of: trimmed, with: "[redacted]")
            .replacingOccurrences(
                of: #"sk-[A-Za-z0-9_\-]{8,}"#,
                with: "sk-[redacted]",
                options: .regularExpression
            )
    }

    @ViewBuilder
    private func settingsSection<Content: View>(_ titleKey: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text(titleKey))
                .font(.headline)
            content()
        }
    }

    @ViewBuilder
    private func settingRow<Content: View>(
        _ titleKey: String,
        alignment: VerticalAlignment = .firstTextBaseline,
        @ViewBuilder content: () -> Content
    ) -> some View {
        settingRowLabel(text(titleKey), alignment: alignment, content: content)
    }

    @ViewBuilder
    private func settingRowLabel<Content: View>(
        _ label: String,
        alignment: VerticalAlignment = .firstTextBaseline,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: alignment, spacing: 14) {
            Text(label)
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(width: labelWidth, alignment: .trailing)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func fieldColumn<Content: View>(_ titleKey: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text(titleKey))
                .font(.caption)
                .foregroundStyle(.secondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    settingsSection("languageSettings") {
                        settingRow("interfaceLanguage") {
                            Picker("", selection: draftBinding(\.interfaceLanguageRawValue)) {
                                ForEach(InterfaceLanguage.allCases) { option in
                                    Text(option.displayName).tag(option.rawValue)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 180, alignment: .leading)
                        }

                        settingRowLabel("") {
                            HStack(alignment: .top, spacing: 16) {
                                fieldColumn("voiceLanguage") {
                                    Picker("", selection: draftBinding(\.voiceLanguage)) {
                                        ForEach(voiceLanguageOptions) { option in
                                            Text(option.displayName).tag(option.code)
                                        }
                                    }
                                    .labelsHidden()
                                }

                                fieldColumn("targetLanguage") {
                                    Picker("", selection: draftBinding(\.targetLanguage)) {
                                        ForEach(voiceLanguageOptions) { option in
                                            Text(option.displayName).tag(option.code)
                                        }
                                    }
                                    .labelsHidden()
                                }
                            }
                        }
                    }
                    Divider()

                    settingsSection("modelSettings") {
                        settingRow("provider") {
                            Picker("", selection: providerBinding) {
                                ForEach(LLMProvider.allCases) { provider in
                                    Text(provider.displayName).tag(provider.rawValue)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 180, alignment: .leading)
                        }

                        settingRowLabel("") {
                            Text(text("providerHelp"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        settingRow("apiKey") {
                            HStack(spacing: 8) {
                                SecureField("", text: apiKeyBinding)
                                    .textFieldStyle(.roundedBorder)
                                Button(text("paste")) {
                                    if let pasted = NSPasteboard.general.string(forType: .string) {
                                        draft.apiKey = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
                                        resetModelFetchState(clearModel: true)
                                        markDirty()
                                    }
                                }
                                Button(text("clear")) {
                                    draft.apiKey = ""
                                    resetModelFetchState(clearModel: true)
                                    markDirty()
                                }
                            }
                        }

                        settingRow("model") {
                            HStack(spacing: 8) {
                                if availableModels.isEmpty {
                                    TextField("", text: draftBinding(\.model))
                                        .textFieldStyle(.roundedBorder)
                                        .frame(maxWidth: 340)
                                } else {
                                    Picker("", selection: draftBinding(\.model)) {
                                        ForEach(availableModels, id: \.self) { model in
                                            Text(model).tag(model)
                                        }
                                    }
                                    .labelsHidden()
                                    .frame(maxWidth: 340, alignment: .leading)
                                }
                                Button(isFetchingModels ? text("loadingModels") : text("loadModels")) {
                                    fetchAvailableModels()
                                }
                                .disabled(isFetchingModels)
                            }
                        }

                        if !modelFetchMessage.isEmpty {
                            settingRowLabel("") {
                                Text(modelFetchMessage)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        if draft.llmProvider == .kimiCode {
                            settingRowLabel("") {
                                Text(text("kimiCodeModelNote"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        settingRowLabel("") {
                            Text(text("deepSeekNote"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        settingRow("promptSection", alignment: .top) {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 8) {
                                    Picker(text("promptPreset"), selection: $selectedPromptPresetID) {
                                        ForEach(promptPresets) { preset in
                                            Text(preset.title).tag(preset.id)
                                        }
                                    }
                                    .labelsHidden()
                                    .frame(width: 170, alignment: .leading)

                                    Button(text("usePreset")) {
                                        applySelectedPromptPreset()
                                    }

                                    Button(text("resetPrompt")) {
                                        setPromptTemplate(PromptTemplateLibrary.defaultTemplate(language: language))
                                    }
                                }

                                Text(text("promptHelp"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)

                                PromptTextEditor(
                                    text: draftBinding(\.promptTemplate),
                                    insertionToken: $promptInsertionToken
                                )
                                    .frame(height: 170)
                                    .background(Color(nsColor: .textBackgroundColor))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6)
                                            .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
                                    )

                                HStack(spacing: 8) {
                                    Text(text("insertVariable"))
                                        .font(.caption)
                                    .foregroundStyle(.secondary)
                                    ForEach(promptVariableButtons) { item in
                                        Button(item.label) {
                                            insertPromptVariable(item.token)
                                        }
                                        .controlSize(.small)
                                    }
                                }

                            }
                        }
                    }
                    Divider()

                    settingsSection("interfaceSettings") {
                        settingRow("speechRate") {
                            Slider(value: draftBinding(\.speechRate), in: 0.25...0.65)
                                .frame(maxWidth: 340)
                        }

                        settingRow("readingSection", alignment: .top) {
                            VStack(alignment: .leading, spacing: 8) {
                                Toggle(text("optionClickSpeak"), isOn: draftBinding(\.enableOptionClickSpeak))
                                Toggle(text("optionSelectionExplain"), isOn: draftBinding(\.enableOptionSelectionExplain))
                            }
                        }

                        settingRowLabel(String(format: text("contextRadius"), "\(draft.contextRadius)")) {
                            Stepper("", value: draftBinding(\.contextRadius), in: 80...1200, step: 40)
                                .labelsHidden()
                        }

                        settingRowLabel(String(format: text("panelOpacity"), "\(Int(draft.overlayOpacity * 100))")) {
                            Slider(value: draftBinding(\.overlayOpacity), in: 0.45...1.0)
                                .frame(maxWidth: 340)
                        }

                        settingRowLabel("") {
                            Text(text("panelBehavior"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(22)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            Divider()
            HStack {
                Spacer()
                if didSave {
                    Text(text("settingsSavedTitle"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button(text("discardChanges")) {
                    NSApp.keyWindow?.makeFirstResponder(nil)
                    draft = SettingsDraft(settings: settings)
                    refreshVoiceLanguageOptions()
                    didSave = false
                }
                Button(text("saveSettings")) {
                    saveDraft()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
        }
        .frame(width: 720, height: 640)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private enum HotKeyAction: UInt32 {
        case speakSelection = 1
        case explainSelection = 2
        case repeatSpeech = 3
    }

    private enum KeyCode {
        static let s: UInt32 = 1
        static let e: UInt32 = 14
        static let r: UInt32 = 15
    }

    private let settings = AppSettings()
    private let selectionReader = SelectionReader()
    private let speechService = SpeechService()
    private let explanationService = ExplanationService()
    private let overlayController = OverlayController()
    private var settingsController: SettingsWindowController?
    private var statusItem: NSStatusItem?
    private var monitors: [Any] = []
    private var carbonHotKeys: [EventHotKeyRef] = []
    private var carbonHotKeyHandler: EventHandlerRef?
    private var cancellables: Set<AnyCancellable> = []
    private let hotKeySignature: OSType = 0x41524452 // ARDR
    private var optionMouseSelectionPending = false
    private var optionMouseSelectionStartedAt = Date.distantPast
    private var optionMouseSelectionStartLocation = NSPoint.zero
    private var activeSelectionTask: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        settingsController = SettingsWindowController(settings: settings)
        setupURLSchemeHandler()
        setupStatusItem()
        setupSettingsObservation()
        setupCarbonHotKeys()
        setupGlobalMonitors()

        if !selectionReader.isTrustedForAccessibility(prompt: false) {
            overlayController.showMessage(
                settings.localized("accessibilityTitle"),
                body: settings.localized("accessibilityBody")
            )
            _ = selectionReader.isTrustedForAccessibility(prompt: true)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        for monitor in monitors {
            NSEvent.removeMonitor(monitor)
        }

        for hotKey in carbonHotKeys {
            UnregisterEventHotKey(hotKey)
        }

        if let carbonHotKeyHandler {
            RemoveEventHandler(carbonHotKeyHandler)
        }

        activeSelectionTask?.cancel()
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item
        updateStatusItem()
    }

    private func updateStatusItem() {
        guard let item = statusItem else {
            return
        }

        item.button?.title = settings.localized("statusTitle")
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "\(settings.localized("speakSelection"))    Option-S", action: #selector(speakSelectionMenu), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "\(settings.localized("explainSelection"))    Option-E", action: #selector(explainSelectionMenu), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "\(settings.localized("repeatSpeech"))    Option-R", action: #selector(repeatSpeechMenu), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: settings.localized("settings"), action: #selector(showSettings), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: settings.localized("requestPermission"), action: #selector(requestPermission), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: settings.localized("quit"), action: #selector(quit), keyEquivalent: "q"))

        item.menu = menu
    }

    private func setupSettingsObservation() {
        settings.$interfaceLanguageRawValue
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.updateStatusItem()
                }
            }
            .store(in: &cancellables)
    }

    private func setupURLSchemeHandler() {
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleURLEvent(_:withReplyEvent:)),
            forEventClass: AEEventClass(kInternetEventClass),
            andEventID: AEEventID(kAEGetURL)
        )
    }

    private func setupCarbonHotKeys() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event, let userData else {
                    return noErr
                }

                var hotKeyID = EventHotKeyID()
                let parameterStatus = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )

                guard parameterStatus == noErr else {
                    return parameterStatus
                }

                let delegate = Unmanaged<AppDelegate>.fromOpaque(userData).takeUnretainedValue()
                Task { @MainActor in
                    delegate.handleHotKey(id: hotKeyID.id)
                }

                return noErr
            },
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &carbonHotKeyHandler
        )

        guard installStatus == noErr else {
            overlayController.showMessage(settings.localized("hotKeyFailure"), body: settings.localized("hotKeyHandlerFailure"))
            return
        }

        registerHotKey(keyCode: KeyCode.s, action: .speakSelection, label: "Option-S")
        registerHotKey(keyCode: KeyCode.e, action: .explainSelection, label: "Option-E")
        registerHotKey(keyCode: KeyCode.r, action: .repeatSpeech, label: "Option-R")
    }

    private func registerHotKey(keyCode: UInt32, action: HotKeyAction, label: String) {
        var hotKeyRef: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: hotKeySignature, id: action.rawValue)
        let status = RegisterEventHotKey(
            keyCode,
            UInt32(optionKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )

        if status == noErr, let hotKeyRef {
            carbonHotKeys.append(hotKeyRef)
        } else {
            let message = String(format: settings.localized("hotKeyRegisterFailure"), label, "\(status)")
            overlayController.showMessage(settings.localized("hotKeyFailure"), body: message)
        }
    }

    private func setupGlobalMonitors() {
        let mouseMask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseUp, .rightMouseDown, .otherMouseDown]
        if let globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: mouseMask, handler: { [weak self] event in
            Task { @MainActor in
                self?.handleMouseEvent(event)
            }
        }) {
            monitors.append(globalMouseMonitor)
        }

        if let localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: mouseMask, handler: { [weak self] event in
            self?.handleMouseEvent(event)
            return event
        }) {
            monitors.append(localMouseMonitor)
        }

        if let globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            Task { @MainActor in
                self?.handleKeyDown(event)
            }
        }) {
            monitors.append(globalKeyMonitor)
        }

        if let localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            self?.handleKeyDown(event)
            return event
        }) {
            monitors.append(localKeyMonitor)
        }
    }

    private func handleHotKey(id: UInt32) {
        switch HotKeyAction(rawValue: id) {
        case .speakSelection:
            speakSelection()
        case .explainSelection:
            explainSelection()
        case .repeatSpeech:
            speechService.repeatLast(language: settings.voiceLanguage, rate: settings.speechRate)
        case .none:
            break
        }
    }

    private func handleMouseEvent(_ event: NSEvent) {
        if event.type != .leftMouseUp, overlayController.shouldDismissForMouseDown(event) {
            overlayController.dismiss()
        }

        switch event.type {
        case .leftMouseDown:
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            optionMouseSelectionPending = flags.contains(.option)
                && (settings.enableOptionSelectionExplain || settings.enableOptionClickSpeak)
            optionMouseSelectionStartedAt = Date()
            optionMouseSelectionStartLocation = NSEvent.mouseLocation
        case .leftMouseUp:
            guard optionMouseSelectionPending else {
                return
            }
            optionMouseSelectionPending = false
            let elapsed = Date().timeIntervalSince(optionMouseSelectionStartedAt)
            guard elapsed < 6 else {
                return
            }
            let pointerTravel = distance(from: optionMouseSelectionStartLocation, to: NSEvent.mouseLocation)
            let looksLikeSelectionGesture = elapsed > 0.22 || pointerTravel > 6

            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                if settings.enableOptionSelectionExplain,
                   (!settings.enableOptionClickSpeak || looksLikeSelectionGesture) {
                    explainSelection(waitForOptionRelease: false)
                } else if settings.enableOptionClickSpeak {
                    speakSelection(waitForOptionRelease: false)
                }
            }
        default:
            break
        }
    }

    private func distance(from start: NSPoint, to end: NSPoint) -> CGFloat {
        hypot(end.x - start.x, end.y - start.y)
    }

    private func handleKeyDown(_ event: NSEvent) {
        if overlayController.shouldDismissForKeyDown(event) {
            overlayController.dismiss()
        }
    }

    @objc private func speakSelectionMenu() {
        speakSelection()
    }

    @objc private func explainSelectionMenu() {
        explainSelection()
    }

    @objc private func repeatSpeechMenu() {
        speechService.repeatLast(language: settings.voiceLanguage, rate: settings.speechRate)
    }

    @objc private func showSettings() {
        settingsController?.show()
    }

    @objc private func requestPermission() {
        _ = selectionReader.isTrustedForAccessibility(prompt: true)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    @objc private func handleURLEvent(_ event: NSAppleEventDescriptor, withReplyEvent replyEvent: NSAppleEventDescriptor) {
        guard let urlString = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: urlString) else {
            return
        }

        let action = url.host?.isEmpty == false ? url.host : url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        switch action {
        case "speak-selection":
            speakSelection()
        case "explain-selection":
            explainSelection()
        case "repeat-speech":
            speechService.repeatLast(language: settings.voiceLanguage, rate: settings.speechRate)
        default:
            overlayController.showMessage(settings.localized("unknownAction"), body: urlString)
        }
    }

    private func runSelectionTask(_ operation: @escaping @MainActor () async -> Void) {
        activeSelectionTask?.cancel()
        activeSelectionTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(20))
            guard !Task.isCancelled else {
                return
            }
            await operation()
        }
    }

    private func speakSelection(waitForOptionRelease: Bool = true) {
        guard selectionReader.isTrustedForAccessibility(prompt: true) else {
            overlayController.showMessage(settings.localized("missingPermissionTitle"), body: settings.localized("missingPermissionBody"))
            return
        }

        runSelectionTask { [self] in
            guard let selection = await self.selectionReader.readSelection(
                contextRadius: self.settings.contextRadius,
                waitForOptionRelease: waitForOptionRelease
            ) else {
                guard !Task.isCancelled else {
                    return
                }
                self.overlayController.showMessage(self.settings.localized("missingSelectionTitle"), body: self.settings.localized("missingSelectionBody"))
                return
            }
            guard !Task.isCancelled else {
                return
            }

            self.speechService.speak(selection.term, language: self.settings.voiceLanguage, rate: self.settings.speechRate)
        }
    }

    private func explainSelection(waitForOptionRelease: Bool = true) {
        guard selectionReader.isTrustedForAccessibility(prompt: true) else {
            overlayController.showMessage(settings.localized("missingPermissionTitle"), body: settings.localized("missingPermissionBody"))
            return
        }

        runSelectionTask { [self] in
            guard let selection = await self.selectionReader.readSelection(
                contextRadius: self.settings.contextRadius,
                waitForOptionRelease: waitForOptionRelease
            ) else {
                guard !Task.isCancelled else {
                    return
                }
                self.overlayController.showMessage(self.settings.localized("missingSelectionTitle"), body: self.settings.localized("missingSelectionBody"))
                return
            }
            guard !Task.isCancelled else {
                return
            }

            self.speechService.speak(selection.term, language: self.settings.voiceLanguage, rate: self.settings.speechRate)
            self.overlayController.showMessage(selection.term, body: self.settings.localized("generating"))

            let explanation = await self.explanationService.explain(selection: selection, settings: self.settings)
            guard !Task.isCancelled else {
                return
            }
            self.overlayController.show(
                explanation: explanation,
                opacity: self.settings.overlayOpacity,
                language: self.settings.interfaceLanguage,
                sectionOrder: self.settings.explanationSectionOrder
            )
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
