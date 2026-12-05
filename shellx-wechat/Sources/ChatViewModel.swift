import Foundation
import UIKit
import Combine

final class ChatViewModel: ObservableObject {

    @Published var messages: [ChatMessage] = []
    @Published var input: String = ""
    @Published var pendingImage: UIImage?
    @Published var isStreaming: Bool = false
    @Published var banner: String?

    private var task: Task<Void, Never>?
    private let client = AIClient.shared
    private let store = SettingsStore.shared

    var canSend: Bool {
        if isStreaming { return false }
        return !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || pendingImage != nil
    }

    // MARK: - 发送

    func send() {
        guard !isStreaming else { return }
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty || pendingImage != nil else { return }

        guard !store.apiKey.isEmpty else {
            banner = AIError.noKey.errorDescription
            return
        }
        guard !store.model.isEmpty else {
            banner = AIError.noModel.errorDescription
            return
        }
        guard !store.baseURL.isEmpty else {
            banner = AIError.noBaseURL.errorDescription
            return
        }

        var user = ChatMessage(role: .user, text: text.isEmpty ? "请看这张图片。" : text)
        let picked = pendingImage
        user.image = picked.flatMap { ImageUtil.jpegData($0, maxBytes: 900_000) }

        messages.append(user)
        messages.append(ChatMessage(role: .assistant, text: ""))

        let assistantIndex = messages.count - 1
        let history = Array(messages.prefix(messages.count - 1))
        let imageBase64 = user.image?.base64EncodedString()
        let personaPrompt = store.currentPersona.prompt
        let useSearch = store.useSearch
        let query = text

        input = ""
        pendingImage = nil
        banner = nil
        isStreaming = true

        task = Task { [weak self] in
            guard let self = self else { return }

            var system = personaPrompt
            if useSearch, !query.isEmpty {
                let snippets = await SearchService.gather(query: query)
                if !snippets.isEmpty {
                    system += "\n\n" + String(format: Defaults.searchTemplate, snippets.joined(separator: "\n\n"))
                }
            }

            do {
                let stream = self.client.stream(provider: self.store.provider,
                                                baseURL: self.store.baseURL,
                                                apiKey: self.store.apiKey,
                                                model: self.store.model,
                                                system: system,
                                                history: history,
                                                imageBase64: imageBase64)
                for try await delta in stream {
                    if Task.isCancelled { break }
                    await self.apply(delta, at: assistantIndex)
                }
            } catch {
                await self.fail(error, at: assistantIndex)
            }

            await self.finishStreaming()
        }
    }

    // MARK: - 停止 / 重答 / 清空

    func stop() {
        task?.cancel()
        task = nil
        isStreaming = false
    }

    func regenerate() {
        guard !isStreaming else { return }
        guard let lastUser = messages.last(where: { $0.role == .user }) else { return }

        while let last = messages.last, last.role == .assistant {
            messages.removeLast()
        }
        if let index = messages.lastIndex(where: { $0.id == lastUser.id }) {
            messages.remove(at: index)
        }
        input = lastUser.text
        send()
    }

    func clear() {
        stop()
        messages.removeAll()
    }

    // MARK: - 主线程更新

    @MainActor
    private func apply(_ delta: AIDelta, at index: Int) {
        guard index < messages.count else { return }
        switch delta.kind {
        case .content:
            messages[index].text += delta.text
        case .thinking:
            messages[index].thinking += delta.text
        }
    }

    @MainActor
    private func fail(_ error: Error, at index: Int) {
        guard index < messages.count else { return }
        let message = ChatViewModel.describe(error)
        if messages[index].text.isEmpty {
            messages[index].text = "⚠️ " + message
        } else {
            messages[index].text += "\n\n⚠️ " + message
        }
        messages[index].failed = true
    }

    @MainActor
    private func finishStreaming() {
        isStreaming = false
        task = nil
    }

    private static func describe(_ error: Error) -> String {
        if let localized = error as? LocalizedError, let text = localized.errorDescription {
            return text
        }
        return error.localizedDescription
    }
}

// MARK: - 图片处理

enum ImageUtil {

    static func jpegData(_ image: UIImage, maxBytes: Int) -> Data? {
        var current = downscale(image, maxEdge: 2048)
        for _ in 0..<5 {
            if let data = current.jpegData(compressionQuality: 0.8), data.count <= maxBytes {
                return data
            }
            let width = current.size.width * 0.75
            let height = current.size.height * 0.75
            if width < 64 || height < 64 { break }
            current = resize(current, to: CGSize(width: width, height: height))
        }
        return current.jpegData(compressionQuality: 0.6)
    }

    static func downscale(_ image: UIImage, maxEdge: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxEdge, longest > 0 else { return image }
        let ratio = maxEdge / longest
        return resize(image, to: CGSize(width: size.width * ratio, height: size.height * ratio))
    }

    static func resize(_ image: UIImage, to size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
