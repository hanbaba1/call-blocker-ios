import Foundation

/// 内置公开号码库：工信部电信网编号计划 95 号段规划中的
/// 950/951/952/957 呼叫中心号段 + 公开企业客服号码。
/// 公开库条目只做来电标记，不默认拦截，避免误拦重要电话；
/// action=block 的实测骚扰号与 ranges 号段则直接拦截。
enum Library {
    struct File: Codable {
        var source: String
        var version: String
        var entries: [Item]
        var ranges: [Shared.NumberRange]?
    }
    struct Item: Codable {
        var number: String
        var label: String
        var region: String?
        var action: String?
    }

    static let updateURL = URL(string: "https://raw.githubusercontent.com/hanbaba1/call-blocker-ios/main/numbers.json")!
    static let sourceNote = "数据来源：中国为工信部 95 号段规划 + 公开企业客服号；全球为 MalwareWorld 公开聚合举报库精选 + Oros42/phone-blacklist（Unlicense）。公开条目只标记、不默认拦截；下方实测骚扰号段直接拦截。"

    static func bundled() -> File? {
        guard let url = Bundle.main.url(forResource: "numbers", withExtension: "json"),
              let data = try? Data(contentsOf: url)
        else { return nil }
        return try? JSONDecoder().decode(File.self, from: data)
    }

    static func entries(from file: File) -> [Shared.Entry] {
        file.entries.compactMap { item in
            let digits = item.number.filter { $0.isNumber }
            guard (5...15).contains(digits.count) else { return nil }
            return Shared.Entry(number: digits, label: item.label,
                                action: item.action == "block" ? .block : .identify)
        }
    }

    static func ranges(from file: File) -> [Shared.NumberRange] {
        (file.ranges ?? []).filter { $0.isValid }
    }
}
