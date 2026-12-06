// 界面：macOS 26 Liquid Glass + 终端绿
import SwiftUI

/// 强调色：系统绿（随深浅色自动调整），终端风格
let accent = Color.green
private let mono = Font.system(.callout, design: .monospaced)

struct RootView: View {
    @EnvironmentObject var c: Controller
    @EnvironmentObject var dm: DisplayManager
    enum Page { case main, settings, display }
    @State private var page: Page = .main

    var body: some View {
        let go = { (p: Page) in withAnimation(.snappy) { page = p } }
        ZStack {
            switch page {
            case .main:
                MainView(openSettings: { go(.settings) }, openDisplay: { go(.display) })
                    .transition(.move(edge: .leading).combined(with: .opacity))
            case .settings:
                SettingsView(back: { go(.main) })
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            case .display:
                DisplayView(back: { go(.main) })
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .frame(width: 320)
        .fitToScreen()
        .onAppear { c.refresh(); dm.reload() }
    }
}

// MARK: - 主页

struct MainView: View {
    @EnvironmentObject var c: Controller
    var openSettings: () -> Void
    var openDisplay: () -> Void

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            VStack(alignment: .leading, spacing: 14) {
                HeaderCard()
                if let n = c.notice { Banner(icon: "info.circle", text: n) { c.notice = nil } }
                if c.needsRuleWarning { RuleBanner() }
                UpdateBanner()
                DurationPicker()
                ResolutionStrip(openDisplay: openDisplay)
                StatusRows()
                Footer(openSettings: openSettings)
            }
            .padding(14)
        }
    }
}

struct HeaderCard: View {
    @EnvironmentObject var c: Controller

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: !c.enabled ? "eye.slash" : (c.keepingAwake ? "eye.fill" : "eye"))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(c.enabled ? accent : .secondary)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 40, height: 40)
                    .glassEffect(.regular.tint(c.enabled ? accent.opacity(0.25) : nil), in: .circle)
                    .shadow(color: c.enabled ? accent.opacity(0.5) : .clear, radius: 8)

                VStack(alignment: .leading, spacing: 3) {
                    Text("ArgusLid").font(.headline)
                    Text(c.enabled ? "ON" : "OFF")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(c.enabled ? accent : .secondary)
                }
                Spacer()
                GeekSwitch(isOn: Binding(get: { c.enabled }, set: { c.setEnabled($0) }), size: .large)
            }

            // 状态说明单独占一行，避免被开关挤到截断
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Circle().fill(c.enabled ? accent : Color.secondary.opacity(0.5)).frame(width: 6, height: 6)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }

            if let r = c.remaining {
                VStack(alignment: .leading, spacing: 8) {
                    // 第一行：倒计时单独占一行，固定尺寸不截断
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(r.clock)
                            .font(.system(size: 28, weight: .medium, design: .monospaced))
                            .foregroundStyle(accent)
                            .contentTransition(.numericText(countsDown: true))
                            .lineLimit(1)
                            .fixedSize()
                        Text("后自动睡眠").font(.caption).foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                    }
                    // 第二行：进度条 + 延长
                    HStack(spacing: 8) {
                        ProgressBar(value: c.progress ?? 0)
                        Button("+30m") { c.extend(by: 30) }
                        Button("+1h") { c.extend(by: 60) }
                    }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                    .font(.system(.caption, design: .monospaced))
                }
            }
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
        .animation(.snappy, value: c.enabled)
        .animation(.snappy, value: c.endDate)
    }

    var subtitle: String {
        if !c.enabled { return "已关闭：合盖按系统默认行为" }
        let ext = c.keepExternalOn && System.hasExternalDisplay
        let lid = ext ? (c.lockOnLid ? "合盖锁屏，外接屏保持亮" : "合盖时外接屏保持亮")
                      : (c.lockOnLid ? "合盖熄屏并锁屏" : "合盖熄屏")
        if !c.keepingAwake { return "\(lid) · 系统正常睡眠" }
        if let e = c.endDate { return "\(lid) · \(e.formatted(date: .omitted, time: .shortened)) 前保持运行" }
        return "\(lid) · 程序一直运行"
    }
}

