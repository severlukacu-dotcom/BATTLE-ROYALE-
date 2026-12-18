import SwiftUI

struct MatchHUD: View {
    @ObservedObject var session: MatchSession
    let leave: () -> Void

    private var state: MatchState { session.readout }
    private var player: Actor { state.actors[0] }
    private var slot: WeaponSlot { player.slots[player.selected] }

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 320
            ZStack {
                ArenaView(session: session)
                    .overlay {
                        BattleReticle(overlay: session.aimOverlay, aiming: state.aiming)
                            .allowsHitTesting(false)
                    }
                    .ignoresSafeArea()
                TouchPad(kind: .look, session: session).ignoresSafeArea()
                topHUD(compact: compact)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.horizontal, 9)
                    .padding(.top, 4)
                bottomHUD(compact: compact)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 3)
                if !player.alive {
                    Text(state.config.mode.hasRespawns ? "Hồi sinh sau \(max(1, Int(ceil(player.respawn))))" : "Đang theo dõi đồng đội")
                        .font(VIPTheme.mono(13, weight: .bold))
                        .padding(12)
                        .background(VIPTheme.ink.opacity(0.88))
                        .allowsHitTesting(false)
                        .offset(y: -42)
                } else if player.parachute {
                    Text("ĐỘ CAO \(Int(player.altitude)) m")
                        .font(VIPTheme.mono(12, weight: .bold))
                        .foregroundColor(VIPTheme.mint)
                        .padding(8)
                        .background(VIPTheme.ink.opacity(0.86))
                        .allowsHitTesting(false)
                        .offset(y: -37)
                }
                if session.paused { pauseOverlay }
            }
        }
        .foregroundColor(VIPTheme.paper)
    }

    private func topHUD(compact: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            HStack(spacing: 7) {
                HUDButton(icon: "pause.fill", title: "Tạm dừng", size: 38) { session.pause() }
                HUDButton(icon: session.firstPerson ? "viewfinder" : "camera.rotate", title: session.firstPerson ? "FPS" : "TPS", size: 38) {
                    session.toggleCamera()
                }
            }
            Spacer(minLength: 0)
            VStack(spacing: 5) {
                if state.config.mode == .deathmatch {
                    statsLine("\(state.blueScore)  :  \(state.redScore)", "CÒN \(timer(Simulation.deathmatchTime - state.elapsed))")
                } else {
                    let status = state.config.mode == .training ? "\(player.kills)/12 MỤC TIÊU" : "\(state.actors.filter(\.alive).count) CÒN LẠI"
                    statsLine(status, "\(player.kills) HẠ GỤC")
                }
                if state.config.mode.battleRoyale {
                    let outside = !player.parachute && magnitude(player.position - state.zone.center) > state.zone.radius
                    let zone = state.zone
                    let label = outside ? "NGOÀI VÒNG BO" :
                        zone.stage == Zone.radii.count - 1 ? "VÒNG BO CUỐI" : "BO \(zone.stage + 1)  ·  \(timer(zone.countdown))"
                    Text(label)
                        .font(VIPTheme.mono(10, weight: .bold))
                        .foregroundColor(outside ? VIPTheme.red : VIPTheme.mint)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(VIPTheme.ink.opacity(0.84))
                }
            }
            .allowsHitTesting(false)
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 4) {
                MiniMap(state: state, arena: session.simulation.arena)
                    .frame(width: compact ? 69 : 87, height: compact ? 69 : 87)
                if !compact {
                    Text(state.config.arena.rawValue.uppercased())
                        .font(VIPTheme.mono(8))
                        .tracking(1)
                        .padding(4)
                        .background(VIPTheme.ink.opacity(0.78))
                }
            }
            .allowsHitTesting(false)
        }
    }

    private func statsLine(_ first: String, _ second: String) -> some View {
        HStack(spacing: 10) {
            Text(first).foregroundColor(VIPTheme.paper)
            Rectangle().fill(VIPTheme.muted.opacity(0.7)).frame(width: 1, height: 11)
            Text(second).foregroundColor(VIPTheme.gold)
        }
        .font(VIPTheme.mono(11, weight: .bold))
        .lineLimit(1)
        .padding(.vertical, 7)
        .padding(.horizontal, 10)
        .background(VIPTheme.ink.opacity(0.85))
        .overlay(Rectangle().strokeBorder(VIPTheme.muted.opacity(0.25)))
    }

    private func bottomHUD(compact: Bool) -> some View {
        let size: CGFloat = compact ? 44 : 47
        return HStack(alignment: .bottom, spacing: 9) {
            VStack(alignment: .leading, spacing: 4) {
                HUDButton(icon: "cross.case", title: "Hồi \(player.medkits)", size: size, tint: VIPTheme.mint) {
                    session.action(.heal)
                }
                TouchPad(kind: .joystick, session: session)
                    .frame(width: compact ? 83 : 106, height: compact ? 83 : 106)
            }
            Spacer(minLength: 0)
            VStack(spacing: 4) {
                if let pickup = session.pickup {
                    Button { session.action(.interact) } label: {
                        Label(pickup.item.title, systemImage: "hand.raised.fill")
                            .font(VIPTheme.mono(10, weight: .bold))
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .frame(minHeight: 34)
                            .foregroundColor(VIPTheme.ink)
                            .background(VIPTheme.gold)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Nhặt \(pickup.item.title)")
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 7) {
                        Text(slot.weapon.stats.name)
                            .font(VIPTheme.mono(10, weight: .bold))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Text(player.reload > 0 ? "NẠP…" : slot.weapon == .melee ? "∞" : "\(slot.ammo) / \(slot.reserve)")
                            .font(VIPTheme.mono(10, weight: .bold))
                            .foregroundColor(VIPTheme.gold)
                            .fixedSize()
                    }
                    bar(player.armor / 75, tint: VIPTheme.mint, height: 2)
                    bar(player.health / 100, tint: player.health <= 27 ? VIPTheme.red : .white, height: 4)
                }
                .padding(7)
                .frame(width: compact ? 131 : 166)
                .background(VIPTheme.ink.opacity(0.85))
                .allowsHitTesting(false)
                .accessibilityLabel("Máu \(Int(player.health)), giáp \(Int(player.armor))")
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 4) {
                    HUDButton(icon: "scope", title: "Ngắm", size: size, selected: state.aiming) { session.action(.aim) }
                    ZStack {
                        Circle().fill(VIPTheme.ink.opacity(0.80))
                        Circle().strokeBorder(VIPTheme.gold.opacity(0.83), lineWidth: 1)
                        Image(systemName: "burst.fill")
                            .font(.system(size: 22, weight: .medium))
                            .foregroundColor(VIPTheme.gold)
                            .allowsHitTesting(false)
                        TouchPad(kind: .fire, session: session)
                    }
                    .frame(width: size + 11, height: size + 11)
                }
                HStack(spacing: 4) {
                    HUDButton(icon: "arrow.up", title: player.parachute ? "Lao xuống" : "Nhảy", size: size) { session.action(.jump) }
                    HUDButton(icon: "figure.walk", title: "Ngồi", size: size, selected: player.stance == .crouching) { session.action(.crouch) }
                    HUDButton(icon: "arrow.down.to.line", title: "Nằm", size: size, selected: player.stance == .prone) { session.action(.prone) }
                }
                HStack(spacing: 4) {
                    HUDButton(icon: "arrow.clockwise", title: "Nạp đạn", size: size, selected: player.reload > 0) { session.action(.reload) }
                    HUDButton(icon: "arrow.left.arrow.right", title: "Đổi súng", size: size) { session.action(.swap) }
                }
            }
        }
    }

    private func bar(_ value: Float, tint: Color, height: CGFloat) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Rectangle().fill(VIPTheme.muted.opacity(0.24))
                Rectangle().fill(tint).frame(width: proxy.size.width * CGFloat(bounded(value, 0, 1)))
            }
        }
        .frame(height: height)
    }

    private func timer(_ seconds: Float) -> String {
        let value = max(0, Int(ceil(seconds)))
        return String(format: "%02d:%02d", value / 60, value % 60)
    }

    private var pauseOverlay: some View {
        ZStack {
            Color.black.opacity(0.70).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 11) {
                VIPMark()
                Text("Tạm dừng").font(.system(size: 30, weight: .heavy))
                GameButton(title: "Tiếp tục", icon: "play.fill", primary: true) { session.resume() }
                GameButton(title: "Lưu và về trang chính", icon: "tray.and.arrow.down", action: leave)
            }
            .padding(19)
            .frame(width: 272)
            .background(VIPTheme.panel)
            .overlay(Rectangle().strokeBorder(VIPTheme.muted.opacity(0.48)))
        }
    }
}

