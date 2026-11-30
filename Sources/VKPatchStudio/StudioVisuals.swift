#if os(macOS)
import SwiftUI
import AppKit

enum StudioPalette {
    static let blue = Color(red: 0.18, green: 0.43, blue: 0.94)
    static let violet = Color(red: 0.43, green: 0.28, blue: 0.88)
    static let cyan = Color(red: 0.12, green: 0.68, blue: 0.85)
    static let gradient = LinearGradient(colors: [blue, violet], startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// Static ambient light; no continuously animated whole-window blur.
struct StudioBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            Circle()
                .fill(StudioPalette.blue.opacity(scheme == .dark ? 0.24 : 0.17))
                .frame(width: 440, height: 440).blur(radius: 100)
                .offset(x: -270, y: -250)
            Circle()
                .fill(StudioPalette.violet.opacity(scheme == .dark ? 0.18 : 0.13))
                .frame(width: 360, height: 360).blur(radius: 100)
                .offset(x: 290, y: 170)
        }.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct StudioGlyph: View {
    let symbol: String
    var color: Color = StudioPalette.blue
    var size: CGFloat = 44
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [color, color.opacity(0.76)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).strokeBorder(.white.opacity(0.26)))
            .shadow(color: color.opacity(0.22), radius: 5, y: 2)
            .accessibilityHidden(true)
    }
}

struct GlassPanel: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.frame(maxWidth: .infinity, alignment: .leading)
            .background {
                let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
                if opaque { shape.fill(Color(nsColor: .controlBackgroundColor)) }
                else { shape.fill(.regularMaterial) }
            }
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.white.opacity(scheme == .dark ? 0.13 : 0.57)))
            .shadow(color: .black.opacity(scheme == .dark ? 0.15 : 0.045), radius: 8, y: 3)
    }
}

struct StudioPrimaryStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 18).padding(.vertical, 11)
            .background(StudioPalette.gradient, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.white.opacity(0.20)))
            .opacity(enabled ? (configuration.isPressed ? 0.85 : 1) : 0.40)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .shadow(color: StudioPalette.blue.opacity(enabled ? 0.24 : 0), radius: 7, y: 3)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Real completed stages only. Pulse marks the currently running stage, not
/// an invented percentage. Animation stops when work ends or Reduce Motion is on.
struct StageTrack: View {
    let done: Int
    let total: Int
    let active: Bool
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<max(1, total), id: \.self) { index in
                let finished = index < done
                let running = active && index == done
                Capsule()
                    .fill(finished ? tint : running ? tint.opacity(pulse ? 0.64 : 0.29) : Color.secondary.opacity(0.15))
                    .frame(height: 8)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: done)
        .onAppear { updatePulse() }
        .onChange(of: active) { _ in updatePulse() }
        .onChange(of: reduceMotion) { _ in updatePulse() }
        .onDisappear { pulse = false }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Выполнено этапов")
        .accessibilityValue("\(done) из \(total)")
    }
    private func updatePulse() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { pulse = false }
        if active && !reduceMotion {
            withAnimation(.easeInOut(duration: 0.95).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

struct LiveIndicator: View {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(active ? Color.green : Color.secondary.opacity(0.55)).frame(width: 7, height: 7)
            Text(active ? "В работе" : "Ожидание").font(.caption2.weight(.medium))
        }.foregroundStyle(.secondary)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(.thinMaterial, in: Capsule())
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: active)
    }
}
#endif
