import SwiftUI
import Combine
import WebKit
import AVKit
import MediaPlayer
import UniformTypeIdentifiers
import LilacShared

struct PlayerControls: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var library: LibraryStore
    @ObservedObject var engine: MPVEngine
    let seek: Double
    let title: String
    let episode: String
    let canPrevious: Bool
    let canNext: Bool
    let back: () -> Void
    let previous: () -> Void
    let next: () -> Void
    let settings: () -> Void
    let chapter: OfflineChapter?
    let skipChapter: () -> Void
    let adjustSubtitle: (Double) -> Void
    let pictureInPicture: () async -> String?
    let pipSupported: Bool
    let pipActive: Bool
    let screenshot: () async -> String
    var subtitleOffset = 0.0
    let keyboardEnabled: Bool
    var toast: EpisodePlayerModel.Toast? = nil
    /// Opens the 회차 panel; nil when the work has one episode.
    var episodes: (() -> Void)? = nil
    var animeID = ""
    var autoPlayCountdown: Int? = nil
    var autoPlayNextTitle: String = ""
    var cancelAutoPlay: () -> Void = {}
    var playAutoPlayNow: () -> Void = {}
    var preview: SeekPreview? = nil
    var previewVideo: () -> SubtitleAutoSync.Video? = { nil }
    @GestureState private var holdingSpeed = false
    @State private var holdActive = false
    @State private var holdReleased = Date.distantPast
    @State private var dragging = false
    @State private var value = 0.0
    @State private var visible = true
    @State private var locked = false
    @State private var interaction = UUID()
    @State private var feedback = ""
    @State private var seekHint: PlayerSeekHint?
    @State private var takingScreenshot = false
    private var windowInsets: UIEdgeInsets { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first(where: \.isKeyWindow)?.safeAreaInsets ?? .zero }
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                HStack(spacing: 0) {
                    tapZone(-seek)
                    tapZone(0)
                    tapZone(seek)
                }
                if visible && !locked {
                    LinearGradient(colors: [.black.opacity(0.55), .clear, .black.opacity(0.5)], startPoint: .top, endPoint: .bottom).allowsHitTesting(false)
                    VStack(spacing: 0) {
                        HStack(spacing: 10) {
                            control("arrow.left", label: "뒤로", action: back)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                                Text(episode).font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                            }.padding(.horizontal, 12).padding(.vertical, 8).background(.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 14))
                            Spacer(minLength: 0)
                            control(pipActive ? "pip.exit" : "pip.enter", label: pipActive ? "PiP 닫기" : "자막과 함께 PiP", enabled: pipSupported) {
                                Task { if let message = await pictureInPicture() { flash(message) } }
                            }
                            if let episodes { control("list.bullet", label: "회차 목록", action: episodes) }
                            control("gearshape", label: "플레이어 설정", action: settings)
                        }
                        Spacer(minLength: 4)
                        HStack(spacing: 12) {
                            control("backward.end.fill", label: "이전 회차", enabled: canPrevious, action: previous)
                            control("backward.fill", label: "\(Int(seek))초 뒤로") { engine.skip(-seek) }
                            Button { engine.toggle(); touch() } label: {
                                Image(systemName: engine.paused ? "play.fill" : "pause.fill").font(.system(size: 30)).foregroundStyle(.black)
                                    .frame(width: 64, height: 64).background(.white.opacity(0.92), in: Circle())
                            }.accessibilityLabel(engine.paused ? "재생" : "일시정지")
                            control("forward.fill", label: "\(Int(seek))초 앞으로") { engine.skip(seek) }
                            control("forward.end.fill", label: "다음 회차", enabled: canNext, action: next)
                        }
                        Spacer(minLength: 4)
                        HStack(spacing: 8) {
                            HStack(spacing: 8) {
                                Text(clock(dragging ? value : engine.position)).monospacedDigit()
                                Slider(value: Binding(get: { dragging ? value : min(max(engine.position, 0), max(engine.duration, 1)) }, set: { value = $0; if dragging { preview?.show($0, duration: engine.duration, video: previewVideo()) } }),
                                    in: 0...max(engine.duration, 1), onEditingChanged: { editing in
                                        if editing { value = engine.position; preview?.show(value, duration: engine.duration, video: previewVideo()) }; dragging = editing
                                        if !editing { preview?.hide(); engine.seekByViewer(value) }; touch()
                                    }).tint(LilacStyle.accent)
                                    // The picture at the place being dragged to, over the bar (desktop seek bar preview).
                                    .overlay(alignment: .bottomLeading) {
                                        if dragging, let preview, engine.duration > 0 {
                                            GeometryReader { bar in
                                                let half: CGFloat = 92, x = bar.size.width * min(max(value / engine.duration, 0), 1)
                                                SeekPreviewBubble(preview: preview, time: clock(value))
                                                    .position(x: min(max(x, half), max(half, bar.size.width - half)), y: -70)
                                            }
                                        }
                                    }
                                Text(clock(engine.duration)).monospacedDigit().foregroundStyle(.white.opacity(0.65))
                            }.font(.system(size: 11)).padding(.horizontal, 12).padding(.vertical, 2)
                                .background(.black.opacity(0.52), in: RoundedRectangle(cornerRadius: 20))
                            control("camera", label: "스크린샷", enabled: !takingScreenshot) { takeScreenshot() }
                            control("lock.fill", label: "화면 잠금") { locked = true; visible = false }
                        }
                    }.padding(.horizontal, max(24, max(geometry.safeAreaInsets.leading, max(windowInsets.left, windowInsets.right)))).padding(.top, max(14, max(geometry.safeAreaInsets.top, windowInsets.top))).padding(.bottom, max(14, max(geometry.safeAreaInsets.bottom, windowInsets.bottom)))
                }
                if locked {
                    VStack { Spacer(); HStack { Spacer(); control("lock.open.fill", label: "잠금 해제") { locked = false; visible = true } }.padding(18) }
                }
                if !feedback.isEmpty { Text(feedback).font(.headline).multilineTextAlignment(.center).padding(14).background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 22)).padding(.horizontal, 24).allowsHitTesting(false) }
                if let hint = seekHint, !locked {
                    VStack(spacing: 2) {
                        if let seconds = hint.seconds {
                            Text("\(seconds > 0 ? "+" : "−")\(Int(abs(seconds)))초")
                                .font(.system(size: 18, weight: .bold))
                        }
                        Text(clock(hint.target)).font(.system(size: 12)).monospacedDigit().foregroundStyle(.white.opacity(0.8))
                    }
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 16))
                    .frame(maxWidth: .infinity, maxHeight: .infinity,
                           alignment: hint.seconds.map { $0 < 0 ? .leading : .trailing } ?? .center)
                    .padding(.horizontal, geometry.size.width * 0.12)
                    .allowsHitTesting(false).accessibilityIdentifier("keyboard-seek-hint")
                }
                if engine.buffering { ProgressView().tint(.white).allowsHitTesting(false) }
                if engine.speedBoosted { VStack { Text("2배속").font(.headline).padding(.horizontal, 18).padding(.vertical, 8).background(.black.opacity(0.75), in: Capsule()).accessibilityIdentifier("speed-boost"); Spacer() }.padding(.top, 72).allowsHitTesting(false) }
                if let left = autoPlayCountdown {
                    VStack { Spacer(); HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(left)초 후 다음 화").font(.system(size: 12)).foregroundStyle(.white.opacity(0.75))
                            Text(autoPlayNextTitle).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                        }
                        Spacer()
                        Button { cancelAutoPlay() } label: {
                            Text("취소").font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.85)).padding(.horizontal, 14).padding(.vertical, 9)
                        }.buttonStyle(.plain)
                        Button { playAutoPlayNow() } label: {
                            Text("지금 재생").font(.system(size: 13, weight: .semibold)).foregroundStyle(.black).padding(.horizontal, 14).padding(.vertical, 9).background(.white, in: Capsule())
                        }.buttonStyle(.plain)
                    }.padding(.horizontal, 18).padding(.vertical, 12).background(.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 16)).padding(.horizontal, 24).padding(.bottom, 90) }
                    .transition(.move(edge: .bottom).combined(with: .opacity)).accessibilityIdentifier("autoplay-countdown")
                }
                if let chapter, !locked, library.preferences.showSkipButton ?? true {
                    VStack { Spacer(); HStack { Spacer(); Button(action: skipChapter) { Label(OfflineChapter.skipLabel(chapter.type), systemImage: "forward.fill").font(.caption.bold()).padding(12).background(.black.opacity(0.65), in: Capsule()) } }.padding(.bottom, visible ? 70 : 18).padding(.trailing, 18) }
                }
            }.frame(width: geometry.size.width, height: geometry.size.height)
        }.foregroundStyle(.white).buttonStyle(.plain)
            .background {
                Group {
                    Button("") { keyboardSeek(-seek) }.keyboardShortcut(.leftArrow, modifiers: [])
                    Button("") { keyboardSeek(seek) }.keyboardShortcut(.rightArrow, modifiers: [])
                    Button("") { engine.setVolume(engine.volume + 5) }.keyboardShortcut(.upArrow, modifiers: [])
                    Button("") { engine.setVolume(engine.volume - 5) }.keyboardShortcut(.downArrow, modifiers: [])
                    Button("") { engine.toggleMute() }.keyboardShortcut("m", modifiers: [])
                    Button("", action: back).keyboardShortcut(.escape, modifiers: [])
                    Group {
                        Button("") { engine.toggleSubtitleVisibility(); flash(engine.subtitlesVisible ? "자막을 켰어요" : "자막을 껐어요") }.keyboardShortcut("c", modifiers: [])
                        Button("") { shiftSubtitle(-0.5) }.keyboardShortcut("z", modifiers: [])
                        Button("") { shiftSubtitle(0.5) }.keyboardShortcut("x", modifiers: [])
                        Button("") { if chapter != nil { skipChapter() } else { flash("지금은 건너뛸 OP/ED 구간이 아니에요") } }.keyboardShortcut("s", modifiers: [])
                        Button("") { takeScreenshot() }.keyboardShortcut("p", modifiers: [])
                        Button("") { changeSpeed(-0.25) }.keyboardShortcut("[", modifiers: [])
                        Button("") { changeSpeed(0.25) }.keyboardShortcut("]", modifiers: [])
                        Button("") { if canNext { next() } }.keyboardShortcut(.pageDown, modifiers: [])
                        Button("") { if canPrevious { previous() } }.keyboardShortcut(.pageUp, modifiers: [])
                        ForEach(0..<10) { digit in Button("") { keyboardJump(digit) }.keyboardShortcut(KeyEquivalent(Character(String(digit))), modifiers: []) }
                    }
                }.disabled(locked || !keyboardEnabled).frame(width: 0, height: 0).opacity(0).accessibilityHidden(true)
            }
            .background(SpaceHoldKeyboard(enabled: keyboardEnabled && !locked,
                began: engine.beginSpaceHold, ended: { engine.finishSpaceHold(toggle: true); touch() }, cancelled: { engine.finishSpaceHold() }).frame(width: 0, height: 0))
            .task(id: seekHint?.id) {
                guard let hint = seekHint else { return }
                do { try await Task.sleep(nanoseconds: 800_000_000) } catch { return }
                if seekHint?.id == hint.id { seekHint = nil }
            }
            .onChange(of: holdingSpeed) { holding in if !holding { endHold(); engine.finishSpaceHold() } }
            .onDisappear { engine.finishSpaceHold() }
            .task(id: interaction) {
                guard !UIShowcase.enabled, !engine.paused, !locked, !dragging else { return }
                do { try await Task.sleep(nanoseconds: 2_000_000_000) } catch { return }
                if !dragging { withAnimation(LilacMotion.animation(reduced: reduceMotion)) { visible = false } }
            }
            .onChange(of: engine.paused) { paused in if paused { visible = true }; touch() }
            .onChange(of: toast) { note in if let note { flash(note.text, seconds: 2.2) } }
    }
    private func keyboardSeek(_ seconds: Double) {
        guard let hint = PlayerSeekHint.relative(seconds, position: engine.position, duration: engine.duration, previous: seekHint) else { return }
        engine.seekByViewer(hint.target); seekHint = hint
    }
    private func keyboardJump(_ digit: Int) {
        guard let hint = PlayerSeekHint.jump(digit, duration: engine.duration) else { return }
        engine.seekByViewer(hint.target); seekHint = hint
    }
    private func shiftSubtitle(_ delta: Double) {
        adjustSubtitle(delta)
        let next = subtitleOffset + delta
        flash("자막 싱크 " + (next > 0 ? "+" : "") + String(format: "%.1f", next) + "초 (" + (next < -0.001 ? "자막이 빨리 나옴" : next > 0.001 ? "자막이 늦게 나옴" : "원래대로") + ")")
    }
    /// [ / ] step through the player's speeds (player.js SPEED_OPTIONS), not by a fixed amount.
    private func changeSpeed(_ delta: Double) {
        let speeds = [0.1, 0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75, 2, 3, 4]
        let base = UserDefaults.standard.object(forKey: "speed:" + animeID) as? Double ?? library.preferences.speed
        let at = speeds.firstIndex { abs($0 - base) < 0.001 } ?? speeds.firstIndex(of: 1)!
        let picked = speeds[max(0, min(speeds.count - 1, at + (delta > 0 ? 1 : -1)))]
        UserDefaults.standard.set(picked, forKey: "speed:" + animeID)
        engine.finishSpaceHold(); engine.setSpeed(picked)
        flash("재생 속도 " + String(format: "%.2f", picked) + "x")
    }
    private func takeScreenshot() {
        guard !takingScreenshot else { return }
        takingScreenshot = true
        Task { defer { takingScreenshot = false }; flash(await screenshot()) }
    }
    private func flash(_ text: String, seconds: Double = 1.4) {
        feedback = text
        Task { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)); if feedback == text { feedback = "" } }
    }
    /// The touch that ends a 2배속 hold is not also a tap. Its release counted as the first tap, so the next tap became a
    /// double tap that seeked ±10초 (or paused, in the middle) right after the boost.
    private var tapAllowed: Bool { !holdActive && Date().timeIntervalSince(holdReleased) > 0.6 }
    private func endHold() { if holdActive { holdActive = false; holdReleased = Date() } }
    private func tapZone(_ delta: Double) -> some View {
        Color.clear.contentShape(Rectangle()).onTapGesture(count: 2) {
            guard !locked, tapAllowed else { return }
            if delta == 0 { engine.toggle() } else { engine.skip(delta); feedback = "\(delta > 0 ? "+" : "−")\(Int(abs(delta)))초" }
            touch()
            Task { try? await Task.sleep(nanoseconds: 700_000_000); feedback = "" }
        }.onTapGesture { guard !locked, tapAllowed else { return }; withAnimation(LilacMotion.animation(reduced: reduceMotion)) { visible.toggle() }; touch() }
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.4, maximumDistance: 24)
                .sequenced(before: DragGesture(minimumDistance: 0))
                .updating($holdingSpeed) { value, state, _ in if case .second(true, _) = value { state = true } }
                .onChanged { value in
                    guard case .second(true, _) = value else { return }
                    holdActive = true
                    if !locked, keyboardEnabled { engine.boostTouchHold() }
                }
                .onEnded { _ in endHold(); engine.finishSpaceHold(); touch() })
    }
    private func icon(_ name: String, size: CGFloat = 44) -> some View {
        Image(systemName: name).font(.system(size: 19)).frame(width: size, height: size)
            .background(.black.opacity(0.48), in: Circle()).overlay(Circle().stroke(.white.opacity(0.1), lineWidth: 1))
    }
    private func control(_ name: String, label: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button { action(); touch() } label: { icon(name).opacity(enabled ? 1 : 0.3) }.disabled(!enabled).accessibilityLabel(label)
    }
    private func touch() { seekHint = nil; interaction = UUID() }
    private func clock(_ seconds: Double) -> String {
        let value = seconds.isFinite ? max(0, Int(seconds)) : 0
        return value >= 3600 ? String(format: "%d:%02d:%02d", value / 3600, value % 3600 / 60, value % 60) : String(format: "%02d:%02d", value / 60, value % 60)
    }
}
