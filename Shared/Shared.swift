import Foundation

enum Shared {
    static let extensionBundleID = "com.hanzhenghang.callblocker.calldirectory"
    static let fallbackGroup = "group.com.hanzhenghang.callblocker"

    /// 通用签名：运行时从 embedded.mobileprovision 的 Entitlements 读
    /// com.apple.security.application-groups，主 App 与扩展按同一规则选组
    /// （优先通用组名，否则排序后第一个），任何证书签名都能共用容器。
    /// 扩展的 Bundle 里没有描述文件时，再去主 App 包里找。
    static let appGroup: String = {
        for url in provisionURLs() {
            if let groups = groups(fromProvisionAt: url), !groups.isEmpty {
                if groups.contains(fallbackGroup) { return fallbackGroup }
                return groups.sorted().first ?? fallbackGroup
            }
        }
        return fallbackGroup
    }()

    private static func provisionURLs() -> [URL] {
        var urls: [URL] = []
        if let u = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision") {
            urls.append(u)
        }
        // appex 位于 主App.app/PlugIns/扩展.appex，主 App 包在上两级
        let host = Bundle.main.bundleURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let hostProvision = host.appendingPathComponent("embedded.mobileprovision")
        if hostProvision.path != urls.first?.path {
            urls.append(hostProvision)
        }
        return urls
    }

    private static func groups(fromProvisionAt url: URL) -> [String]? {
        guard let raw = try? Data(contentsOf: url),
              let text = String(data: raw, encoding: .isoLatin1),
              let start = text.range(of: "<?xml"),
              let end = text.range(of: "</plist>"),
              let plistData = String(text[start.lowerBound..<end.upperBound]).data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil),
              let dict = plist as? [String: Any],
              let entitlements = dict["Entitlements"] as? [String: Any]
        else { return nil }
        return entitlements["com.apple.security.application-groups"] as? [String]
    }

    static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroup) ?? .standard
    }

    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
    }

    enum Key {
        static let entries = "callblock.entries.v1"
        static let ranges = "callblock.ranges.v1"
        static let libraryVersion = "callblock.libraryVersion"
    }

    /// 号段拦截：prefix 为带国家码的纯数字前缀，展开到 totalDigits 位。
    /// 只存号段定义（十来条），展开在扩展加载时做，不进 entries 列表。
    struct NumberRange: Codable, Identifiable, Equatable {
        var prefix: String
        var totalDigits: Int
        var label: String
        var region: String?
        var id: String { prefix + "-" + String(totalDigits) }
        /// 展开后的号码个数，如尾 4 位 = 10000
        var expandedCount: Int {
            let suffix = totalDigits - prefix.count
            guard (0...6).contains(suffix) else { return 0 }
            var n = 1
            for _ in 0..<suffix { n *= 10 }
            return n
        }
        var isValid: Bool {
            !prefix.isEmpty && prefix.allSatisfy { $0.isNumber } && expandedCount > 0
        }
    }

    enum Action: String, Codable {
        case block
        case identify
    }

    struct Entry: Codable, Identifiable, Equatable {
        /// 带国家码的纯数字，如 8613800000000 / 8695511
        var number: String
        var label: String
        var action: Action
        var id: String { number + action.rawValue }
        var int64Value: Int64? { Int64(number) }
        var displayNumber: String {
            if number.hasPrefix("86") { return "+" + number }
            return "+" + number
        }
    }

    static func save(_ entries: [Entry]) {
        if let data = try? JSONEncoder().encode(entries) {
            defaults.set(data, forKey: Key.entries)
            if let file = containerURL?.appendingPathComponent("entries.json") {
                try? data.write(to: file, options: .atomic)
            }
        }
    }

    static func load() -> [Entry] {
        if let file = containerURL?.appendingPathComponent("entries.json"),
           let data = try? Data(contentsOf: file),
           let entries = try? JSONDecoder().decode([Entry].self, from: data) {
            return entries
        }
        if let data = defaults.data(forKey: Key.entries),
           let entries = try? JSONDecoder().decode([Entry].self, from: data) {
            return entries
        }
        return []
    }

    static func saveRanges(_ ranges: [NumberRange]) {
        if let data = try? JSONEncoder().encode(ranges) {
            defaults.set(data, forKey: Key.ranges)
            if let file = containerURL?.appendingPathComponent("ranges.json") {
                try? data.write(to: file, options: .atomic)
            }
        }
    }

    static func loadRanges() -> [NumberRange] {
        if let file = containerURL?.appendingPathComponent("ranges.json"),
           let data = try? Data(contentsOf: file),
           let ranges = try? JSONDecoder().decode([NumberRange].self, from: data) {
            return ranges.filter { $0.isValid }
        }
        if let data = defaults.data(forKey: Key.ranges),
           let ranges = try? JSONDecoder().decode([NumberRange].self, from: data) {
            return ranges.filter { $0.isValid }
        }
        return []
    }

    /// 把用户输入规范成带国家码的纯数字；不合法返回 nil。
    static func normalize(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasPlus = s.hasPrefix("+")
        s = s.filter { $0.isNumber }
        guard !s.isEmpty else { return nil }
        if hasPlus {
            return (7...15).contains(s.count) ? s : nil
        }
        if s.hasPrefix("0086") { s = String(s.dropFirst(4)) }
        if s.hasPrefix("86"), s.count >= 12 { return s }
        if s.hasPrefix("0") { s = String(s.dropFirst()) } // 座机去区号前 0
        // 手机号 11 位 / 400 号码 10 位 / 95 号码 5-6 位 / 座机
        guard (5...12).contains(s.count) else { return nil }
        return "86" + s
    }

    static func isValidInput(_ raw: String) -> Bool {
        normalize(raw) != nil
    }
}
