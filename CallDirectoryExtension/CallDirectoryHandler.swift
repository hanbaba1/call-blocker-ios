import Foundation
import CallKit

final class CallDirectoryHandler: CXCallDirectoryProvider {
    override func beginRequest(with context: CXCallDirectoryExtensionContext) {
        context.delegate = self

        var entries = Shared.load()
        var ranges = Shared.loadRanges()
        if entries.isEmpty || ranges.isEmpty, let file = Library.bundled() {
            if entries.isEmpty {
                entries = Library.entries(from: file)
            }
            if ranges.isEmpty {
                ranges = Library.ranges(from: file)
            }
        }

        // 系统要求：条目必须按号码升序逐个添加，无通配符/号段拦截。
        // 号段在这里展开成单个号码（10 段约 10 万个），与单条拦截合并去重。
        var blockingSet = Set<Int64>()
        blockingSet.reserveCapacity(ranges.reduce(0) { $0 + $1.expandedCount } + entries.count)
        for entry in entries where entry.action == .block {
            if let n = entry.int64Value {
                blockingSet.insert(n)
            }
        }
        for range in ranges where range.isValid {
            guard let prefixValue = Int64(range.prefix) else { continue }
            let count = Int64(range.expandedCount)
            let base = prefixValue * count
            var offset: Int64 = 0
            while offset < count {
                blockingSet.insert(base + offset)
                offset += 1
            }
        }
        for number in blockingSet.sorted() {
            context.addBlockingEntry(withNextSequentialPhoneNumber: number)
        }

        // 标记条目：去重，且已被拦截的号码不再重复添加标记。
        var seen = Set<Int64>()
        let identifying = entries
            .filter { $0.action == .identify }
            .compactMap { entry -> (Int64, String)? in
                guard let n = entry.int64Value, !blockingSet.contains(n) else { return nil }
                return (n, entry.label)
            }
            .sorted { $0.0 < $1.0 }
        for (number, label) in identifying {
            if seen.insert(number).inserted {
                context.addIdentificationEntry(
                    withNextSequentialPhoneNumber: number,
                    label: label
                )
            }
        }

        context.completeRequest()
    }
}

extension CallDirectoryHandler: CXCallDirectoryExtensionContextDelegate {
    func requestFailed(for extensionContext: CXCallDirectoryExtensionContext, withError error: Error) {
        // 系统侧失败时无处上报；主 App 里可查看扩展状态并重新同步。
    }
}
