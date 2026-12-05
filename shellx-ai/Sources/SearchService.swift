import Foundation

/// 联网检索：聚合多个公开接口，返回若干条「资料」文本。
/// 接口与 SHELLX 11.3 提取到的一致，但只保留不需要登录的三个，外加百度热榜。
enum SearchService {

    static func gather(query: String) async -> [String] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }

        return await withTaskGroup(of: String?.self) { group in
            group.addTask { await duckDuckGo(q) }
            group.addTask { await wikipedia(q) }
            group.addTask { await github(q) }
            if q.contains("热搜") || q.contains("热榜") || q.contains("热点") || q.contains("头条") {
                group.addTask { await baiduHot() }
            }

            var results: [String] = []
            for await item in group {
                if let item, !item.isEmpty { results.append(item) }
            }
            return Array(results.prefix(5))
        }
    }

    // MARK: - 数据源

    private static func duckDuckGo(_ q: String) async -> String? {
        guard let url = makeURL("https://api.duckduckgo.com/", [
            "q": q, "format": "json", "no_html": "1",
            "no_redirect": "1", "skip_disambig": "1", "t": "shellxai"
        ]), let data = await get(url),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        var parts: [String] = []
        if let abstract = obj["AbstractText"] as? String, !abstract.isEmpty {
            parts.append(abstract)
        }
        if let related = obj["RelatedTopics"] as? [[String: Any]] {
            for item in related.prefix(3) {
                if let text = item["Text"] as? String, !text.isEmpty {
                    parts.append(text)
                }
            }
        }
        guard !parts.isEmpty else { return nil }
        return "【DuckDuckGo】" + parts.joined(separator: " ")
    }

    private static func wikipedia(_ q: String) async -> String? {
        guard let url = makeURL("https://zh.wikipedia.org/w/api.php", [
            "action": "query",
            "generator": "search",
            "gsrsearch": q,
            "gsrlimit": "3",
            "prop": "extracts",
            "exintro": "1",
            "explaintext": "1",
            "exchars": "300",
            "format": "json",
            "utf8": "1"
        ]), let data = await get(url),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let query = obj["query"] as? [String: Any],
           let pages = query["pages"] as? [String: Any] else {
            return nil
        }

        var parts: [String] = []
        for (_, value) in pages {
            guard let page = value as? [String: Any],
                  let extract = page["extract"] as? String, !extract.isEmpty else { continue }
            parts.append(extract.replacingOccurrences(of: "\n", with: " "))
            if parts.count >= 3 { break }
        }
        guard !parts.isEmpty else { return nil }
        return "【维基百科】" + parts.joined(separator: " ")
    }

    private static func github(_ q: String) async -> String? {
        guard let url = makeURL("https://api.github.com/search/repositories", [
            "q": q, "per_page": "3"
        ]), let data = await get(url, headers: [
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28"
        ]),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let items = obj["items"] as? [[String: Any]] else {
            return nil
        }

        var parts: [String] = []
        for item in items.prefix(3) {
            let name = item["full_name"] as? String ?? ""
            let desc = item["description"] as? String ?? ""
            if !name.isEmpty { parts.append("\(name)：\(desc)") }
        }
        guard !parts.isEmpty else { return nil }
        return "【GitHub】" + parts.joined(separator: "；")
    }

    private static func baiduHot() async -> String? {
        guard let url = URL(string: "https://top.baidu.com/api/board?platform=wise&tab=realtime"),
              let data = await get(url),
              let obj = try? JSONSerialization.jsonObject(with: data),
              let rows = firstRowsContainingWord(obj) else {
            return nil
        }
        let words = rows.prefix(10).compactMap { $0["word"] as? String }
        guard !words.isEmpty else { return nil }
        return "【百度实时热榜】" + words.joined(separator: "、")
    }

    // MARK: - 工具

    private static func get(_ url: URL, headers: [String: String] = [:]) async -> Data? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue("ShellXAI/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            return data
        } catch {
            return nil
        }
    }

    private static func makeURL(_ base: String, _ items: [String: String]) -> URL? {
        guard var comps = URLComponents(string: base) else { return nil }
        var query = comps.queryItems ?? []
        for (key, value) in items {
            query.append(URLQueryItem(name: key, value: value))
        }
        comps.queryItems = query
        return comps.url
    }

    private static func firstRowsContainingWord(_ value: Any) -> [[String: Any]]? {
        if let array = value as? [[String: Any]] {
            if array.contains(where: { $0["word"] != nil }) { return array }
            for item in array {
                if let found = firstRowsContainingWord(item), !found.isEmpty { return found }
            }
            return nil
        }
        if let dict = value as? [String: Any] {
            for (_, child) in dict {
                if let found = firstRowsContainingWord(child), !found.isEmpty { return found }
            }
        }
        return nil
    }
}
