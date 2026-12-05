import Foundation
import Combine

final class SettingsStore: ObservableObject {
    /// 默认存储域。注入版 dylib 会在启动时改成独立 suite，避免污染宿主 App 的偏好设置。
    static var defaultsProvider: () -> UserDefaults = { UserDefaults.standard }

    static let shared = SettingsStore()

    private let ud: UserDefaults
    private let personasKey = "personas.v1"

    @Published var providerID: String {
        didSet { ud.set(providerID, forKey: "providerID") }
    }
    @Published var keys: [String: String] {
        didSet { ud.set(keys, forKey: "keys") }
    }
    @Published var models: [String: String] {
        didSet { ud.set(models, forKey: "models") }
    }
    @Published var customBase: String {
        didSet { ud.set(customBase, forKey: "customBase") }
    }
    @Published var personas: [Persona] {
        didSet { persistPersonas() }
    }
    @Published var activePersona: UUID? {
        didSet { ud.set(activePersona?.uuidString, forKey: "activePersona") }
    }
    @Published var useSearch: Bool {
        didSet { ud.set(useSearch, forKey: "useSearch") }
    }

    // MARK: - 派生属性

    var provider: Provider {
        if providerID == "custom" { return .custom }
        return Provider.builtins.first(where: { $0.id == providerID }) ?? Provider.builtins[0]
    }

    var apiKey: String { keys[providerID] ?? "" }

    var baseURL: String {
        if providerID == "custom" {
            return customBase.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return provider.baseURL
    }

    var model: String {
        let saved = models[providerID] ?? ""
        if !saved.isEmpty { return saved }
        return provider.defaultModels.first ?? ""
    }

    var currentPersona: Persona {
        if let id = activePersona, let p = personas.first(where: { $0.id == id }) { return p }
        return personas.first ?? Defaults.personas[0]
    }

    // MARK: - 初始化

    init() {
        ud = SettingsStore.defaultsProvider()
        providerID = ud.string(forKey: "providerID") ?? "deepseek"
        keys = SettingsStore.stringDictionary(ud.dictionary(forKey: "keys"))
        models = SettingsStore.stringDictionary(ud.dictionary(forKey: "models"))
        customBase = ud.string(forKey: "customBase") ?? ""
        useSearch = ud.bool(forKey: "useSearch")

        if let data = ud.data(forKey: "personas.v1"),
           let list = try? JSONDecoder().decode([Persona].self, from: data),
           !list.isEmpty {
            personas = list
        } else {
            personas = Defaults.personas
        }

        if let s = ud.string(forKey: "activePersona"), let uuid = UUID(uuidString: s) {
            activePersona = uuid
        } else {
            activePersona = nil
        }
    }

    // MARK: - 写入

    private func persistPersonas() {
        if let data = try? JSONEncoder().encode(personas) {
            ud.set(data, forKey: personasKey)
        }
    }

    private static func stringDictionary(_ raw: [String: Any]?) -> [String: String] {
        guard let raw = raw else { return [:] }
        var result: [String: String] = [:]
        for (key, value) in raw {
            if let text = value as? String { result[key] = text }
        }
        return result
    }

    func setKey(_ value: String) {
        var d = keys
        d[providerID] = value
        keys = d
    }

    func setModel(_ value: String) {
        var d = models
        d[providerID] = value
        models = d
    }

    func addPersona(_ p: Persona) {
        guard personas.count < 30 else { return }
        var list = personas
        list.append(p)
        personas = list
    }

    func deletePersonas(at offsets: IndexSet) {
        let blocked = offsets.contains { personas[$0].builtin }
        guard !blocked else { return }
        let kept = personas.enumerated()
            .filter { !offsets.contains($0.offset) }
            .map { $0.element }
        personas = kept
    }
}
