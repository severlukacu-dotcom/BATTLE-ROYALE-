import SwiftUI

private enum MenuPage: String {
    case home, lobby, character, map, inventory, settings, result

    var title: String {
        switch self {
        case .home: return "Trang chính"
        case .lobby: return "Sảnh thi đấu"
        case .character: return "Chọn nhân vật"
        case .map: return "Chọn bản đồ"
        case .inventory: return "Kho trang bị"
        case .settings: return "Cài đặt"
        case .result: return "Tổng kết trận"
        }
    }
}

struct GameRoot: View {
    @ObservedObject var store: MatchStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var page: MenuPage = .home
    @State private var session: MatchSession?
    @State private var result: MatchResult?
    @State private var splash = true
    @State private var confirmNewMatch = false

    var body: some View {
        ZStack {
            if let session {
                MatchHUD(session: session) {
                    session.pause()
                    self.session = nil
                    page = .home
                }
                .id(session.simulation.state.id)
            } else {
                MenuBackdrop(prominent: page == .home && !splash)
                if splash {
                    splashView
                } else if page == .home {
                    HomeMenu(savedMode: store.saved?.config.mode, navigate: { page = $0 }, resume: resumeMatch)
                } else {
                    subpage
                }
            }
        }
        .background(VIPTheme.ink.ignoresSafeArea())
        .statusBar(hidden: true)
        .onChange(of: scenePhase) { phase in
            if phase != .active { session?.pause() }
        }
        .task {
            guard splash else { return }
            try? await Task.sleep(nanoseconds: 740_000_000)
            withAnimation(.easeOut(duration: 0.22)) { splash = false }
        }
        .confirmationDialog("Bắt đầu trận mới?", isPresented: $confirmNewMatch, titleVisibility: .visible) {
            Button("Thay thế trận đã lưu", role: .destructive) { beginMatch() }
            Button("Quay lại", role: .cancel) {}
        } message: {
            Text("Tiến độ của trận hiện có sẽ bị thay thế.")
        }
    }

    private var splashView: some View {
        VStack(spacing: 16) {
            VIPMark(size: 72)
            Text("SURVIVAL BATTLE ROYALE VIP")
                .font(VIPTheme.mono(14, weight: .bold))
                .tracking(2)
                .foregroundColor(VIPTheme.paper)
        }
        .accessibilityElement(children: .combine)
    }

    private var subpage: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button {
                    page = page == .character || page == .map ? .lobby : .home
                } label: {
                    Image(systemName: "arrow.left")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(VIPTheme.gold)
                        .frame(width: 44, height: 44)
                        .background(VIPTheme.panel)
                        .overlay(Rectangle().strokeBorder(VIPTheme.gold.opacity(0.3)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Quay lại")
                VStack(alignment: .leading, spacing: 3) {
                    Text("SURVIVAL VIP").font(VIPTheme.mono(9)).tracking(2).foregroundColor(VIPTheme.gold)
                    Text(page.title).font(.system(size: 22, weight: .bold)).foregroundColor(VIPTheme.paper)
                }
                Spacer()
                VIPMark()
            }
            .padding(.vertical, 8)
            Rectangle().fill(VIPTheme.muted.opacity(0.25)).frame(height: 1)
            switch page {
            case .lobby:
                Lobby(store: store, choose: { page = $0 }, play: {
                    if store.saved == nil { beginMatch() } else { confirmNewMatch = true }
                })
            case .character:
                HStack(alignment: .top, spacing: 14) {
                    CharacterPreview(outfit: store.config.outfit)
                        .frame(maxWidth: 410, maxHeight: .infinity)
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(Outfit.allCases) { outfit in
                                ChoiceRow(title: outfit.rawValue, detail: outfit.detail, icon: "person.crop.circle",
                                          selected: store.config.outfit == outfit) { store.config.outfit = outfit }
                            }
                        }
                    }
                    .frame(maxWidth: 370)
                }
                .padding(.vertical, 11)
            case .map:
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(ArenaID.allCases) { arena in
                            ChoiceRow(title: arena.rawValue, detail: arena.detail, icon: "map",
                                      selected: store.config.arena == arena) { store.config.arena = arena }
                        }
                    }.padding(.vertical, 14)
                }
            case .inventory:
                Armory()
            case .settings: Settings(store: store)
            case .result:
                if let result {
                    ResultsView(result: result, replay: { beginMatch() }, lobby: { page = .lobby })
                }
            case .home: EmptyView()
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: 950)
    }

    private func beginMatch() {
        let simulation = Simulation(config: store.config)
        launch(simulation)
    }

    private func resumeMatch() {
        guard let saved = store.saved else { return }
        launch(Simulation(snapshot: saved))
    }

    private func launch(_ simulation: Simulation) {
        let match = MatchSession(simulation: simulation, store: store)
        match.onFinish = { summary in
            result = summary
            session = nil
            page = .result
        }
        store.save(simulation.state)
        session = match
    }
}

