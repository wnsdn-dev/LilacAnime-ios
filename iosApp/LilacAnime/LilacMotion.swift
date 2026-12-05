import SwiftUI

/// Desktop motion.css: 140 / 200 / 280 ms, cubic-bezier(.2, .8, .2, 1).
enum LilacMotion {
    static func animation(reduced: Bool, duration: Double = 0.2) -> Animation? {
        reduced ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: duration)
    }
}

struct LilacPressFeedback: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let pressed: Bool
    func body(content: Content) -> some View {
        content.scaleEffect(pressed && !reduced ? 0.97 : 1)
            .animation(LilacMotion.animation(reduced: reduced, duration: 0.14), value: pressed)
    }
}

struct LilacPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(LilacPressFeedback(pressed: configuration.isPressed))
    }
}

/// Enter only: outgoing pages disappear immediately, so their controls cannot intercept the new page.
struct LilacAppearMotion: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var appeared = false
    let x: CGFloat
    let y: CGFloat
    init(x: CGFloat = 0, y: CGFloat = 8) { self.x = x; self.y = y }
    func body(content: Content) -> some View {
        content.opacity(appeared || reduced ? 1 : 0)
            .offset(x: appeared || reduced ? 0 : x, y: appeared || reduced ? 0 : y)
            .onAppear { withAnimation(LilacMotion.animation(reduced: reduced, duration: 0.28)) { appeared = true } }
    }
}

/// The namespace the poster-zoom transition plays in, declared once at the app root and handed down here:
/// every tab keeps its own NavigationStack, so neither the cards nor the detail pages can share a @Namespace.
private struct LilacHeroNamespaceKey: EnvironmentKey { static let defaultValue: Namespace.ID? = nil }
extension EnvironmentValues {
    var lilacHeroNamespace: Namespace.ID? {
        get { self[LilacHeroNamespaceKey.self] }
        set { self[LilacHeroNamespaceKey.self] = newValue }
    }
}
@available(iOS 18.0, *)
private struct LilacHeroSourceBody<Content: View>: View {
    let content: Content
    let id: String
    @Environment(\.lilacHeroNamespace) private var namespace
    var body: some View {
        if let namespace { content.matchedTransitionSource(id: id, in: namespace) }
        else { content }
    }
}
@available(iOS 18.0, *)
private struct LilacHeroZoomBody<Content: View>: View {
    let content: Content
    let id: String
    @Environment(\.lilacHeroNamespace) private var namespace
    var body: some View {
        if let namespace { content.navigationTransition(.zoom(sourceID: id, in: namespace)) }
        else { content }
    }
}
extension View {
    /// The tapped poster is where the detail page zooms out of (iOS 18; earlier versions push plainly).
    @ViewBuilder func lilacHeroSource(_ id: String) -> some View {
        if #available(iOS 18.0, *) { LilacHeroSourceBody(content: self, id: id) } else { self }
    }
    /// The pushed page zooms out of the tapped poster rather than sliding in (iOS 18; earlier versions push plainly).
    @ViewBuilder func lilacHeroZoom(_ id: String) -> some View {
        if #available(iOS 18.0, *) { LilacHeroZoomBody(content: self, id: id) } else { self }
    }
}