struct DurationPicker: View {
    @EnvironmentObject var c: Controller
    private let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title)
            LazyVGrid(columns: cols, spacing: 6) {
                ForEach(Controller.presets, id: \.self) { m in
                    Chip(title: shortLabel(m), symbol: symbol(m),
                         selected: c.durationMinutes == m) { c.selectDuration(m) }
                }
                Chip(title: "自定义", selected: c.isCustomDuration) { c.selectDuration(c.customMinutes) }
            }
            if c.isCustomDuration {
                HStack {
                    Button { c.adjustCustom(by: -15) } label: { Image(systemName: "minus").frame(width: 16) }
                    Spacer()
                    Text(durationLabel(c.customMinutes)).font(mono.weight(.medium))
                    Spacer()
                    Button { c.adjustCustom(by: 15) } label: { Image(systemName: "plus").frame(width: 16) }
                }
                .buttonStyle(.glass)
            }
            hint.font(.caption2).foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .opacity(c.enabled ? 1 : 0.55)
    }

    var title: String { "合盖后" }

    /// 「睡眠」和「一直运行」用图标，比文字更直观
    func symbol(_ m: Int) -> String? {
        switch m {
        case Controller.none: return "moon.zzz.fill"
        case 0: return "infinity"
        default: return nil
        }
    }

    /// 说明文字：图标用单色 SF Symbol，随文字颜色走，不用彩色 emoji
    var hint: Text {
        if !c.enabled { return Text("打开上方开关后生效") }
        switch c.durationMinutes {
        case Controller.none:
            return Text("\(Image(systemName: "moon.zzz.fill")) 睡眠：合盖后熄屏/锁屏，系统照常睡眠")
        case 0:
            return Text("\(Image(systemName: "infinity")) 一直运行：合盖后熄屏/锁屏，程序不停")
        default:
            return Text("合盖后继续运行 \(durationLabel(c.durationMinutes))，到点自动睡眠。点选会从现在重新计时")
        }
    }

    func shortLabel(_ m: Int) -> String {
        switch m {
        case Controller.none: return "睡眠"
        case 0: return "一直运行"
        case ..<60: return "\(m)m"
        default: return "\(m / 60)h"
        }
    }
}

/// 主面板上的分辨率快捷切换：内建屏的清晰选项一排排开，点一下就换；「更多」进入完整页面
struct ResolutionStrip: View {
    @EnvironmentObject var dm: DisplayManager
    var openDisplay: () -> Void

    var body: some View {
        if let d = dm.builtin {
            let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: min(4, max(1, d.quick.count)))
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    SectionTitle(dm.displays.count > 1 ? "分辨率 · \(d.name)" : "分辨率")
                    Spacer()
                    Button(action: openDisplay) {
                        HStack(spacing: 3) {
                            Text(dm.displays.count > 1 ? "全部显示器" : "更多")
                            Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
                        }
                        .font(.caption).foregroundStyle(.secondary)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("所有显示器、全部分辨率、恢复默认")
                }
                LazyVGrid(columns: cols, spacing: 6) {
                    ForEach(d.quick) { o in
                        Chip(title: "\(o.width)", subtitle: "×\(o.height)" + (o.isDefault ? " ·默认" : ""),
                             selected: o.id == d.currentID, compact: true) {
                            if o.id != d.currentID { dm.apply(o, on: d.id) }
                        }
                        .help("看起来像 \(o.width)×\(o.height)" + (o.isDefault ? "（默认）" : ""))
                    }
                }
                // 接了外接屏才出现：一排就能摆好位置
                if dm.builtinID != nil, let ext = dm.externals.first {
                    SectionTitle("排列 · \(ext.name)").padding(.top, 2)
                    ArrangementRow(ext: ext.id)
                }
                if let e = dm.lastError { Banner(icon: "exclamationmark.triangle", text: e) { dm.lastError = nil } }
            }
        }
    }
}