private struct HomeMenu: View {
    let savedMode: PlayMode?
    let navigate: (MenuPage) -> Void
    let resume: () -> Void

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 325
            VStack(alignment: .leading, spacing: compact ? 8 : 14) {
                HStack(spacing: 9) {
                    VIPMark(size: 32)
                    Text("OFFLINE ARENA")
                        .font(VIPTheme.mono(10))
                        .tracking(2.1)
                        .foregroundColor(VIPTheme.mint)
                }
                Spacer(minLength: 1)
                VStack(alignment: .leading, spacing: 0) {
                    Text("SURVIVAL")
                        .font(.system(size: compact ? 39 : 56, weight: .black))
                        .tracking(-2.0)
                        .foregroundColor(VIPTheme.paper)
                    HStack(alignment: .center, spacing: 9) {
                        Text("BATTLE ROYALE")
                            .font(.system(size: compact ? 22 : 30, weight: .heavy))
                            .tracking(-0.45)
                        Text("VIP")
                            .font(VIPTheme.mono(13, weight: .black))
                            .tracking(1.5)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .overlay(Rectangle().strokeBorder(VIPTheme.gold, lineWidth: 1))
                    }
                    .foregroundColor(VIPTheme.gold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                }
                .accessibilityElement(children: .combine)
                VStack(alignment: .leading, spacing: 6) {
                    if savedMode != nil {
                        GameButton(title: "Tiếp tục trận", icon: "play.fill", primary: true, action: resume)
                    }
                    GameButton(title: savedMode == nil ? "Vào sảnh" : "Sảnh thi đấu", icon: "scope", primary: savedMode == nil) {
                        navigate(.lobby)
                    }
                }
                .frame(width: min(proxy.size.width * 0.53, 277))
                HStack(spacing: 15) {
                    utility("Kho đồ", "shippingbox", .inventory)
                    utility("Cài đặt", "gearshape", .settings)
                }
            }
            .padding(.vertical, compact ? 8 : 20)
            .padding(.leading, 21)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private func utility(_ title: String, _ icon: String, _ page: MenuPage) -> some View {
        Button { navigate(page) } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(VIPTheme.paper)
                .frame(minHeight: 36)
        }
        .buttonStyle(.plain)
    }
}

private struct Lobby: View {
    @ObservedObject var store: MatchStore
    let choose: (MenuPage) -> Void
    let play: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(PlayMode.allCases) { mode in
                        ChoiceRow(title: mode.rawValue, detail: detail(mode), icon: mode == .training ? "target" : "scope",
                                  selected: store.config.mode == mode) {
                            store.config.mode = mode
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    GameButton(title: store.config.outfit.rawValue, icon: "person.crop.circle") { choose(.character) }
                    GameButton(title: store.config.arena.rawValue, icon: "map") { choose(.map) }
                    Picker("Độ khó", selection: $store.config.difficulty) {
                        ForEach(Difficulty.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .tint(VIPTheme.mint)
                    .font(.system(size: 12, weight: .semibold))
                    GameButton(title: "Bắt đầu", icon: "play.fill", primary: true, action: play)
                }
                .padding(.vertical, 12)
            }
            .frame(width: 217)
        }
    }

    private func detail(_ mode: PlayMode) -> String {
        switch mode {
        case .solo: return "16 đấu thủ · Một người sống sót"
        case .duo: return "Đấu đội hai người với bạn đồng đội AI"
        case .squad: return "Đấu đội bốn người với đồng đội AI"
        case .deathmatch: return "4 đấu 4 · 20 điểm hoặc 5 phút"
        case .training: return "Thử trang bị · 12 mục tiêu"
        }
    }
}

