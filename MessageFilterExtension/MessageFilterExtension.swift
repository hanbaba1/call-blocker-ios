import Foundation
import IdentityLookup

/// 短信过滤扩展：离线分类陌生发件人的短信，不联网、不保存短信内容。
/// 启用路径：设置 → 信息 → 未知与垃圾信息 → 打开「免打扰」。
final class MessageFilterExtension: ILMessageFilterExtension {}

extension MessageFilterExtension: ILMessageFilterQueryHandling {
    func handle(_ queryRequest: ILMessageFilterQueryRequest,
                context: ILMessageFilterExtensionContext,
                completion: @escaping (ILMessageFilterQueryResponse) -> Void) {
        // 拦截名单与号段从 App Group 共享存储读，与主 App 一致；
        // 读不到（还没打开过主 App）时回退扩展包内内置号码库。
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
        let blocked = Set(entries.filter { $0.action == .block }.map { $0.number })

        let verdict = MessageFilterRules.classify(
            sender: queryRequest.sender,
            body: queryRequest.messageBody,
            blockedNumbers: blocked,
            ranges: ranges
        )

        let response = ILMessageFilterQueryResponse()
        switch verdict {
        case .allow:
            response.filterAction = .allow
        case .junk:
            response.filterAction = .junk
        case .promotion:
            response.filterAction = .promotion
            response.filterSubAction = .promotionalOffers
        case .transaction:
            response.filterAction = .transaction
            response.filterSubAction = .transactionalOrders
        }
        completion(response)
    }
}

extension MessageFilterExtension: ILMessageFilterCapabilitiesQueryHandling {
    func handle(_ capabilitiesRequest: ILMessageFilterCapabilitiesQueryRequest,
                context: ILMessageFilterExtensionContext,
                completion: @escaping (ILMessageFilterCapabilitiesQueryResponse) -> Void) {
        let response = ILMessageFilterCapabilitiesQueryResponse()
        response.transactionalSubActions = [.transactionalOrders]
        response.promotionalSubActions = [.promotionalOffers]
        completion(response)
    }
}
