import Foundation
import CallKit

final class CallDirectoryHandler: CXCallDirectoryProvider {
    override func beginRequest(with context: CXCallDirectoryExtensionContext) {
        context.delegate = self

        var entries = Shared.load()
        if entries.isEmpty, let file = Library.bundled() {
            entries = Library.entries(from: file)
        }

        // 系统要求：条目必须按号码升序逐个添加，无通配符/号段拦截。
        let blocking = entries
            .filter { $0.action == .block }
            .compactMap { $0.int64Value }
        let identifying = entries
            .filter { $0.action == .identify }
            .compactMap { entry -> (Int64, String)? in
                guard let n = entry.int64Value else { return nil }
                return (n, entry.label)
            }

        for number in Array(Set(blocking)).sorted() {
            context.addBlockingEntry(withNextSequentialPhoneNumber: number)
        }
        var seen = Set<Int64>()
        for (number, label) in identifying.sorted(by: { $0.0 < $1.0 }) {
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