private struct ChoiceRow: View {
    let title: String
    let detail: String
    let icon: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 17))
                    .foregroundColor(selected ? VIPTheme.gold : VIPTheme.muted)
                    .frame(width: 25)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 14, weight: .bold)).foregroundColor(VIPTheme.paper)
                    Text(detail).font(.system(size: 10)).foregroundColor(VIPTheme.muted).lineLimit(1)
                }
                Spacer(minLength: 4)
                if selected {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(VIPTheme.gold)
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 46)
            .background(VIPTheme.panel.opacity(0.91))
            .overlay(Rectangle().strokeBorder(selected ? VIPTheme.gold.opacity(0.65) : VIPTheme.muted.opacity(0.2)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct Armory: View {
    @State private var selected: Weapon = .rifle

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                WeaponPreview(weapon: selected)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                let stats = selected.stats
                Text(stats.name).font(.system(size: 19, weight: .bold)).foregroundColor(VIPTheme.paper)
                Text("ST \(Int(stats.damage))  ·  \(Int(stats.reach)) m  ·  Băng \(stats.capacity)")
                    .font(VIPTheme.mono(10)).foregroundColor(VIPTheme.muted)
            }
            .frame(maxWidth: 490, maxHeight: .infinity)
            ScrollView {
                VStack(spacing: 7) {
                    ForEach(Weapon.allCases) { weapon in
                        ChoiceRow(title: weapon.stats.name, detail: weapon.stats.code, icon: "scope",
                                  selected: selected == weapon) { selected = weapon }
                    }
                }
            }
            .frame(maxWidth: 330)
        }
        .padding(.vertical, 11)
    }
}

private struct Settings: View {
    @ObservedObject var store: MatchStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Toggle("Âm thanh", isOn: $store.preferences.audio)
                Toggle("Phản hồi rung", isOn: $store.preferences.haptics)
                Toggle("Hiệu năng 60 FPS", isOn: $store.preferences.highFrameRate)
                    .disabled(store.preferences.wantsUltra && ArenaQuality.ultraDevice != nil)
                Toggle("Ultra 4K · 30 FPS", isOn: $store.preferences.wantsUltra)
                    .disabled(ArenaQuality.ultraDevice == nil)
                Text(ArenaQuality.ultraDevice == nil
                     ? "Ultra cần iPhone có GPU A14 trở lên và tối thiểu 4 GB RAM."
                     : "Dựng hình tối đa 3840 × 2160. Game tự điều chỉnh độ phân giải theo tải GPU và trở về chế độ gốc khi máy quá nóng hoặc bật tiết kiệm pin.")
                    .font(.system(size: 10))
                    .foregroundColor(VIPTheme.muted)
                Toggle("Bắt đầu với góc nhìn FPS", isOn: $store.preferences.firstPerson)
                HStack {
                    Text("Độ nhạy camera").frame(width: 142, alignment: .leading)
                    Slider(value: $store.preferences.sensitivity, in: 0.45...1.75, step: 0.05)
                    Text(String(format: "%.2f×", store.preferences.sensitivity)).font(VIPTheme.mono(12))
                }
                if !store.history.isEmpty {
                    Divider()
                    Text("Lịch sử trận").font(.system(size: 16, weight: .bold))
                    ForEach(store.history.prefix(12)) { item in
                        HStack {
                            Text(item.mode.rawValue)
                            Spacer()
                            Text(item.outcome == .victory ? "Thắng" : "Thua")
                            Text("\(item.kills) hạ gục").frame(width: 95, alignment: .trailing)
                        }
                        .font(VIPTheme.mono(11))
                    }
                }
            }
            .padding(14)
            .background(VIPTheme.panel.opacity(0.89))
            .padding(.vertical, 10)
            .tint(VIPTheme.mint)
            .font(.system(size: 13, weight: .medium))
        }
    }
}

private struct ResultsView: View {
    let result: MatchResult
    let replay: () -> Void
    let lobby: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(result.outcome == .victory ? "CHIẾN THẮNG" : "THẤT BẠI")
                    .font(.system(size: 42, weight: .black))
                    .foregroundColor(result.outcome == .victory ? VIPTheme.gold : VIPTheme.red)
                Text("\(result.mode.rawValue)  /  \(result.arena.rawValue)")
                    .font(VIPTheme.mono(11))
                    .foregroundColor(VIPTheme.muted)
                HStack(spacing: 26) {
                    metric("\(result.kills)", "HẠ GỤC")
                    metric(String(format: "%02d:%02d", result.seconds / 60, result.seconds % 60), "THỜI GIAN")
                    if result.mode == .deathmatch { metric("\(result.blue) : \(result.red)", "ĐIỂM") }
                }
                HStack(spacing: 8) {
                    GameButton(title: "Chơi lại", icon: "arrow.clockwise", primary: true, action: replay)
                    GameButton(title: "Về sảnh", icon: "rectangle.portrait.and.arrow.right", action: lobby)
                }
                .frame(maxWidth: 370)
            }
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func metric(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value).font(VIPTheme.mono(22, weight: .bold)).foregroundColor(VIPTheme.paper)
            Text(label).font(VIPTheme.mono(9)).tracking(1).foregroundColor(VIPTheme.muted)
        }
    }
}
