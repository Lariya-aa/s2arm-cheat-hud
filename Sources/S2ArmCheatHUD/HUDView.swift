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
    private var localization: HUDLocalization { store.localization }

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
                                    ootOneShotSection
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

                Text(localization("hud.title"))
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
                    store.showToast(localization("toast.rescanned"), kind: .info, duration: 1.8)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help(localization("hud.reloadHelp"))
                .accessibilityLabel(localization("hud.reloadHelp"))

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help(localization("hud.closeHelp"))
                .accessibilityLabel(localization("hud.closeHelp"))
            }

            if store.games.count > 1 {
                Picker(localization("hud.currentGame"), selection: $store.selectedGameID) {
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

    private var ootOneShotSection: some View {
        let isRupeeSelected = isNavSelected(.ootRupeeInjector)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(localization("oot.oneShotTitle"), systemImage: "bolt.fill")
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
                    Text(localization("oot.rupees.title"))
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
                    .fixedSize(horizontal: true, vertical: false)
                }

                // Wallet Preset Pills
                HStack(spacing: 6) {
                    ForEach(OoTRemakePresets.rupeeWalletTiers, id: \.value) { tier in
                        let active = store.rupeeTarget == tier.value
                        Button {
                            store.rupeeTarget = tier.value
                        } label: {
                            Text(localization(tier.labelKey, tier.value))
                                .font(.system(size: 10.5, weight: active ? .bold : .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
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
                        Text(store.isFiringOneShot ? localization("oot.writing") : localization("oot.rupees.write", store.rupeeTarget))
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
                        Text(localization("oot.ammo.title"))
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

                                Text(localization(item.titleKey))
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.white)

                                Text(localization("oot.ammo.amount", Int(item.defaultAmount)))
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
                                        Text(localization("oot.ammo.refill"))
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
                Label(localization("cheat.list"), systemImage: "slider.horizontal.3")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer()
                Text(localization("cheat.enabledCount", store.enabledKeys.intersection(visible).count))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.5))
            }

            if store.cheatItems.isEmpty {
                Text(localization("cheat.empty"))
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
                    Text(usable == items.count ? localization("cheat.entryCount", items.count)
                         : localization("cheat.usableCount", usable, items.count))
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
        let status = store.displayStatus(for: item)
        let color = statusColor(status)
        let canToggle = item.isUsable || on

        return HStack(spacing: 8) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayName(using: localization))
                    .font(.system(size: 12, weight: on ? .semibold : .regular))
                    .foregroundStyle(.white.opacity(item.isUsable ? 1 : 0.45))
                    .lineLimit(1)

                HStack(spacing: 6) {
                    if item.isBuildMismatch || item.isUsable || on {
                        Text(localization.status(status))
                            .font(.system(size: 10))
                            .foregroundStyle(color)
                    }
                    if !item.isBuildMismatch && !item.isUsable {
                        Text(localization("cheat.unpacked"))
                            .font(.system(size: 10))
                            .foregroundStyle(.orange.opacity(0.8))
                    } else if item.isUsable && item.isCodePatch {
                        Text("· " + localization("cheat.packed"))
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.4))
                    }
                    if item.isUsable && !item.exclusiveWith.isEmpty {
                        Text("· " + localization("cheat.exclusive", item.exclusiveWith.count + 1))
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
                    Text(localization("cheat.oneShot"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.yellow)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(Color.yellow.opacity(0.14), in: RoundedRectangle(cornerRadius: 5))
                }
                .buttonStyle(.plain)
                .disabled(store.isFiringOneShot)
                .help(localization("cheat.oneShotHelp"))
            }

            Button {
                selectNav(nav)
                store.toggleCheat(item)
            } label: {
                Text(on ? localization("cheat.switchOn") : localization("cheat.switchOff"))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(on ? .black : .white.opacity(canToggle ? 0.75 : 0.35))
                    .frame(width: 52)
                    .padding(.vertical, 4)
                    .background(
                        on ? Color.green : Color.white.opacity(0.1),
                        in: RoundedRectangle(cornerRadius: 6)
                    )
            }
            .buttonStyle(.plain)
            .disabled(!canToggle)   // still lets a stale switch be turned off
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
            Text(localization("library.notFound"))
                .font(.system(size: 13, weight: .semibold))
            Text(store.libraryURL.path)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.white.opacity(0.5))
            Button(localization("library.chooseFolder")) {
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
            Text(localization("hud.controllerHelp"))
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.58))
                .fixedSize(horizontal: false, vertical: true)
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

    private func statusColor(_ status: String) -> Color {
        if status.hasPrefix("生效中") { return .green }
        if status == "等待生效…" || status == "地址未就绪" { return .yellow }
        if status == "关" || status == "版本不符" { return .white.opacity(0.55) }
        return .orange
    }
}