private struct BattleReticle: View {
    @ObservedObject var overlay: MatchAimOverlay
    let aiming: Bool

    var body: some View {
        ZStack {
            if let optic = overlay.display.optic {
                if optic == .scope {
                    lens.transition(.opacity)
                } else {
                    illuminatedMark(optic)
                }
            } else {
                crosshair
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeOut(duration: 0.10), value: overlay.display.optic == .scope)
        .accessibilityHidden(true)
    }

    private func illuminatedMark(_ optic: WeaponOptic) -> some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let unit = min(size.width, size.height) / 390
            let tint = overlay.display.blocked ? VIPTheme.gold : (optic == .reflex ? VIPTheme.mint : VIPTheme.red)
            func circle(_ radius: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                       width: 2 * radius, height: 2 * radius))
            }
            var mark = Path()
            func line(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) {
                mark.move(to: CGPoint(x: center.x + a * unit, y: center.y + b * unit))
                mark.addLine(to: CGPoint(x: center.x + c * unit, y: center.y + d * unit))
            }
            switch optic {
            case .tube:
                for sign: CGFloat in [-1, 1] {
                    line(7 * sign, 0, 22 * sign, 0)
                    line(0, 12 * sign, 0, 17 * sign)
                }
                line(-5, 9, 0, 5)
                line(0, 5, 5, 9)
            case .reflex:
                for sign: CGFloat in [-1, 1] {
                    line(6 * sign, 0, 11 * sign, 0)
                    line(11 * sign, 0, 15 * sign, -5)
                }
            case .ring:
                for quarter in 0..<4 {
                    let angle = Double(quarter) * 90
                    var arc = Path()
                    arc.addArc(center: center, radius: 19 * unit, startAngle: .degrees(angle + 10),
                               endAngle: .degrees(angle + 80), clockwise: false)
                    mark.addPath(arc)
                }
            case .compact, .scope: break
            }
            context.stroke(mark, with: .color(.black.opacity(0.8)), lineWidth: 2.6)
            context.stroke(mark, with: .color(tint), lineWidth: 1.25)
            let dot: CGFloat = overlay.display.blocked ? 2.9 : 1.9
            context.fill(circle(dot + 0.85), with: .color(.black.opacity(0.8)))
            context.fill(circle(dot), with: .color(tint))
            context.fill(circle(0.75), with: .color(.white))
        }
    }

    private var lens: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.width, size.height) * 0.43
            let aperture = CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)
            let glass = Path(ellipseIn: aperture)
            var mask = Path(CGRect(origin: .zero, size: size))
            mask.addEllipse(in: aperture)
            context.fill(mask, with: .color(Color(red: 0.022, green: 0.032, blue: 0.041).opacity(0.97)),
                         style: FillStyle(eoFill: true))
            let edge = radius * 0.067
            let rim = Path(ellipseIn: aperture.insetBy(dx: -edge, dy: -edge))
            let metal = Gradient(colors: [VIPTheme.muted.opacity(0.68), VIPTheme.panel, .black, VIPTheme.panel])
            context.stroke(rim, with: .linearGradient(metal,
                startPoint: CGPoint(x: aperture.minX, y: aperture.minY),
                endPoint: CGPoint(x: aperture.maxX, y: aperture.maxY)), lineWidth: edge * 1.84)
            context.stroke(rim, with: .color(.black.opacity(0.7)), style: StrokeStyle(lineWidth: edge, dash: [1, 3]))
            context.fill(glass, with: .radialGradient(Gradient(stops: [
                .init(color: VIPTheme.mint.opacity(0.018), location: 0),
                .init(color: VIPTheme.ink.opacity(0.037), location: 0.65),
                .init(color: VIPTheme.ink.opacity(0.64), location: 1)
            ]), center: center, startRadius: 0, endRadius: radius))
            context.stroke(glass, with: .color(VIPTheme.muted.opacity(0.53)), lineWidth: 1)
            context.stroke(Path(ellipseIn: aperture.insetBy(dx: 5, dy: 5)),
                           with: .color(Color.black.opacity(0.48)), lineWidth: 2)

            var lines = Path()
            func segment(_ x: CGFloat, _ y: CGFloat, _ endX: CGFloat, _ endY: CGFloat) {
                lines.move(to: CGPoint(x: center.x + x, y: center.y + y))
                lines.addLine(to: CGPoint(x: center.x + endX, y: center.y + endY))
            }
            for sign: CGFloat in [-1, 1] {
                segment(sign * 4, 0, sign * radius * 0.86, 0)
                segment(0, sign * 4, 0, sign * radius * 0.86)
                for tick in 1...5 {
                    let distance = CGFloat(tick) * radius * 0.105 * sign
                    let length: CGFloat = tick.isMultiple(of: 2) ? 4.8 : 2.6
                    segment(distance, -length, distance, length)
                    segment(-length, distance, length, distance)
                }
            }
            context.stroke(lines, with: .color(.black.opacity(0.87)), lineWidth: 2.4)
            context.stroke(lines, with: .color(VIPTheme.paper.opacity(0.75)), lineWidth: 0.8)
            let dot: CGFloat = overlay.display.blocked ? 2.7 : 1.6
            context.fill(Path(ellipseIn: CGRect(x: center.x-dot, y: center.y-dot, width: 2*dot, height: 2*dot)),
                         with: .color(overlay.display.blocked ? VIPTheme.gold : VIPTheme.mint))
        }
    }

    private var crosshair: some View {
        ZStack {
            if aiming {
                Circle().strokeBorder(VIPTheme.mint.opacity(0.56), lineWidth: 1)
                    .frame(width: 29, height: 29)
            }
            Rectangle().fill(Color.white.opacity(0.9)).frame(width: 10, height: 1).offset(x: -10)
            Rectangle().fill(Color.white.opacity(0.9)).frame(width: 10, height: 1).offset(x: 10)
            Rectangle().fill(Color.white.opacity(0.9)).frame(width: 1, height: 10).offset(y: -10)
            Rectangle().fill(Color.white.opacity(0.9)).frame(width: 1, height: 10).offset(y: 10)
            Circle().fill(overlay.display.blocked ? VIPTheme.gold : VIPTheme.mint)
                .frame(width: overlay.display.blocked ? 5 : 3, height: overlay.display.blocked ? 5 : 3)
        }
        .shadow(color: .black.opacity(0.8), radius: 1)
    }
}

