import SwiftUI
import AppKit

struct VisualEffectBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .vibrantDark)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.state = .active
    }
}

struct HUDView: View {
    @ObservedObject var store: CheatStore
    var onClose: () -> Void

    var body: some View {
        ZStack {
            VisualEffectBlur()
            Color.black.opacity(0.42)

            VStack(spacing: 0) {
                headerBar
                Divider().overlay(Color.white.opacity(0.12))

                if let toast = store.toast {
                    toastBanner(toast)
                        .padding(.horizontal, 14)
                        .padding(.top, 10)
                }

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            if let game = store.currentGame {
                                if game.isOcarinaOfTimeRemake {
                                    ootOneShotSection(proxy: proxy)
                                }
                                persistentCheatsSection
                            } else {
                                emptyLibraryState
                            }
                        }
                        .padding(14)
                    }
                    .onChange(of: store.selectedNavIndex) { _, newIdx in
                        let items = store.navItems
                        if items.indices.contains(newIdx) {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                proxy.scrollTo(items[newIdx].id, anchor: .center)
                            }
                        }
                    }
                }

                Divider().overlay(Color.white.opacity(0.12))
                footerBar
            }
        }
        .frame(width: 450, height: 600)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 1)
        )
        .environment(\.colorScheme, .dark)
    }

    // MARK: - Header

    private var headerBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "gamecontroller.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.cyan)

                Text("S2Arm 游戏内金手指面板")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)

                Text("L3+R3 / ⌥Z")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.cyan)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.cyan.opacity(0.16), in: Capsule())

                Spacer()

                Button {
                    store.reloadGames()
                    store.showToast("已重新扫描金手指目录", kind: .info, duration: 1.8)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help("刷新金手指列表")

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help("收起面板（不中断游戏焦点）")
            }

            if store.games.count > 1 {
                Picker("当前游戏", selection: $store.selectedGameID) {
                    ForEach(store.games) { g in
                        Text("\(g.id == store.runningGameID ? "▶ " : "")\(g.name) (\(g.id))").tag(g.id)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
            } else if let game = store.currentGame {
                HStack(spacing: 6) {
                    Text("\(game.id == store.runningGameID ? "▶ " : "")\(game.name)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                    Spacer()
                    if !game.buildID.isEmpty {
                        Text("BID: \(game.buildID)")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(Color.white.opacity(0.04))
    }

    // MARK: - Toast

    private func toastBanner(_ toast: ToastMessage) -> some View {
        let tint: Color = {
            switch toast.kind {
            case .success: return .green
            case .warning: return .orange
            case .info: return .cyan
            }
        }()

        return HStack(spacing: 8) {
            Circle()
                .fill(tint)
                .frame(width: 7, height: 7)
            Text(toast.text)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(tint.opacity(0.38), lineWidth: 0.8)
        )
    }

    // MARK: - OoT Remake Dedicated One-Shot Section

    private func ootOneShotSection(proxy: ScrollViewProxy) -> some View {
        let isRupeeSelected = isNavSelected(.ootRupeeInjector)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("单次手动触发（写入一次即自动断开，零后台刷写）", systemImage: "bolt.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.yellow)
                Spacer()
            }

            // Rupee Injector Card
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "diamond.fill")
                        .foregroundStyle(.green)
                        .font(.system(size: 13))
                    Text("卢比单次修改")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Spacer()

                    HStack(spacing: 4) {
                        stepButton("-50") { store.adjustRupeeTarget(delta: -50) }
                        stepButton("-10") { store.adjustRupeeTarget(delta: -10) }

                        Text("\(store.rupeeTarget)")
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                            .foregroundStyle(.green)
                            .frame(minWidth: 50)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 6))

                        stepButton("+10") { store.adjustRupeeTarget(delta: 10) }
                        stepButton("+50") { store.adjustRupeeTarget(delta: 50) }
                    }
                }

                // Wallet Preset Pills
                HStack(spacing: 6) {
                    ForEach(OoTRemakePresets.rupeeWalletTiers, id: \.value) { tier in
                        let active = store.rupeeTarget == tier.value
                        Button {
                            store.rupeeTarget = tier.value
                        } label: {
                            Text(tier.label)
                                .font(.system(size: 10.5, weight: active ? .bold : .medium))
                                .foregroundStyle(active ? .black : .white.opacity(0.85))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .background(
                                    active ? Color.green : Color.white.opacity(0.08),
                                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Button {
                    selectNav(.ootRupeeInjector)
                    store.fireOoTRupeeOneShot()
                } label: {
                    HStack(spacing: 6) {
                        if store.isFiringOneShot {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "bolt.circle.fill")
                                .font(.system(size: 14, weight: .bold))
                        }
                        Text(store.isFiringOneShot ? "正在同步到游戏内存…" : "立即写入 \(store.rupeeTarget) 卢比（仅触发一次）")
                            .font(.system(size: 12.5, weight: .bold))
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(
                        store.isFiringOneShot ? Color.gray : Color.cyan,
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
                .disabled(store.isFiringOneShot)
            }
            .padding(11)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(isRupeeSelected ? Color.cyan : Color.white.opacity(0.1), lineWidth: isRupeeSelected ? 1.6 : 0.8)
            )
            .id(NavItem.ootRupeeInjector.id)

            // Consumables One-Shot Section
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    store.showAmmoSection.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: store.showAmmoSection ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                        Text("已解锁消耗品单次补满（点按即补，不留后台循环）")
                            .font(.system(size: 11, weight: .semibold))
                        Spacer()
                    }
                    .foregroundStyle(.white.opacity(0.75))
                }
                .buttonStyle(.plain)

                if store.showAmmoSection {
                    VStack(spacing: 5) {
                        ForEach(OoTRemakePresets.ammoItems) { item in
                            let nav = NavItem.ootAmmo(item)
                            let selected = isNavSelected(nav)
                            HStack(spacing: 8) {
                                Image(systemName: item.icon)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.cyan)
                                    .frame(width: 18)

                                Text(item.title)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.white)

                                Text("(\(item.subtitle))")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.55))

                                Spacer()

                                Button {
                                    selectNav(nav)
                                    store.fireOoTAmmoOneShot(item)
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "bolt.fill")
                                            .font(.system(size: 10))
                                        Text("单次补满")
                                            .font(.system(size: 11, weight: .semibold))
                                    }
                                    .foregroundStyle(.cyan)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(Color.cyan.opacity(0.16), in: RoundedRectangle(cornerRadius: 6))
                                }
                                .buttonStyle(.plain)
                                .disabled(store.isFiringOneShot)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(selected ? Color.cyan : Color.clear, lineWidth: 1.4)
                            )
                            .id(nav.id)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Persistent Cheats Section

    private var persistentCheatsSection: some View {
        let visible = Set(store.cheatItems.map(\.key))
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("金手指常驻列表（同步 cheats/enabled.txt）", systemImage: "slider.horizontal.3")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer()
                Text("\(store.enabledKeys.intersection(visible).count) 项开启")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.5))
            }

            if store.cheatItems.isEmpty {
                Text("当前游戏 cheats/ 目录下暂无金手指条目。")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.vertical, 12)
            } else {
                ForEach(store.cheatSections, id: \.file) { section in
                    cheatFileSection(file: section.file, items: section.items)
                }
            }
        }
    }

    private func cheatFileSection(file: String, items: [CheatItem]) -> some View {
        let collapsed = store.collapsedFiles.contains(file)
        let usable = items.filter(\.isUsable).count
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                store.toggleFileCollapsed(file)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: collapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                    Text(fileTitle(file))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .lineLimit(1)
                    Spacer()
                    Text(usable == items.count ? "\(items.count) 条" : "\(usable) / \(items.count) 条可用")
                        .font(.system(size: 10))
                        .foregroundStyle(usable == 0 ? Color.orange.opacity(0.85) : Color.white.opacity(0.5))
                }
                .foregroundStyle(.white.opacity(0.75))
                .padding(.vertical, 3)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !collapsed {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if let folder = item.folder, index == 0 || items[index - 1].folder != folder {
                        Text(folder)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.cyan.opacity(0.8))
                            .padding(.top, index == 0 ? 0 : 4)
                    }
                    cheatRow(item)
                }
            }
        }
    }

    private func cheatRow(_ item: CheatItem) -> some View {
        let nav = NavItem.cheatToggle(item)
        let selected = isNavSelected(nav)
        let on = store.isEnabled(item)
        let rawStatus = store.statusMap[item.key]

        return HStack(spacing: 8) {
            Circle()
                .fill(statusColor(on: on, status: rawStatus))
                .frame(width: 7, height: 7)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.system(size: 12, weight: on ? .semibold : .regular))
                    .foregroundStyle(.white.opacity(item.isUsable ? 1 : 0.45))
                    .lineLimit(1)

                HStack(spacing: 6) {
                    if item.isUsable || on {
                        Text(statusDescription(on: on, status: rawStatus))
                            .font(.system(size: 10))
                            .foregroundStyle(statusColor(on: on, status: rawStatus))
                    }
                    if !item.isUsable {
                        Text("改代码 · 未编进游戏包，开了不生效")
                            .font(.system(size: 10))
                            .foregroundStyle(.orange.opacity(0.8))
                    } else if item.isCodePatch {
                        Text("· 已编进游戏")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.4))
                    }
                    if !item.exclusiveWith.isEmpty {
                        Text("· \(item.exclusiveWith.count + 1) 选 1")
                            .font(.system(size: 10))
                            .foregroundStyle(.orange.opacity(0.85))
                    }
                }
            }

            Spacer()

            if item.supportsOneShotPulse {
                Button {
                    selectNav(nav)
                    store.fireCheatItemPulse(item)
                } label: {
                    Text("⚡单次")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.yellow)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(Color.yellow.opacity(0.14), in: RoundedRectangle(cornerRadius: 5))
                }
                .buttonStyle(.plain)
                .disabled(store.isFiringOneShot)
                .help("将该指针条目触发写入一次后自动关闭")
            }

            Button {
                selectNav(nav)
                store.toggleCheat(item)
            } label: {
                Text(on ? "常驻开" : "已关")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(on ? .black : .white.opacity(0.75))
                    .frame(width: 52)
                    .padding(.vertical, 4)
                    .background(
                        on ? Color.green : Color.white.opacity(0.1),
                        in: RoundedRectangle(cornerRadius: 6)
                    )
            }
            .buttonStyle(.plain)
            .disabled(!item.isUsable && !on)   // still lets a stale switch be turned off
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.white.opacity(on ? 0.08 : 0.04), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(selected ? Color.cyan : Color.white.opacity(0.06), lineWidth: selected ? 1.5 : 0.6)
        )
        .id(nav.id)
    }

    /// "84E182F72EE1DA4F.tomvita.txt" -> "tomvita"; a bare build-id or custom name is shown as is.
    private func fileTitle(_ file: String) -> String {
        var parts = (file as NSString).deletingPathExtension.split(separator: ".").map(String.init)
        if parts.count > 1, parts[0].count == 16, parts[0].allSatisfy(\.isHexDigit) { parts.removeFirst() }
        return parts.joined(separator: ".")
    }

    private var emptyLibraryState: some View {
        VStack(spacing: 10) {
            Image(systemName: "folder.badge.questionmark")
                .font(.system(size: 28))
                .foregroundStyle(.white.opacity(0.5))
            Text("未找到 S2Arm 游戏库目录")
                .font(.system(size: 13, weight: .semibold))
            Text(store.libraryURL.path)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.white.opacity(0.5))
            Button("选择 S2Arm 目录…") {
                store.chooseLibraryFolder()
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: 6) {
            Text("手柄：↑↓选行 · ←→调卢比 · L1/R1换档 · ×确认 · ○收起（建议游戏内先按 + 暂停）")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.58))
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.03))
    }

    // MARK: - Helpers

    private func stepButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.plain)
    }

    private func isNavSelected(_ item: NavItem) -> Bool {
        let items = store.navItems
        guard items.indices.contains(store.selectedNavIndex) else { return false }
        return items[store.selectedNavIndex] == item
    }

    private func selectNav(_ item: NavItem) {
        if let idx = store.navItems.firstIndex(of: item) {
            store.selectedNavIndex = idx
        }
    }

    private func statusColor(on: Bool, status: String?) -> Color {
        guard on else { return .white.opacity(0.32) }
        guard let st = status else { return .yellow }
        if st.hasPrefix("生效中") { return .green }
        if st == "地址未就绪" || st == "关" { return .yellow }
        return .orange
    }

    private func statusDescription(on: Bool, status: String?) -> String {
        guard on else { return "未开启" }
        guard let st = status, st != "关" else { return "等待重载…" }
        return st
    }
}