struct StatusRows: View {
    @EnvironmentObject var c: Controller

    /// 只保留电量这一行（合盖行为已经写在顶部状态行里，不再重复）
    var body: some View {
        if let b = c.battery {
            InfoRow(icon: batteryIcon(b), text: "电量 \(b.percent)%",
                    detail: (b.onBattery ? "电池" : (b.charging ? "充电中" : "电源"))
                          + (c.lowBatteryOff ? " · ≤\(c.lowBatteryThreshold)% 停止保持运行" : ""),
                    warn: b.onBattery && c.lowBatteryOff && b.percent <= c.lowBatteryThreshold + 10)
                .padding(12)
                .glassEffect(.regular, in: .rect(cornerRadius: 14))
        }
    }

    func batteryIcon(_ b: System.Battery) -> String {
        if !b.onBattery { return "powerplug" }
        switch b.percent {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }
}

struct Footer: View {
    @EnvironmentObject var c: Controller
    var openSettings: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button { System.lockScreen() } label: {
                Label("锁屏", systemImage: "lock.fill")
            }
            .buttonStyle(.glass)
            .help("立即锁屏，屏幕保持亮着显示登录界面；程序继续运行")
            Button {
                System.lockScreen()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { System.displaySleepNow() }
            } label: {
                Label("锁屏并熄屏", systemImage: "moon.fill")
            }
            .buttonStyle(.glass)
            .help("立即锁屏并熄灭所有屏幕，适合临时离开；程序继续运行")
            Spacer()
            Button(action: openSettings) { Image(systemName: "gearshape") }
                .buttonStyle(.glass).help("设置")
            Button { c.quit() } label: { Image(systemName: "power") }
                .buttonStyle(.glass).help("退出 ArgusLid（恢复正常睡眠）")
        }
    }
}

// MARK: - 设置页

struct SettingsView: View {
    @EnvironmentObject var c: Controller
    @EnvironmentObject var updater: Updater
    var back: () -> Void

