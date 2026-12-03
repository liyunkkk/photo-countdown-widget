import Foundation
import WidgetKit

enum RepeatMode: Int, Codable, CaseIterable, Identifiable {
    case none = 0
    case weekly = 1
    case monthly = 2
    case yearly = 3

    var id: Int { rawValue }
    var label: String {
        switch self {
        case .none: return "不重复"
        case .weekly: return "每周"
        case .monthly: return "每月"
        case .yearly: return "每年"
        }
    }
}

struct CountdownItem: Codable, Equatable {
    var title: String
    var targetDate: Date
    var repeatMode: RepeatMode
    var isCountUp: Bool
    var countUpPlusOne: Bool
    var quotes: [String]
    var savedAt: Double

    private enum CodingKeys: String, CodingKey {
        case title, targetDate, repeatMode, isCountUp, countUpPlusOne, quotes, savedAt
    }

    init(title: String = "倒计时",
         targetDate: Date = Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 1)) ?? Date(),
         repeatMode: RepeatMode = .none,
         isCountUp: Bool = false,
         countUpPlusOne: Bool = false,
         quotes: [String] = ["愿每个平凡的日子，都有一点光。"],
         savedAt: Double = 0) {
        self.title = title
        self.targetDate = targetDate
        self.repeatMode = repeatMode
        self.isCountUp = isCountUp
        self.countUpPlusOne = countUpPlusOne
        self.quotes = quotes
        self.savedAt = savedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "倒计时"
        targetDate = try c.decodeIfPresent(Date.self, forKey: .targetDate) ?? Date()
        repeatMode = (try? c.decodeIfPresent(RepeatMode.self, forKey: .repeatMode)) ?? .none
        isCountUp = (try? c.decodeIfPresent(Bool.self, forKey: .isCountUp)) ?? false
        countUpPlusOne = (try? c.decodeIfPresent(Bool.self, forKey: .countUpPlusOne)) ?? false
        quotes = (try? c.decodeIfPresent([String].self, forKey: .quotes)) ?? ["愿每个平凡的日子，都有一点光。"]
        savedAt = (try? c.decodeIfPresent(Double.self, forKey: .savedAt)) ?? 0
    }

    /// 处理重复后的实际目标时间
    func resolvedTarget(after now: Date, calendar: Calendar = .current) -> Date {
        if repeatMode == .none || targetDate >= now { return targetDate }
        let cal = calendar
        let time = cal.dateComponents([.hour, .minute, .second], from: targetDate)
        switch repeatMode {
        case .none:
            return targetDate
        case .weekly:
            let wd = cal.component(.weekday, from: targetDate)
            var d = cal.startOfDay(for: now)
            while cal.component(.weekday, from: d) != wd {
                d = cal.date(byAdding: .day, value: 1, to: d) ?? d
            }
            var c = cal.dateComponents([.year, .month, .day], from: d)
            c.hour = time.hour; c.minute = time.minute; c.second = time.second
            guard let cand = cal.date(from: c) else { return targetDate }
            return cand < now ? (cal.date(byAdding: .day, value: 7, to: cand) ?? cand) : cand
        case .monthly:
            let day = cal.component(.day, from: targetDate)
            var c = cal.dateComponents([.year, .month], from: now)
            c.day = day; c.hour = time.hour; c.minute = time.minute; c.second = time.second
            guard var cand = cal.date(from: c) else { return targetDate }
            if cand < now { cand = cal.date(byAdding: .month, value: 1, to: cand) ?? cand }
            return cand
        case .yearly:
            let m = cal.component(.month, from: targetDate)
            let d = cal.component(.day, from: targetDate)
            var c = cal.dateComponents([.year], from: now)
            c.month = m; c.day = d; c.hour = time.hour; c.minute = time.minute; c.second = time.second
            guard var cand = cal.date(from: c) else { return targetDate }
            if cand < now { cand = cal.date(byAdding: .year, value: 1, to: cand) ?? cand }
            return cand
        }
    }

    /// 正计时从起始日累计；倒计时按重复规则解析下一目标日。
    func displayComponents(from date: Date, calendar: Calendar = .current) -> (days: Int, hours: Int, minutes: Int, future: Bool) {
        let target = isCountUp ? targetDate : resolvedTarget(after: date, calendar: calendar)
        if isCountUp {
            if targetDate > date {
                let secs = Int(targetDate.timeIntervalSince(date))
                return (secs / 86400, (secs / 3600) % 24, (secs / 60) % 60, true)
            }
            let secs = Int(date.timeIntervalSince(targetDate))
            var days = secs / 86400
            if countUpPlusOne { days += 1 }
            return (days, (secs / 3600) % 24, (secs / 60) % 60, false)
        }
        let future = target >= date
        let secs = Int(abs(target.timeIntervalSince(date)))
        var days = secs / 86400
        if !future && countUpPlusOne { days += 1 }
        return (days, (secs / 3600) % 24, (secs / 60) % 60, future)
    }

    func quote(at date: Date) -> String {
        let usable = quotes.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !usable.isEmpty else { return "" }
        let calendar = Calendar.current
        let dayIndex = calendar.ordinality(of: .day, in: .era, for: date) ?? 0
        let hour = calendar.component(.hour, from: date)
        let bucket = dayIndex * 6 + hour / 4
        return usable[(bucket % usable.count + usable.count) % usable.count]
    }
}

