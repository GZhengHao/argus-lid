// 显示器分辨率：列出每块屏幕可用的分辨率并切换（CoreGraphics 公开接口，无需额外权限）
import AppKit
import CoreGraphics

struct ResolutionOption: Identifiable, Hashable {
    let id: String
    let width: Int
    let height: Int
    let hiDPI: Bool
    let isDefault: Bool
    let mode: CGDisplayMode

    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

struct DisplayEntry: Identifiable {
    let id: CGDirectDisplayID
    let name: String
    let isBuiltin: Bool
    let options: [ResolutionOption]
    /// 和系统设置一致的清晰选项（不受「显示全部」影响），主面板快捷切换用
    let quick: [ResolutionOption]
    let currentID: String

    var current: ResolutionOption? { options.first { $0.id == currentID } }
    var defaultOption: ResolutionOption? { options.first { $0.isDefault } }
}

final class DisplayManager: ObservableObject {
    @Published private(set) var displays: [DisplayEntry] = []
    /// 显示全部分辨率（包括刘海下方的 16:10 版本和非 HiDPI 模式）
    @Published var showAll: Bool {
        didSet { UserDefaults.standard.set(showAll, forKey: "showAllResolutions"); reload() }
    }
    @Published var lastError: String?

    private var observer: NSObjectProtocol?
    private var knownExternals: Set<CGDirectDisplayID>?

    init() {
        showAll = UserDefaults.standard.bool(forKey: "showAllResolutions")
        reload()
        // 插拔显示器、分辨率被系统设置改动时自动刷新
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.reload() }
    }

    var builtin: DisplayEntry? { displays.first { $0.isBuiltin } ?? displays.first }

    func reload() {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var n: UInt32 = 0
        // 用 online 列表：镜像时被镜像的屏也要列出来
        guard CGGetOnlineDisplayList(16, &ids, &n) == .success else { displays = []; return }
        displays = ids.prefix(Int(n)).compactMap(entry).sorted { $0.isBuiltin && !$1.isBuiltin }

        // 检测新接上的外接屏（启动时已连着的不算），稍等系统自己排好后再恢复记住的排列
        let now = Set(displays.filter { !$0.isBuiltin }.map(\.id))
        if let known = knownExternals {
            let added = Array(now.subtracting(known))
            if !added.isEmpty {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                    self?.restoreLayouts(for: added.filter { CGDisplayIsOnline($0) != 0 })
                }
            }
        }
        knownExternals = now
    }

    @discardableResult
    func apply(_ option: ResolutionOption, on display: CGDirectDisplayID) -> Bool {
        lastError = nil
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { lastError = L("无法开始配置显示器", "Couldn't start display configuration"); return false }
        CGConfigureDisplayWithDisplayMode(config, display, option.mode, nil)
        let ok = CGCompleteDisplayConfiguration(config, .permanently) == .success
        if !ok { lastError = L("切换失败：该显示器不接受 \(option.width)×\(option.height)", "This display doesn't accept \(option.width)×\(option.height)") }
        reload()
        return ok
    }

    // MARK: 构建列表

    private static func key(_ m: CGDisplayMode) -> String {
        "\(m.width)x\(m.height)" + (m.pixelWidth > m.width ? "@2x" : "")
    }

    private func entry(_ id: CGDirectDisplayID) -> DisplayEntry? {
        guard let current = CGDisplayCopyDisplayMode(id) else { return nil }
        let opts = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        let all = ((CGDisplayCopyAllDisplayModes(id, opts) as? [CGDisplayMode]) ?? [])
            .filter { $0.isUsableForDesktopGUI() }

        let supportsHiDPI = all.contains { $0.pixelWidth > $0.width }
        // 默认模式（系统设置里标「默认」的那个）；没有标记时取像素最多的
        let defaultMode = all.first { $0.ioFlags & 0x4 != 0 }      // kDisplayModeDefaultFlag
            ?? all.max { $0.pixelWidth * $0.pixelHeight < $1.pixelWidth * $1.pixelHeight }
        let ratio = defaultMode.map { Double($0.width) / Double($0.height) } ?? 1.6

        // 默认只列出和系统设置一致的选项：同一宽高比、HiDPI 屏只要 HiDPI 模式
        let standard = { (m: CGDisplayMode) -> Bool in
            guard (m.pixelWidth > m.width) == supportsHiDPI else { return false }
            return abs(Double(m.width) / Double(m.height) - ratio) < 0.01
        }
        let defaultKey = defaultMode.map(Self.key)
        let build = { (modes: [CGDisplayMode]) -> [ResolutionOption] in
            var candidates = modes
            if !candidates.contains(where: { Self.key($0) == Self.key(current) }) { candidates.append(current) }
            // 同一分辨率有多个刷新率：优先和当前一致，其次最高
            var best: [String: CGDisplayMode] = [:]
            let sameAsCurrent = { (x: CGDisplayMode) in abs(x.refreshRate - current.refreshRate) < 0.5 }
            for m in candidates {
                let k = Self.key(m)
                guard let b = best[k] else { best[k] = m; continue }
                if sameAsCurrent(m) && !sameAsCurrent(b) || (sameAsCurrent(m) == sameAsCurrent(b) && m.refreshRate > b.refreshRate) {
                    best[k] = m
                }
            }
            return best.values.map { m in
                ResolutionOption(id: Self.key(m), width: m.width, height: m.height,
                                 hiDPI: m.pixelWidth > m.width, isDefault: Self.key(m) == defaultKey, mode: m)
            }
            .sorted { ($0.width, $0.height, $0.hiDPI ? 0 : 1) < ($1.width, $1.height, $1.hiDPI ? 0 : 1) }
        }
        let quick = build(all.filter(standard))
        let options = showAll ? build(all) : quick

        return DisplayEntry(id: id, name: Self.name(of: id), isBuiltin: CGDisplayIsBuiltin(id) != 0,
                            options: options, quick: quick, currentID: Self.key(current))
    }

    private static func name(of id: CGDirectDisplayID) -> String {
        let screen = NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
        }
        if let n = screen?.localizedName, !n.isEmpty { return n }
        return CGDisplayIsBuiltin(id) != 0 ? L("内建显示器", "Built-in Display") : L("外接显示器", "External Display")
    }
}
