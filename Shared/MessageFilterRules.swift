import Foundation

/// 短信过滤规则（离线）：主 App 展示与 Message Filter 扩展共用同一份。
/// 判定顺序：验证码等重要短信优先放行 → 已知骚扰号/号段进垃圾 →
/// 诈骗广告关键词进垃圾 → 营销进推广 → 订单物流进交易 → 其余放行。
/// 只过滤陌生发件人是苹果的规矩：通讯录、回复过的号码系统不会交给扩展。
enum MessageFilterRules {
    enum Verdict {
        case allow
        case junk
        case promotion
        case transaction
    }

    /// 重要短信特征：命中优先放行，避免误杀验证码/取件码。
    static let allowKeywords = [
        "验证码", "校验码", "动态码", "动态密码", "一次性密码",
        "取件码", "提货码", "签收码", "取餐码", "核销码",
        "verification code", "security code",
    ]

    /// 诈骗/广告强特征：命中进「垃圾信息」。
    static let junkKeywords = [
        "刷单", "兼职刷", "博彩", "赌场", "彩票投注", "稳赚", "包赚",
        "加微信", "加qq", "加q群", "私聊客服", "点击链接", "点链接",
        "退订回t", "回t退订", "回复t退订", "退订请回复",
        "贷款额度", "额度已到账", "无抵押贷款", "低息贷款", "快速放款",
        "信用卡提额", "套现", "代开发票", "发票代开",
        "快递异常", "包裹异常", "理赔到账", "账户异常", "账号异常",
        "涉嫌洗钱", "安全账户", "冻结账户", "法院传票", "征信修复",
        "积分兑换现金", "积分即将清零", "中奖了", "恭喜中奖",
        "日赚", "月入过万", "在家赚钱", "免费领取现金",
    ]

    /// 营销推广：命中进「推广信息」，不响铃打扰但还能找到。
    static let promotionKeywords = [
        "优惠券", "满减", "限时优惠", "限时特惠", "促销", "折扣",
        "会员日", "积分兑换", "积分换购", "新品上市", "开业大酬宾",
        "买一送一", "第二件半价", "大促", "秒杀价", "专享价",
    ]

    /// 交易通知：订单/物流类进「交易信息」。
    static let transactionKeywords = [
        "订单号", "已发货", "正在派送", "派送中", "已签收",
        "快递已到达", "包裹已到达", "账单已出", "还款日提醒",
        "缴费成功", "充值成功", "预约成功", "挂号成功",
    ]

    static func classify(sender: String?,
                         body: String?,
                         blockedNumbers: Set<String>,
                         ranges: [Shared.NumberRange]) -> Verdict {
        let text = (body ?? "").lowercased()

        // 1. 验证码等重要短信优先放行，哪怕发件人陌生。
        if allowKeywords.contains(where: { text.contains($0) }) {
            return .allow
        }

        // 2. 发件人是已知骚扰号码或落在实测骚扰号段内 → 垃圾。
        if let normalized = normalizeSender(sender) {
            if blockedNumbers.contains(normalized) {
                return .junk
            }
            for range in ranges where range.isValid {
                if normalized.count == range.totalDigits,
                   normalized.hasPrefix(range.prefix) {
                    return .junk
                }
            }
        }

        // 3. 正文关键词分类。
        if junkKeywords.contains(where: { text.contains($0) }) {
            return .junk
        }
        if promotionKeywords.contains(where: { text.contains($0) }) {
            return .promotion
        }
        if transactionKeywords.contains(where: { text.contains($0) }) {
            return .transaction
        }

        // 4. 其余放行：宁可漏过，不误杀正常短信。
        return .allow
    }

    /// 发件人规范成与号码库一致的带国家码纯数字；字母短号等返回 nil。
    static func normalizeSender(_ sender: String?) -> String? {
        guard let sender else { return nil }
        var s = sender.filter { $0.isNumber }
        guard s.count >= 5 else { return nil }
        if s.hasPrefix("0086") { s = String(s.dropFirst(4)) }
        if s.hasPrefix("86"), s.count >= 12 { return s }
        if s.hasPrefix("0") { s = String(s.dropFirst()) } // 座机去区号前 0
        guard (5...12).contains(s.count) else { return nil }
        return "86" + s
    }
}