enum WidgetStore {
    static let appGroupId = "group.com.qingxu.photowidget"
    /// 巨魔兜底通道：不依赖 App Group 的固定路径（需 platform-application 权限）
    static let mediaPath = "/var/mobile/Media/LoveTime"

    static var defaults: UserDefaults? { UserDefaults(suiteName: appGroupId) }
    static var containerURL: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupId) }

    static let extBundleId = "com.qingxu.PhotoWidgetExtension"

    /// 扩展自己的数据容器（扩展读自己的容器永远有权限；App 通过扫描 PluginKitPlugin 定位）
    static func extensionStoreDir(create: Bool) -> URL? {
        let fm = FileManager.default
        var target: URL?
        // 1) 扩展进程内：直接用自身的 Library
        if let lib = fm.urls(for: .libraryDirectory, in: .userDomainMask).first,
           lib.path.contains("PluginKitPlugin") {
            target = lib.appendingPathComponent("LoveTime", isDirectory: true)
        }
        // 2) App 进程内：扫描所有扩展容器，按 metadata 里的 identifier 精确匹配
        if target == nil {
            let base = URL(fileURLWithPath: "/var/mobile/Containers/Data/PluginKitPlugin", isDirectory: true)
            if let kids = try? fm.contentsOfDirectory(at: base, includingPropertiesForKeys: nil) {
                for k in kids {
                    let meta = k.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
                    guard let data = try? Data(contentsOf: meta),
                          let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
                          let ident = obj["MCMMetadataIdentifier"] as? String,
                          ident == extBundleId else { continue }
                    target = k.appendingPathComponent("Library/LoveTime", isDirectory: true)
                    break
                }
            }
        }
        guard let dir = target else { return nil }
        if create, !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return fm.fileExists(atPath: dir.path) ? dir : (create ? nil : dir)
    }

    /// B 通道：App bundle 内的 LoveTimeData 目录（扩展读父级 bundle 系统放行）
    static var appBundleDir: URL {
        let b = Bundle.main.bundleURL
        if b.pathExtension == "appex" {
            return b.deletingLastPathComponent().deletingLastPathComponent()
        }
        return b
    }
    static var bundleStoreDir: URL { appBundleDir.appendingPathComponent("LoveTimeData", isDirectory: true) }

    static var bundleURL: URL? {
        let fm = FileManager.default
        let dir = bundleStoreDir
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        let probe = dir.appendingPathComponent(".probe")
        do {
            try Data([0x00]).write(to: probe)
            try? fm.removeItem(at: probe)
            return dir
        } catch { return nil }
    }

    /// 扩展容器可写探测
    static var extURL: URL? {
        guard let dir = extensionStoreDir(create: true) else { return nil }
        let probe = dir.appendingPathComponent(".probe")
        do {
            try Data([0x00]).write(to: probe)
            try? FileManager.default.removeItem(at: probe)
            return dir
        } catch { return nil }
    }

    /// 兜底目录：不存在则创建，并做真实写探测（只探测不写脏文件）
    static var mediaURL: URL? {
        let fm = FileManager.default
        let dir = URL(fileURLWithPath: mediaPath, isDirectory: true)
        if !fm.fileExists(atPath: dir.path) {
            do { try fm.createDirectory(at: dir, withIntermediateDirectories: true) } catch { return nil }
        }
        let probe = dir.appendingPathComponent(".probe")
        do {
            try Data([0x00]).write(to: probe)
            try? fm.removeItem(at: probe)
            return dir
        } catch { return nil }
    }

    /// 可写目录：兜底目录优先，其次 App Group 容器
    static var writableDirs: [URL] {
        var dirs: [URL] = []
        if let d = bundleURL { dirs.append(d) }
        if let d = extURL { dirs.append(d) }
        if let d = mediaURL { dirs.append(d) }
        if let d = containerURL { dirs.append(d) }
        return dirs
    }

    /// 三通道写：defaults + 所有可写目录；返回是否至少有一处成功
    @discardableResult
    static func save(_ item: CountdownItem, for slot: WidgetSlot) -> Bool {
        guard let d = try? JSONEncoder().encode(item) else { return false }
        var ok = false
        if let u = defaults {
            u.set(d, forKey: "item.\(slot.rawValue)")
            ok = true
        }
        for dir in writableDirs {
            do {
                try d.write(to: dir.appendingPathComponent("item.\(slot.rawValue).json"), options: .atomic)
                ok = true
            } catch { }
        }
        return ok
    }

    /// 读：三通道全部读一遍，取 savedAt 最新的那份（自动避开某个通道失效）
    static func itemWithSource(for slot: WidgetSlot) -> (CountdownItem, String) {
        var best: (CountdownItem, String)? = nil
        func consider(_ d: Data?, _ tag: String) {
            guard let d = d, let it = try? JSONDecoder().decode(CountdownItem.self, from: d) else { return }
            if best == nil || it.savedAt > best!.0.savedAt { best = (it, tag) }
        }
        consider(try? Data(contentsOf: bundleStoreDir.appendingPathComponent("item.\(slot.rawValue).json")), "B")
        if let e = extensionStoreDir(create: false) {
            consider(try? Data(contentsOf: e.appendingPathComponent("item.\(slot.rawValue).json")), "E")
        }
        if let m = mediaURL {
            consider(try? Data(contentsOf: m.appendingPathComponent("item.\(slot.rawValue).json")), "M")
        }
        if let c = containerURL {
            consider(try? Data(contentsOf: c.appendingPathComponent("item.\(slot.rawValue).json")), "F")
        }
        consider(defaults?.data(forKey: "item.\(slot.rawValue)"), "D")
        if let b = best { return b }
        return (CountdownItem(), "—")
    }

    static func item(for slot: WidgetSlot) -> CountdownItem {
        itemWithSource(for: slot).0
    }

    /// 照片写入所有可写目录；返回是否至少一处成功
    @discardableResult
    static func savePhoto(_ data: Data, for slot: WidgetSlot) -> Bool {
        var ok = false
        for dir in writableDirs {
            do {
                try data.write(to: dir.appendingPathComponent("photo.\(slot.rawValue).img"), options: .atomic)
                ok = true
            } catch { }
        }
        return ok
    }

    static func photoData(for slot: WidgetSlot) -> Data? {
        for dir in writableDirs {
            let u = dir.appendingPathComponent("photo.\(slot.rawValue).img")
            if FileManager.default.fileExists(atPath: u.path),
               let d = try? Data(contentsOf: u), !d.isEmpty {
                return d
            }
        }
        return nil
    }

    static func clearPhoto(for slot: WidgetSlot) {
        for dir in writableDirs {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent("photo.\(slot.rawValue).img"))
        }
        defaults?.removeObject(forKey: "photo.\(slot.rawValue)")
    }

    /// 心跳：App 每次启动写一遍，让小组件能判断"App 这一侧的通道通不通"
    static func writeHeartbeat() {
        let ts = String(Date().timeIntervalSince1970)
        if let u = defaults { u.set(ts, forKey: "heartbeat") }
        for dir in writableDirs {
            try? Data(ts.utf8).write(to: dir.appendingPathComponent("heartbeat.txt"), options: .atomic)
        }
    }

    /// 三条通道各自是否留下了心跳
    static func channelFlags() -> (b: Bool, e: Bool, m: Bool, f: Bool, d: Bool) {
        let fm = FileManager.default
        var b = false, e = false, m = false, f = false, d = false
        b = fm.fileExists(atPath: bundleStoreDir.appendingPathComponent("heartbeat.txt").path)
        if let ed = extensionStoreDir(create: false) {
            e = fm.fileExists(atPath: ed.appendingPathComponent("heartbeat.txt").path)
        }
        if let md = mediaURL {
            m = fm.fileExists(atPath: md.appendingPathComponent("heartbeat.txt").path)
        }
        if let c = containerURL {
            f = fm.fileExists(atPath: c.appendingPathComponent("heartbeat.txt").path)
        }
        d = defaults?.string(forKey: "heartbeat") != nil
        return (b, e, m, f, d)
    }

    static func reloadTimelines() {
        // WidgetKit 有时会忽略单次请求，连续打几次更稳
        WidgetCenter.shared.reloadTimelines(ofKind: "LoveTimeWidget")
        WidgetCenter.shared.reloadAllTimelines()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            WidgetCenter.shared.reloadTimelines(ofKind: "LoveTimeWidget")
            WidgetCenter.shared.reloadAllTimelines()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
            WidgetCenter.shared.reloadTimelines(ofKind: "LoveTimeWidget")
        }
    }

    static func shortPath(_ p: String) -> String {
        p.split(separator: "/").suffix(2).joined(separator: "/")
    }

    /// 诊断：三条通道逐个报告
    static func diagnosis() -> [String] {
        var lines: [String] = []
        lines.append("B bundle: " + (bundleURL != nil ? "可写" : "不可用"))
        lines.append("E 扩展容器: " + (extURL != nil ? "可写" : "不可用"))
        lines.append("M 兜底目录: " + (mediaURL != nil ? "✅ 可写" : "❌ 不可用"))
        if let c = containerURL {
            lines.append("F App Group: ✅ \(shortPath(c.path))")
        } else {
            lines.append("F App Group: ❌ nil")
        }
        lines.append("D defaults: " + (defaults != nil ? "对象可用" : "nil"))
        for slot in WidgetSlot.allCases {
            let (it, src) = itemWithSource(for: slot)
            let photo = photoData(for: slot).map { "\($0.count / 1024)KB" } ?? "无"
            lines.append("\(slot.rawValue): [\(src)] 标题「\(it.title)」照片 \(photo)")
        }
        return lines
    }
}