    var updateStatus: String {
        switch updater.state {
        case .upToDate: return "· 已是最新"
        case .failed(let m): return "· \(m)"
        default: return updater.latestVersion.map { "· 新版本 \($0) 可用" } ?? ""
        }
    }

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Button(action: back) { Image(systemName: "chevron.left") }.buttonStyle(.glass)
                    Spacer()
                    Text("设置").font(.headline)
                    Spacer()
                    Color.clear.frame(width: 32, height: 1)
                }

                Group_("合盖时") {
                    SwitchRow(title: "立即锁屏",
                              caption: c.lockOnLid ? "合盖瞬间锁定，接着外接屏时也会锁。不影响程序运行"
                                                   : "按系统设置锁屏：\(c.systemLockDescription)",
                              isOn: $c.lockOnLid)
                    Divider().opacity(0.5)
                    SwitchRow(title: "外接显示器保持亮屏",
                              caption: c.keepExternalOn ? "接着外接屏时不熄屏，可以合盖当台式机用"
                                                        : "合盖后熄灭所有屏幕，包括外接显示器",
                              isOn: $c.keepExternalOn)
                }

                Group_("保持运行时") {
                    // 免密是定时、电池保护能自动生效的前提，放在最前
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("免密切换")
                                if c.hasRule {
                                    Text("READY").font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundStyle(accent)
                                        .padding(.horizontal, 5).padding(.vertical, 1)
                                        .overlay(Capsule().strokeBorder(accent.opacity(0.6)))
                                }
                            }
                            Text(c.hasRule ? "切换不弹密码；定时和下面的保护可自动生效"
                                           : "建议开启：否则每次切换都要输密码，定时和下面的保护也无法自动生效")
                                .font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 10)
                        if c.hasRule {
                            Button("移除") { c.removeRule() }.buttonStyle(.glass).controlSize(.small)
                        } else {
                            Button("开启") { c.setupRule() }
                                .buttonStyle(.glassProminent).tint(accent).controlSize(.small)
                        }
                    }
                    Divider().opacity(0.5)
                    SwitchRow(title: "低电量时停止", caption: "电量低于阈值时自动睡眠，防止把电耗光", isOn: $c.lowBatteryOff)
                    if c.lowBatteryOff {
                        HStack(spacing: 6) {
                            ForEach([10, 20, 30, 50], id: \.self) { v in
                                Chip(title: "\(v)%", selected: c.lowBatteryThreshold == v, compact: true) {
                                    c.lowBatteryThreshold = v
                                }
                            }
                        }
                    }
                    Divider().opacity(0.5)
                    SwitchRow(title: "拔掉电源时停止", caption: "只在插电时合盖工作", isOn: $c.offOnUnplug)
                }

                Group_("通用") {
                    SwitchRow(title: "开机自动启动", caption: nil,
                              isOn: Binding(get: { c.launchAtLogin }, set: { c.setLaunchAtLogin($0) }))
                    Divider().opacity(0.5)
                    SwitchRow(title: "自动检查更新", caption: nil, isOn: $updater.autoCheck)
                    HStack {
                        Text("版本 \(updater.currentVersion)").font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Text(updateStatus).font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button(updater.state == .checking ? "检查中…" : "检查更新") {
                            Task { await updater.check(userInitiated: true) }
                        }
                        .buttonStyle(.glass).controlSize(.small).disabled(updater.isBusy)
                    }
                }

                Text("以上设置在 ArgusLid 开启时生效；关闭时合盖完全按系统默认处理。")
                    .font(.caption2).foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)

                if let n = c.notice { Banner(icon: "info.circle", text: n) { c.notice = nil } }
            }
            .padding(14)
        }
        .onAppear { c.refreshSystemLock() }
    }
}

// MARK: - 分辨率页

struct DisplayView: View {
    @EnvironmentObject var dm: DisplayManager
    var back: () -> Void
    private let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: 3)

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Button(action: back) { Image(systemName: "chevron.left") }.buttonStyle(.glass)
                    Spacer()
                    Text("分辨率").font(.headline)
                    Spacer()
                    Color.clear.frame(width: 32, height: 1)
                }

                if dm.displays.isEmpty {
                    Banner(icon: "display.trianglebadge.exclamationmark", text: "没有检测到可调整的显示器")
                }

                ForEach(dm.displays) { d in
                    Group_(d.name) {
                        LazyVGrid(columns: cols, spacing: 6) {
                            ForEach(d.options) { o in
                                Chip(title: "\(o.width)×\(o.height)", selected: o.id == d.currentID, compact: true) {
                                    if o.id != d.currentID { dm.apply(o, on: d.id) }
                                }
                                .help(help(o))
                            }
                        }
                        HStack(spacing: 6) {
                            Text(caption(d)).font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            if let def = d.defaultOption {
                                Button("恢复默认") { dm.apply(def, on: d.id) }
                                    .buttonStyle(.glass).controlSize(.small)
                                    .disabled(def.id == d.currentID)
                            }
                        }
                        if !d.isBuiltin && dm.builtinID != nil {
                            Divider().opacity(0.5)
                            Text("相对内建屏的位置").font(.caption).foregroundStyle(.secondary)
                            ArrangementRow(ext: d.id)
                        }
                    }
                }

                SwitchRow(title: "显示全部分辨率",
                          caption: dm.showAll ? "包括非 HiDPI（文字会发虚）和其他宽高比的模式"
                                              : "只列出和系统设置一致的清晰选项",
                          isOn: $dm.showAll)
                    .padding(12)
                    .glassEffect(.regular, in: .rect(cornerRadius: 14))

                if let e = dm.lastError { Banner(icon: "exclamationmark.triangle", text: e) { dm.lastError = nil } }

                Text("越大：字越小、能放下的内容越多；越小：字越大、看得更轻松。切换立即生效，并在重启后保持。")
                    .font(.caption2).foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
            .padding(14)
        }
    }

    func caption(_ d: DisplayEntry) -> String {
        guard let def = d.defaultOption else { return "" }
        return "默认 \(def.width)×\(def.height)"
    }

    func help(_ o: ResolutionOption) -> String {
        var s = "看起来像 \(o.width)×\(o.height)"
        s += o.hiDPI ? "（HiDPI 清晰）" : "（非 HiDPI，可能发虚）"
        if o.isDefault { s += " · 默认" }
        return s
    }
}