private struct HUDButton: View {
    let icon: String
    let title: String
    let size: CGFloat
    var selected = false
    var tint: Color = VIPTheme.paper
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.system(size: 13, weight: .semibold))
                Text(title).font(.system(size: 7, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.65)
            }
            .padding(2)
            .frame(width: size, height: size)
            .foregroundColor(selected ? VIPTheme.ink : tint)
            .background(RoundedRectangle(cornerRadius: 7).fill(selected ? VIPTheme.mint : VIPTheme.ink.opacity(0.86)))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(VIPTheme.muted.opacity(0.48)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

private struct MiniMap: View {
    let state: MatchState
    let arena: Arena

    var body: some View {
        Canvas { context, size in
            let scale = size.width / CGFloat(Arena.halfWidth * 2)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            func project(_ point: Point) -> CGPoint {
                CGPoint(x: center.x + CGFloat(point.x) * scale, y: center.y + CGFloat(point.y) * scale)
            }
            let bounds = CGRect(origin: .zero, size: size)
            context.fill(Path(bounds), with: .color(VIPTheme.ink.opacity(0.90)))
            let road = Path(CGRect(x: center.x - 1.5, y: 2, width: 3, height: size.height - 4))
            context.fill(road, with: .color(VIPTheme.muted.opacity(0.24)))
            for site in arena.sites {
                let point = project(site)
                context.fill(Path(CGRect(x: point.x - 3, y: point.y - 3, width: 6, height: 6)),
                             with: .color(VIPTheme.muted.opacity(0.53)))
            }
            if state.config.mode.battleRoyale {
                let point = project(state.zone.center)
                let radius = CGFloat(state.zone.radius) * scale
                let ring = Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: 2 * radius, height: 2 * radius))
                context.stroke(ring, with: .color(VIPTheme.mint), lineWidth: 1)
            }
            for actor in state.actors where actor.id != 0 && actor.team == 0 && actor.alive {
                let point = project(actor.position)
                context.fill(Path(ellipseIn: CGRect(x: point.x - 2, y: point.y - 2, width: 4, height: 4)), with: .color(VIPTheme.mint))
            }
            let player = state.actors[0]
            let point = project(player.position)
            let forward = facing(player.viewYaw)
            let right = Point(-forward.y, forward.x)
            let tip = CGPoint(x: point.x + CGFloat(forward.x) * 5, y: point.y + CGFloat(forward.y) * 5)
            var arrow = Path()
            arrow.move(to: tip)
            for sign: Float in [-1, 1] {
                let end = right * sign * 3 - forward * 3
                arrow.addLine(to: CGPoint(x: point.x + CGFloat(end.x), y: point.y + CGFloat(end.y)))
            }
            arrow.closeSubpath()
            context.fill(arrow, with: .color(VIPTheme.gold))
        }
        .clipped()
        .overlay(Rectangle().strokeBorder(VIPTheme.muted.opacity(0.72)))
        .accessibilityLabel("Bản đồ mini")
    }
}
