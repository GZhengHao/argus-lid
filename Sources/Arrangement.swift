// 显示器排列：外接屏放在内建屏的左/上/右，或镜像；设主屏；按显示器记住，插上时自动恢复
// 全部用 CoreGraphics 公开接口，无需权限。
import AppKit
import CoreGraphics

enum Placement: String, CaseIterable, Identifiable {
    case left, above, right, mirror
    var id: String { rawValue }
    var title: String {
        switch self {
        case .left: return L("左侧", "Left")
        case .above: return L("上方", "Above")
        case .right: return L("右侧", "Right")
        case .mirror: return L("镜像", "Mirror")
        }
    }
}

/// 纯几何：外接屏相对内建屏（内建屏原点视为 0,0）应放的位置。上下/左右居中对齐。
/// CG 坐标系 y 轴向下，所以「上方」是负 y。
func externalOrigin(_ p: Placement, builtin b: CGSize, external e: CGSize) -> CGPoint {
    switch p {
    case .left:   return CGPoint(x: -e.width, y: ((b.height - e.height) / 2).rounded())
    case .right:  return CGPoint(x: b.width, y: ((b.height - e.height) / 2).rounded())
    case .above:  return CGPoint(x: ((b.width - e.width) / 2).rounded(), y: -e.height)
    case .mirror: return .zero
    }
}

/// 从两块屏当前的位置反推排列（不是左/上/右时返回 nil，例如放在下方或斜角）
func detectPlacement(builtin b: CGRect, external e: CGRect, mirrored: Bool) -> Placement? {
    if mirrored { return .mirror }
    if e.maxX <= b.minX { return .left }
    if e.minX >= b.maxX { return .right }
    if e.maxY <= b.minY { return .above }
    return nil
}

private struct SavedLayout: Codable { var placement: String; var externalIsMain: Bool }

extension DisplayManager {
    // MARK: 查询

    var externals: [DisplayEntry] { displays.filter { !$0.isBuiltin } }
    var builtinID: CGDirectDisplayID? { displays.first { $0.isBuiltin }?.id }

    func isMain(_ id: CGDirectDisplayID) -> Bool { CGDisplayIsMain(id) != 0 }

    func isMirrored(_ ext: CGDirectDisplayID) -> Bool {
        guard let b = builtinID else { return false }
        return CGDisplayMirrorsDisplay(ext) == b || CGDisplayMirrorsDisplay(b) == ext
    }

    func placement(of ext: CGDirectDisplayID) -> Placement? {
        guard let b = builtinID else { return nil }
        return detectPlacement(builtin: CGDisplayBounds(b), external: CGDisplayBounds(ext), mirrored: isMirrored(ext))
    }

    // MARK: 操作

    /// 把外接屏放到指定位置（或镜像）。保持当前主屏不变，并记住这块屏的排列。
    @discardableResult
    func arrange(_ ext: CGDirectDisplayID, _ p: Placement, externalIsMain: Bool? = nil) -> Bool {
        guard let b = builtinID else { return false }
        let extMain = externalIsMain ?? isMain(ext)
        lastError = nil
        var cfg: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&cfg) == .success else { lastError = L("无法开始配置显示器", "Couldn't start display configuration"); return false }

        if p == .mirror {
            // 外接屏（投影、电视）显示内建屏的内容
            CGConfigureDisplayMirrorOfDisplay(cfg, ext, b)
        } else {
            if isMirrored(ext) {
                CGConfigureDisplayMirrorOfDisplay(cfg, ext, kCGNullDirectDisplay)
                CGConfigureDisplayMirrorOfDisplay(cfg, b, kCGNullDirectDisplay)
            }
            let o = externalOrigin(p, builtin: pointSize(b), external: pointSize(ext))
            // 主屏必须在 (0,0)：谁是主屏谁就放原点，另一块按相对位置偏移
            if extMain {
                CGConfigureDisplayOrigin(cfg, ext, 0, 0)
                CGConfigureDisplayOrigin(cfg, b, Int32(-o.x), Int32(-o.y))
            } else {
                CGConfigureDisplayOrigin(cfg, b, 0, 0)
                CGConfigureDisplayOrigin(cfg, ext, Int32(o.x), Int32(o.y))
            }
        }
        let ok = CGCompleteDisplayConfiguration(cfg, .permanently) == .success
        if ok { remember(ext, p, extMain) } else { lastError = L("排列失败，请到系统设置里调整", "Arrangement failed. Try System Settings → Displays") }
        reload()
        return ok
    }

    /// 设主屏（菜单栏和程序坞所在的屏），排列位置不变
    func setMain(_ ext: CGDirectDisplayID, _ main: Bool) {
        arrange(ext, placement(of: ext) ?? .right, externalIsMain: main)
    }

    private func pointSize(_ id: CGDirectDisplayID) -> CGSize {
        if let m = CGDisplayCopyDisplayMode(id) { return CGSize(width: m.width, height: m.height) }
        return CGDisplayBounds(id).size
    }

    // MARK: 记忆：按显示器（厂商+型号+序列号）记住排列，插上时自动恢复

    private static let storeKey = "displayLayouts"

    private func identity(_ id: CGDirectDisplayID) -> String {
        "\(CGDisplayVendorNumber(id))-\(CGDisplayModelNumber(id))-\(CGDisplaySerialNumber(id))"
    }

    private func loadAll() -> [String: SavedLayout] {
        guard let d = UserDefaults.standard.data(forKey: Self.storeKey) else { return [:] }
        return (try? JSONDecoder().decode([String: SavedLayout].self, from: d)) ?? [:]
    }

    private func remember(_ ext: CGDirectDisplayID, _ p: Placement, _ main: Bool) {
        var all = loadAll()
        all[identity(ext)] = SavedLayout(placement: p.rawValue, externalIsMain: main)
        if let d = try? JSONEncoder().encode(all) { UserDefaults.standard.set(d, forKey: Self.storeKey) }
    }

    /// 新接上的外接屏：如果以前在 ArgusLid 里排过，就恢复成那样
    func restoreLayouts(for newlyConnected: [CGDirectDisplayID]) {
        let all = loadAll()
        for ext in newlyConnected {
            guard let s = all[identity(ext)], let p = Placement(rawValue: s.placement) else { continue }
            if placement(of: ext) != p || isMain(ext) != s.externalIsMain {
                arrange(ext, p, externalIsMain: s.externalIsMain)
            }
        }
    }
}