/// 外接屏排列：左侧 / 上方 / 右侧 / 镜像 + 主屏。在这里排过的位置会被记住，下次插上自动恢复。
struct ArrangementRow: View {
    @EnvironmentObject var dm: DisplayManager
    let ext: CGDirectDisplayID
    private let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: 5)

    var body: some View {
        let current = dm.placement(of: ext)
        let main = dm.isMain(ext)
        LazyVGrid(columns: cols, spacing: 6) {
            ForEach(Placement.allCases) { p in
                Chip(title: p.title, selected: current == p, compact: true) {
                    if current != p { dm.arrange(ext, p) }
                }
                .help(p == .mirror ? "外接屏显示和内建屏一样的内容，适合投影、演示"
                                   : "外接屏放在内建屏的\(p.title)")
            }
            Chip(title: "主屏", selected: main && current != .mirror, compact: true) {
                dm.setMain(ext, !main)
            }
            .disabled(current == .mirror)
            .opacity(current == .mirror ? 0.4 : 1)
            .help(main ? "菜单栏和程序坞在外接屏上；点一下移回内建屏" : "把菜单栏和程序坞移到外接屏")
        }
    }
}

// MARK: - 组件

/// 自定义开关：玻璃轨道，开启时亮绿色并发光
struct GeekSwitch: View {
    @Binding var isOn: Bool
    enum Size { case small, large }
    var size: Size = .small

    var body: some View {
        let w: CGFloat = size == .large ? 54 : 40
        let h: CGFloat = size == .large ? 30 : 22
        let knob = h - 6

        Button { isOn.toggle() } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? AnyShapeStyle(accent.gradient) : AnyShapeStyle(Color.primary.opacity(0.12)))
                    .overlay(Capsule().strokeBorder(.white.opacity(isOn ? 0.35 : 0.15), lineWidth: 0.5))
                    .shadow(color: isOn ? accent.opacity(0.55) : .clear, radius: 6)
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1)
                    .frame(width: knob, height: knob)
                    .padding(3)
            }
            .frame(width: w, height: h)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.28, dampingFraction: 0.72), value: isOn)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(isOn ? "开" : "关")
    }
}

struct ProgressBar: View {
    let value: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.1))
                Capsule().fill(accent.gradient)
                    .frame(width: max(4, g.size.width * value))
                    .shadow(color: accent.opacity(0.5), radius: 3)
            }
        }
        .frame(height: 4)
    }
}

struct SectionTitle: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text).font(.caption.weight(.medium)).foregroundStyle(.secondary).padding(.leading, 4)
    }
}

struct Group_<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    init(_ t: String, @ViewBuilder content: () -> Content) { title = t; self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(title)
            VStack(alignment: .leading, spacing: 10) { content }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassEffect(.regular, in: .rect(cornerRadius: 14))
        }
    }
}

struct SwitchRow: View {
    let title: String
    let caption: String?
    @Binding var isOn: Bool
    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let caption {
                    Text(caption).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 10)
            GeekSwitch(isOn: $isOn)
        }
    }
}

