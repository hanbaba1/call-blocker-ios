import Foundation
import CallKit
import SwiftUI

@MainActor
final class Store: ObservableObject {
    @Published var entries: [Shared.Entry] = []
    @Published var ranges: [Shared.NumberRange] = []
    @Published var extensionEnabled: Bool? = nil
    @Published var statusMessage: String = ""
    @Published var libraryVersion: String = ""
    @Published var updating = false

    init() {
        entries = Shared.load()
        ranges = Shared.loadRanges()
        libraryVersion = Shared.defaults.string(forKey: Shared.Key.libraryVersion) ?? ""
        refreshExtensionStatus()
        // 旧版升级上来还没有号段时，自动启用内置号段并同步一次，
        // 不用用户再点导入；已有名单原样保留。
        if ranges.isEmpty, let file = Library.bundled() {
            let bundledRanges = Library.ranges(from: file)
            if !bundledRanges.isEmpty {
                ranges = bundledRanges
                Shared.saveRanges(ranges)
                persistAndSync(message: "已启用 \(ranges.count) 个骚扰号段拦截。")
            }
        }
    }

    var rangesExpandedCount: Int { ranges.reduce(0) { $0 + $1.expandedCount } }

    var blocking: [Shared.Entry] { entries.filter { $0.action == .block } }
    var identifying: [Shared.Entry] { entries.filter { $0.action == .identify } }

    func refreshExtensionStatus() {
        CXCallDirectoryManager.sharedInstance.getEnabledStatusForExtension(
            withIdentifier: Shared.extensionBundleID
        ) { [weak self] status, _ in
            DispatchQueue.main.async {
                switch status {
                case .enabled: self?.extensionEnabled = true
                case .disabled: self?.extensionEnabled = false
                default: self?.extensionEnabled = nil
                }
            }
        }
    }

    func persistAndSync(message: String) {
        entries.sort { (Int64($0.number) ?? 0) < (Int64($1.number) ?? 0) }
        Shared.save(entries)
        CXCallDirectoryManager.sharedInstance.reloadExtension(
            withIdentifier: Shared.extensionBundleID
        ) { [weak self] error in
            DispatchQueue.main.async {
                if let error {
                    self?.statusMessage = "已保存，但同步到系统失败：\(error.localizedDescription)。请确认已在设置里打开「免打扰」。"
                } else {
                    self?.statusMessage = message
                }
                self?.refreshExtensionStatus()
            }
        }
    }

    func add(rawNumber: String, label: String, action: Shared.Action) -> Bool {
        guard let number = Shared.normalize(rawNumber) else { return false }
        entries.removeAll { $0.number == number }
        entries.append(Shared.Entry(
            number: number,
            label: label.isEmpty ? (action == .block ? "已拦截" : "疑似广告") : label,
            action: action
        ))
        persistAndSync(message: action == .block ? "已加入拦截名单并同步。" : "已加入标记名单并同步。")
        return true
    }

    func remove(_ entry: Shared.Entry) {
        entries.removeAll { $0.number == entry.number && $0.action == entry.action }
        persistAndSync(message: "已删除并同步。")
    }

    func moveToBlock(_ entry: Shared.Entry) {
        entries.removeAll { $0.number == entry.number }
        entries.append(Shared.Entry(number: entry.number, label: entry.label, action: .block))
        persistAndSync(message: "已改为拦截这个号码。")
    }

    func importBundledLibrary() {
        guard let file = Library.bundled() else {
            statusMessage = "内置号码库读取失败。"
            return
        }
        merge(Library.entries(from: file), ranges: Library.ranges(from: file), version: file.version)
    }

    func updateLibrary() {
        updating = true
        Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: Library.updateURL)
                let file = try JSONDecoder().decode(Library.File.self, from: data)
                merge(Library.entries(from: file), ranges: Library.ranges(from: file), version: file.version)
            } catch {
                statusMessage = "更新号码库失败：\(error.localizedDescription)。内置库仍可正常用。"
            }
            updating = false
        }
    }

    private func merge(_ library: [Shared.Entry], ranges newRanges: [Shared.NumberRange], version: String) {
        // 用户自己加的拦截条目优先，不被号码库覆盖
        let userNumbers = Set(blocking.map(\.number))
        var merged = entries.filter { $0.action == .block }
        for item in library where !userNumbers.contains(item.number) {
            merged.append(item)
        }
        entries = merged
        // 号段单独存储，不展开进 entries，免得列表卡死；扩展加载时再展开。
        ranges = newRanges
        Shared.saveRanges(ranges)
        libraryVersion = version
        Shared.defaults.set(version, forKey: Shared.Key.libraryVersion)
        persistAndSync(message: "号码库已导入 \(library.count) 条（版本 \(version)），含 \(ranges.count) 个骚扰号段、展开约 \(rangesExpandedCount) 个号码直接拦截。")
    }
}
