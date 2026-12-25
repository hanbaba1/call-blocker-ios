import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var store = Store()
    @State private var newNumber = ""
    @State private var newLabel = "疑似广告"
    @State private var newAction: Shared.Action = .block
    @State private var showInvalid = false
    @State private var showSMSRules = false
    @Environment(\.scenePhase) private var scenePhase

    private let labels = ["疑似广告", "推销", "诈骗", "骚扰", "房产中介", "贷款理财"]

    var body: some View {
        NavigationStack {
            List {
                statusSection
                addSection
                librarySection
                smsSection
                if !store.blocking.isEmpty {
                    Section("拦截名单（\(store.blocking.count)）") {
                        ForEach(store.blocking) { entry in
                            row(entry)
                        }
                    }
                }
                if !store.identifying.isEmpty {
                    Section("来电标记（\(store.identifying.count)）") {
                        ForEach(store.identifying.prefix(200)) { entry in
                            row(entry)
                        }
                        if store.identifying.count > 200 {
                            Text("还有 \(store.identifying.count - 200) 条标记未显示，系统里都已生效。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                silenceSection
                limitsSection
            }
            .navigationTitle("免打扰")
            .alert("号码格式不对", isPresented: $showInvalid) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text("请输入完整号码，例如 13800000000、4001234567 或 95511，不用加 +86，我会自动补。")
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { store.refreshExtensionStatus() }
            }
        }
    }

    private var statusSection: some View {
        Section {
            HStack {
                Image(systemName: store.extensionEnabled == true ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                    .foregroundStyle(store.extensionEnabled == true ? .green : .orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.extensionEnabled == true ? "拦截已开启" : "还没开启拦截")
                        .font(.headline)
                    Text(store.extensionEnabled == true
                         ? "名单已交给系统，来电时自动拦截/标记。"
                         : "去「设置 → 电话 → 来电阻止与身份识别」打开「免打扰」。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Button("打开系统设置") { openSettings() }
            if !store.statusMessage.isEmpty {
                Text(store.statusMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var addSection: some View {
        Section("添加号码") {
            TextField("电话号码（自动补 +86）", text: $newNumber)
                .keyboardType(.phonePad)
            Picker("处理方式", selection: $newAction) {
                Text("直接拦截").tag(Shared.Action.block)
                Text("只标记").tag(Shared.Action.identify)
            }
            .pickerStyle(.segmented)
            if newAction == .identify {
                Picker("标签", selection: $newLabel) {
                    ForEach(labels, id: \.self) { Text($0).tag($0) }
                }
            }
            Button("添加并同步") {
                if store.add(rawNumber: newNumber, label: newLabel, action: newAction) {
                    newNumber = ""
                } else {
                    showInvalid = true
                }
            }
            .disabled(newNumber.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private var librarySection: some View {
        Section("公开号码库") {
            Text(Library.sourceNote)
                .font(.footnote)
                .foregroundStyle(.secondary)
            if !store.libraryVersion.isEmpty {
                Text("当前号码库版本：\(store.libraryVersion)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(regionCounts, id: \.0) { region, count in
                HStack {
                    Text(region)
                    Spacer()
                    Text("\(count) 条").foregroundStyle(.secondary)
                }
                .font(.footnote)
            }
            if !store.ranges.isEmpty {
                Text("骚扰号段拦截（\(store.ranges.count) 段，展开约 \(store.rangesExpandedCount) 个号码）")
                    .font(.footnote)
                    .fontWeight(.semibold)
                ForEach(store.ranges) { range in
                    HStack {
                        Text(range.label)
                        Spacer()
                        Text("约 \(range.expandedCount) 个 · 直接拦截")
                            .foregroundStyle(.secondary)
                    }
                    .font(.footnote)
                }
                Text("这些是实测打来过的中国座机骚扰号段（区号+号段前几位），整段换尾号也打不进来。整个区号、全国座机没法全拦：苹果条目有上限，也会误拦正常电话；想拦所有陌生来电，用下面的「静音未知来电」。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Button("一键导入内置号码库") { store.importBundledLibrary() }
            Button(store.updating ? "正在更新…" : "更新号码库") { store.updateLibrary() }
                .disabled(store.updating)
        }
    }

    private var regionCounts: [(String, Int)] {
        var counts: [String: Int] = [:]
        for e in store.identifying {
            let region: String
            if e.number.hasPrefix("86") { region = "中国大陆 +86" }
            else if e.number.hasPrefix("852") { region = "香港 +852" }
            else if e.number.hasPrefix("853") { region = "澳门 +853" }
            else if e.number.hasPrefix("886") { region = "台湾 +886" }
            else if e.number.hasPrefix("1") { region = "美国/加拿大 +1" }
            else if e.number.hasPrefix("33") { region = "法国等 +33" }
            else { region = "其他国家/地区" }
            counts[region, default: 0] += 1
        }
        return counts.sorted { $0.value > $1.value }
    }

    private var smsSection: some View {
        Section("短信过滤") {
            Text("陌生人发的广告、推销、诈骗短信自动分到「垃圾信息」，营销短信进「推广信息」，不响不提醒；验证码、取件码优先放行。")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Text("开启方法：设置 → 信息 → 未知与垃圾信息 → 打开「免打扰」。只过滤陌生发件人，通讯录里的人和你回复过的号码苹果不让过滤，这是系统规矩。过滤在手机本地离线完成，不联网、不保存短信内容。")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("打开系统设置") { openSettings() }
            Toggle("查看过滤关键词", isOn: $showSMSRules)
                .font(.footnote)
            if showSMSRules {
                keywordRow("优先放行（验证码等）", MessageFilterRules.allowKeywords)
                keywordRow("进垃圾信息（诈骗广告）", MessageFilterRules.junkKeywords)
                keywordRow("进推广信息（营销）", MessageFilterRules.promotionKeywords)
                keywordRow("进交易信息（订单物流）", MessageFilterRules.transactionKeywords)
                Text("另外，发件人是拦截名单里的号码或落在上面骚扰号段内，短信也直接进垃圾信息。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func keywordRow(_ title: String, _ keywords: [String]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.footnote).fontWeight(.semibold)
            Text(keywords.joined(separator: "、"))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var silenceSection: some View {
        Section("拦所有陌生号码") {
            Text("这个 App 按名单逐个号码拦截/标记，没法拦下所有陌生号码。想让通讯录和最近联系之外的来电都不响，用系统自带的「静音未知来电」：设置 → 电话 → 静音未知来电，打开即可。快递、外卖的陌生号也会被静音，重要电话记得存通讯录。")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("打开系统设置") { openSettings() }
        }
    }

    private var limitsSection: some View {
        Section("说明") {
            Text("苹果的来电拦截只能逐个号码添加，没有通配符，条目数量也有系统上限。上面的骚扰号段是把实测号段展开成单个号码成批拦截的；整个区号或全国座机全拦做不到，也会误拦正常电话。接到新的骚扰电话，把号码加进拦截名单或截图发来加号段，下次就打不进来了。")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func row(_ entry: Shared.Entry) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.displayNumber)
                Text(entry.label)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if entry.action == .identify {
                Button("拦截") { store.moveToBlock(entry) }
                    .font(.footnote)
            }
        }
        .swipeActions {
            Button("删除", role: .destructive) { store.remove(entry) }
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}