struct Chip: View {
    let title: String
    var symbol: String? = nil      // 用 SF Symbol 代替文字（如 ∞），图形比字符更大更清楚
    var subtitle: String? = nil    // 第二行小字（如分辨率的高度）
    let selected: Bool
    var compact = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: compact ? 13 : 17, weight: selected ? .bold : .semibold))
                } else if let subtitle {
                    VStack(spacing: 0) {
                        Text(title).font(.system(.callout, design: .monospaced).weight(selected ? .semibold : .regular))
                        Text(subtitle).font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(selected ? accent.opacity(0.8) : .secondary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                } else {
                    Text(title)
                        .font(.system(compact ? .caption : .callout, design: .monospaced).weight(selected ? .semibold : .regular))
                }
            }
                .foregroundStyle(selected ? accent : .primary)
                .frame(maxWidth: .infinity)
                .frame(height: subtitle != nil ? 30 : (compact ? 14 : 20))
                .accessibilityLabel(title)
                .padding(.vertical, compact ? 5 : 8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // 玻璃材质固定不变（切换玻璃变体很耗性能，会导致卡顿）；选中态用轻量的叠加层表现
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(accent.opacity(selected ? 0.16 : 0))
        )
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(accent.opacity(selected ? 0.7 : 0), lineWidth: 1)
        )
        .animation(.easeOut(duration: 0.12), value: selected)
    }
}

struct InfoRow: View {
    let icon: String, text: String, detail: String, warn: Bool
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).frame(width: 18).foregroundStyle(warn ? .red : .secondary)
            Text(text).font(.callout)
            Spacer()
            Text(detail).font(.system(.caption, design: .monospaced)).foregroundStyle(warn ? .red : .secondary)
        }
    }
}

struct Banner: View {
    let icon: String, text: String
    var close: (() -> Void)?
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon).foregroundStyle(.secondary)
            Text(text).font(.caption).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let close {
                Button(action: close) { Image(systemName: "xmark").font(.caption2) }.buttonStyle(.borderless)
            }
        }
        .padding(10)
        .glassEffect(.regular, in: .rect(cornerRadius: 12))
    }
}

struct RuleBanner: View {
    @EnvironmentObject var c: Controller
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "key").foregroundStyle(.yellow)
            Text("设置免密后，定时和电池保护才能自动恢复睡眠").font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("设置") { c.setupRule() }.buttonStyle(.glass).controlSize(.small)
        }
        .padding(10)
        .glassEffect(.regular.tint(.yellow.opacity(0.12)), in: .rect(cornerRadius: 12))
    }
}

/// 主面板上的更新提示
struct UpdateBanner: View {
    @EnvironmentObject var updater: Updater
    var body: some View {
        if let v = updater.latestVersion {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle").foregroundStyle(accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text("新版本 \(v) 可用").font(.caption.weight(.semibold))
                    Text(detail).font(.caption2).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button(updater.isBusy ? "更新中…" : "更新") { Task { await updater.installLatest() } }
                    .buttonStyle(.glassProminent).tint(accent).controlSize(.small)
                    .disabled(updater.isBusy)
            }
            .padding(10)
            .glassEffect(.regular.tint(accent.opacity(0.10)), in: .rect(cornerRadius: 12))
        }
    }

    var detail: String {
        switch updater.state {
        case .downloading: return "正在下载…"
        case .installing: return "正在安装，马上重新打开"
        case .failed(let m): return m
        default: return "当前 \(updater.currentVersion)，更新后自动重启，合盖状态不受影响"
        }
    }
}

// MARK: - 屏幕放不下时滚动

/// 面板比屏幕还高时（例如分辨率调到很低），变成可滚动的，保证每个按钮都够得着
private struct FitToScreen: ViewModifier {
    @State private var contentHeight: CGFloat = 0
    func body(content: Content) -> some View {
        let maxH = max(300, (NSScreen.main?.visibleFrame.height ?? 900) - 24)
        ScrollView(.vertical) {
            content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(contentHeight > maxH ? .automatic : .hidden)
        .frame(height: contentHeight == 0 ? nil : min(contentHeight, maxH))
    }
}

extension View {
    func fitToScreen() -> some View { modifier(FitToScreen()) }
}
