import SwiftUI
import UIKit

struct ChatView: View {
    @EnvironmentObject private var chat: ChatViewModel
    @EnvironmentObject private var store: SettingsStore

    @State private var showSettings = false
    @State private var showPicker = false

    var body: some View {
        VStack(spacing: 0) {
            if chat.messages.isEmpty {
                emptyState
            } else {
                messageList
            }
            Divider()
            composer
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .sheet(isPresented: $showSettings) {
            SettingsView().environmentObject(store)
        }
        .sheet(isPresented: $showPicker) {
            ImagePicker(onPick: { image in
                chat.pendingImage = image
                showPicker = false
            }, onCancel: {
                showPicker = false
            })
        }
        .alert(isPresented: Binding(
            get: { chat.banner != nil },
            set: { if !$0 { chat.banner = nil } }
        )) {
            Alert(title: Text("提示"),
                  message: Text(chat.banner ?? ""),
                  dismissButton: .default(Text("好")))
        }
    }

    // MARK: - 工具栏

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            Button { showSettings = true } label: {
                Image(systemName: "gearshape")
            }
        }
        ToolbarItem(placement: .principal) {
            VStack(spacing: 1) {
                Text(store.provider.name)
                    .font(.headline)
                Text(store.model.isEmpty ? "未选择模型" : store.model)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
        ToolbarItem(placement: .navigationBarTrailing) {
            HStack(spacing: 14) {
                Menu {
                    ForEach(store.personas) { persona in
                        Button {
                            store.activePersona = persona.id
                        } label: {
                            if persona.id == store.currentPersona.id {
                                Label(persona.name, systemImage: "checkmark")
                            } else {
                                Text(persona.name)
                            }
                        }
                    }
                } label: {
                    Image(systemName: "person.crop.circle")
                }

                Menu {
                    ForEach(Provider.all) { provider in
                        Button(provider.name) { store.providerID = provider.id }
                    }
                } label: {
                    Image(systemName: "square.stack.3d.up")
                }

                Button {
                    chat.clear()
                } label: {
                    Image(systemName: "trash")
                }
                .disabled(chat.messages.isEmpty)
            }
        }
    }

    // MARK: - 空态

    private var emptyState: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "sparkles")
                .font(.system(size: 44))
                .foregroundColor(.accentColor)
            Text("ShellX AI")
                .font(.title2).bold()
            Text("请输入文字、贴一张图片或导入文件")
                .font(.footnote)
                .foregroundColor(.secondary)
            Text("当前人设：\(store.currentPersona.name)")
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 消息列表

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(chat.messages) { message in
                        MessageRow(message: message)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .onChange(of: chat.messages.count) { _ in
                scroll(proxy, animated: true)
            }
            .onChange(of: chat.messages.last?.text ?? "") { _ in
                scroll(proxy, animated: false)
            }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy, animated: Bool) {
        if animated {
            withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
        } else {
            proxy.scrollTo("bottom", anchor: .bottom)
        }
    }

    // MARK: - 输入栏

    private var composer: some View {
        VStack(spacing: 6) {
            if let image = chat.pendingImage {
                HStack(spacing: 10) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 52, height: 52)
                        .clipped()
                        .cornerRadius(8)
                    Text("已附加图片")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Button {
                        chat.pendingImage = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal, 14)
            }

            HStack(spacing: 10) {
                Button { showPicker = true } label: {
                    Image(systemName: "photo")
                        .font(.system(size: 20))
                }

                Toggle(isOn: $store.useSearch) {
                    Image(systemName: "globe")
                }
                .toggleStyle(.button)
                .labelsHidden()

                TextField("输入问题…", text: $chat.input)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.send)
                    .onSubmit { chat.send() }

                if chat.isStreaming {
                    Button { chat.stop() } label: {
                        Image(systemName: "stop.circle.fill")
                            .font(.system(size: 26))
                            .foregroundColor(.red)
                    }
                } else {
                    Button { chat.send() } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 26))
                    }
                    .disabled(!chat.canSend)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 6)
        }
        .padding(.top, 8)
        .background(Color(.secondarySystemBackground))
    }
}

// MARK: - 消息行

struct MessageRow: View {
    let message: ChatMessage
    @State private var expanded = false

    private var isUser: Bool { message.role == .user }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if isUser { Spacer(minLength: 40) }

            VStack(alignment: isUser ? .trailing : .leading, spacing: 6) {
                if let data = message.image, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 180)
                        .cornerRadius(10)
                }

                if !message.thinking.isEmpty {
                    DisclosureGroup(isExpanded: $expanded) {
                        Text(message.thinking.replacingOccurrences(of: "\n\n", with: "\n"))
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 4)
                    } label: {
                        Label("思考过程", systemImage: "brain")
                            .font(.caption)
                    }
                    .padding(10)
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(10)
                }

                if !message.text.isEmpty {
                    Text(message.text)
                        .textSelection(.enabled)
                        .foregroundColor(message.failed ? .red : .primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            isUser
                            ? Color.accentColor.opacity(0.16)
                            : Color(.secondarySystemBackground)
                        )
                        .cornerRadius(12)
                } else if !isUser {
                    HStack(spacing: 6) {
                        ProgressView().scaleEffect(0.7)
                        Text("正在生成…")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }

            if !isUser { Spacer(minLength: 40) }
        }
    }
}
