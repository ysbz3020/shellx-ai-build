import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: SettingsStore
    @Environment(\.dismiss) private var dismiss

    @State private var fetching = false
    @State private var fetchedModels: [String] = []
    @State private var banner: String?

    private var keyBinding: Binding<String> {
        Binding(
            get: { store.keys[store.providerID] ?? "" },
            set: { store.setKey($0) }
        )
    }

    private var modelBinding: Binding<String> {
        Binding(
            get: { store.models[store.providerID] ?? "" },
            set: { store.setModel($0) }
        )
    }

    private var baseBinding: Binding<String> {
        Binding(
            get: { store.customBase },
            set: { store.customBase = $0 }
        )
    }

    var body: some View {
        NavigationView {
            Form {
                providerSection
                keySection
                modelSection
                personaSection
                aboutSection
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .alert(isPresented: Binding(
                get: { banner != nil },
                set: { if !$0 { banner = nil } }
            )) {
                Alert(title: Text("模型抓取"),
                      message: Text(banner ?? ""),
                      dismissButton: .default(Text("好")))
            }
        }
    }

    // MARK: - 引擎

    private var providerSection: some View {
        Section(header: Text("AI 引擎"), footer: Text(store.provider.hint)) {
            Picker("品牌", selection: $store.providerID) {
                ForEach(Provider.all) { provider in
                    Text(provider.name).tag(provider.id)
                }
            }
            if store.provider.isCustom {
                TextField("Base URL（https://xxx/v1）", text: baseBinding)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .keyboardType(.URL)
            }
        }
    }

    // MARK: - 密钥

    private var keySection: some View {
        Section(
            header: Text("密钥"),
            footer: Text("密钥只保存在本机 UserDefaults 里，不会上传到任何第三方服务器；请求直接发往所选厂商。")
        ) {
            SecureField("API Key", text: keyBinding)
                .autocapitalization(.none)
                .disableAutocorrection(true)

            if !store.provider.keyURL.isEmpty,
               let url = URL(string: store.provider.keyURL) {
                Link(destination: url) {
                    Label("去获取 API Key", systemImage: "safari")
                }
            }
        }
    }

    // MARK: - 模型

    private var modelSection: some View {
        Section(
            header: Text("模型"),
            footer: Text(store.provider.id == "ark"
                         ? "方舟的模型必须先在「开通管理」开通，未开通的会报 404。也可以直接填接入点 ID（ep-…）。"
                         : "默认模型来自 SHELLX 11.3，可能已过期。点「抓取模型」会按当前密钥请求该厂商的 /models 接口。")
        ) {
            if fetchedModels.isEmpty {
                TextField("模型 ID", text: modelBinding)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
            } else {
                Picker("模型", selection: modelBinding) {
                    ForEach(fetchedModels, id: \.self) { id in
                        Text(id).tag(id)
                    }
                }
            }

            Button {
                fetchModels()
            } label: {
                HStack {
                    if fetching { ProgressView().scaleEffect(0.8) }
                    Text(fetching ? "正在抓取…" : "抓取模型")
                }
            }
            .disabled(fetching)

            if !store.provider.defaultModels.isEmpty {
                HStack {
                    Text("内置默认")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Text(store.provider.defaultModels.joined(separator: "、"))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.trailing)
                }
            }

            if store.provider.id == "ark",
               let url = URL(string: "https://console.volcengine.com/ark/region:ark+cn-beijing/openManagement?LLM=%7B%7D") {
                Link(destination: url) {
                    Label("去「开通管理」开通模型", systemImage: "checkmark.seal")
                }
            }
        }
    }

    // MARK: - 人设

    private var personaSection: some View {
        Section(header: Text("人设"), footer: Text("人设就是发给模型的系统提示词，最多保存 30 条。")) {
            NavigationLink(destination: PersonaListView().environmentObject(store)) {
                HStack {
                    Text("当前人设")
                    Spacer()
                    Text(store.currentPersona.name)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    // MARK: - 说明

    private var aboutSection: some View {
        Section(header: Text("关于")) {
            HStack {
                Text("版本")
                Spacer()
                Text("1.0").foregroundColor(.secondary)
            }
            Text("从 SHELLX 11.3 提取的 AI 问答能力：8 个引擎、流式输出、人设、联网检索、图片问答。")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    // MARK: - 动作

    private func fetchModels() {
        fetching = true
        let provider = store.provider
        let baseURL = store.baseURL
        let apiKey = store.apiKey

        Task {
            do {
                let list = try await AIClient.shared.fetchModels(provider: provider,
                                                                 baseURL: baseURL,
                                                                 apiKey: apiKey)
                await MainActor.run {
                    fetching = false
                    fetchedModels = list
                    if store.model.isEmpty, let first = list.first {
                        store.setModel(first)
                    }
                    banner = list.isEmpty ? "没有抓到模型" : "共 \(list.count) 个，已填入选择器。"
                }
            } catch {
                await MainActor.run {
                    fetching = false
                    banner = (error as? LocalizedError)?.errorDescription ?? "抓取失败：\(error.localizedDescription)"
                }
            }
        }
    }
}

// MARK: - 人设列表

struct PersonaListView: View {
    @EnvironmentObject private var store: SettingsStore
    @State private var editing: Persona?
    @State private var creating = false

    var body: some View {
        List {
            ForEach(store.personas) { persona in
                Button {
                    editing = persona
                    creating = false
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(persona.name)
                                    .foregroundColor(.primary)
                                if persona.builtin {
                                    Text("内置")
                                        .font(.caption2)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.accentColor.opacity(0.15))
                                        .cornerRadius(4)
                                }
                            }
                            Text(persona.prompt)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .lineLimit(2)
                        }
                        Spacer()
                        if persona.id == store.currentPersona.id {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.accentColor)
                        }
                    }
                }
            }
            .onDelete { offsets in
                store.deletePersonas(at: offsets)
            }
        }
        .navigationTitle("人设")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    editing = Persona(name: "", prompt: "")
                    creating = true
                } label: {
                    Image(systemName: "plus")
                }
                .disabled(store.personas.count >= 30)
            }
        }
        .sheet(item: $editing) { persona in
            PersonaEditor(persona: persona, isNew: creating)
                .environmentObject(store)
        }
    }
}

// MARK: - 人设编辑

struct PersonaEditor: View {
    @EnvironmentObject private var store: SettingsStore
    @Environment(\.dismiss) private var dismiss

    private let original: Persona
    private let isNew: Bool

    @State private var name: String
    @State private var prompt: String

    init(persona: Persona, isNew: Bool) {
        self.original = persona
        self.isNew = isNew
        _name = State(initialValue: persona.name)
        _prompt = State(initialValue: persona.prompt)
    }

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("名称")) {
                    TextField("例如：截图分析助手", text: $name)
                }
                Section(header: Text("人设内容（发给模型的系统提示词）")) {
                    TextEditor(text: $prompt)
                        .frame(minHeight: 170)
                }
            }
            .navigationTitle(isNew ? "新建人设" : "编辑人设")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(!canSave)
                }
            }
        }
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty &&
        !prompt.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        let trimmedPrompt = prompt.trimmingCharacters(in: .whitespaces)
        guard !trimmedName.isEmpty, !trimmedPrompt.isEmpty else { return }

        if isNew {
            store.addPersona(Persona(name: trimmedName, prompt: trimmedPrompt))
        } else {
            var list = store.personas
            if let index = list.firstIndex(where: { $0.id == original.id }) {
                list[index].name = trimmedName
                list[index].prompt = trimmedPrompt
                store.personas = list
            }
        }
        dismiss()
    }
}
