import Foundation

// MARK: - 引擎类型

enum EngineKind: String, Codable {
    case openAICompatible
    case gemini
}

// MARK: - 引擎配置（数据来自 SHELLX 11.3 二进制提取）

struct Provider: Identifiable, Hashable {
    let id: String
    let name: String
    let baseURL: String
    let kind: EngineKind
    let defaultModels: [String]
    let keyURL: String
    let hint: String
    let isCustom: Bool

    init(id: String, name: String, baseURL: String, kind: EngineKind = .openAICompatible,
         defaultModels: [String], keyURL: String, hint: String, isCustom: Bool = false) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.kind = kind
        self.defaultModels = defaultModels
        self.keyURL = keyURL
        self.hint = hint
        self.isCustom = isCustom
    }
}

extension Provider {
    static let custom = Provider(
        id: "custom",
        name: "自定义",
        baseURL: "",
        kind: .openAICompatible,
        defaultModels: [],
        keyURL: "",
        hint: "填 Base URL（如 https://xxx/v1）或完整的 …/chat/completions",
        isCustom: true
    )

    static let builtins: [Provider] = [
        Provider(id: "deepseek", name: "DeepSeek",
                 baseURL: "https://api.deepseek.com",
                 defaultModels: ["deepseek-v4-flash-vision-exp"],
                 keyURL: "https://platform.deepseek.com/api_keys",
                 hint: "国内直连，建议先用它跑通链路"),

        Provider(id: "qwen", name: "通义千问",
                 baseURL: "https://dashscope.aliyuncs.com/compatible-mode/v1",
                 defaultModels: ["qwen3.8-flash", "qwen3-vl-flash"],
                 keyURL: "https://bailian.console.aliyun.com/?tab=model#/api-key",
                 hint: "百炼 compatible-mode，VL 模型支持图片"),

        Provider(id: "zhipu", name: "智谱",
                 baseURL: "https://open.bigmodel.cn/api/paas/v4",
                 defaultModels: ["glm-4.6v-flash"],
                 keyURL: "https://open.bigmodel.cn/usercenter/apikeys",
                 hint: "glm 系列视觉模型"),

        Provider(id: "ark", name: "豆包",
                 baseURL: "https://ark.cn-beijing.volces.com/api/v3",
                 defaultModels: [],
                 keyURL: "https://console.volcengine.com/ark/region:cn-beijing/apiKey",
                 hint: "方舟要先去控制台「开通管理」开通模型；模型名填已开通的对话/视觉模型 ID，或推理接入点 ID（ep-…）"),

        Provider(id: "gemini", name: "Gemini",
                 baseURL: "https://generativelanguage.googleapis.com/v1beta",
                 kind: .gemini,
                 defaultModels: ["gemini-3.6-flash", "gemini-3.5-flash"],
                 keyURL: "https://aistudio.google.com/apikey",
                 hint: "需要能访问 generativelanguage.googleapis.com"),

        Provider(id: "openai", name: "OpenAI",
                 baseURL: "https://api.openai.com/v1",
                 defaultModels: ["gpt-5.6-luna", "gpt-4.1-mini"],
                 keyURL: "https://platform.openai.com/api-keys",
                 hint: "需要国际网络"),

        Provider(id: "siliconflow", name: "硅基流动",
                 baseURL: "https://api.siliconflow.cn/v1",
                 defaultModels: ["deepseek-ai/DeepSeek-V4-Flash", "Qwen/Qwen3-VL-32B-Instruct"],
                 keyURL: "https://cloud.siliconflow.cn/account/ak",
                 hint: "模型列表走 /v1/models?sub_type=chat")
    ]

    static var all: [Provider] { builtins + [custom] }

    static func by(_ id: String) -> Provider {
        all.first(where: { $0.id == id }) ?? builtins[0]
    }
}

// MARK: - 消息

struct ChatMessage: Identifiable, Equatable {
    enum Role: String {
        case user
        case assistant
    }

    var id = UUID()
    var role: Role
    var text: String
    var thinking: String = ""
    var image: Data? = nil
    var failed: Bool = false
}

// MARK: - 人设

struct Persona: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var prompt: String
    var builtin: Bool = false
}

// MARK: - 内置人设与提示词（原文来自 SHELLX）

enum Defaults {
    static let personas: [Persona] = [
        Persona(name: "AI 问答助手",
                prompt: "你是AI问答助手。请用简洁中文直接回答用户问题。先给结论，再补必要细节。不要编造事实。",
                builtin: true),
        Persona(name: "截图分析助手",
                prompt: "你是截图分析助手。请根据用户发来的截图与问题，用简洁中文回答。先给结论，再补关键细节。不要编造截图中不存在的内容。",
                builtin: true),
        Persona(name: "文字助手",
                prompt: "你是文字助手。请根据用户发来的文字，用简洁中文回答。先给结论，再补关键细节。不要编造原文中不存在的内容。",
                builtin: true),
        Persona(name: "Sileo 翻译助手",
                prompt: "你是Sileo翻译助手。把用户发来的插件介绍翻译成简洁通顺的中文。保留专有名词、版本号和包名。不要添加原文没有的功能说明。直接给出译文。",
                builtin: true)
    ]

    /// 联网检索注入模板，与 SHELLX 原文一致
    static let searchTemplate = """
    【检索资料】
    %@

    用提问的语言直接回答。系统人设的身份、语气和称呼都不变。
    有检索资料时，事实以资料为准，不要说自己查不到或没有联网；资料没写的不要编造。
    不要向用户说明资料、搜索或网页。没问时间就不要提今天日期。不要编造链接。
    """
}
