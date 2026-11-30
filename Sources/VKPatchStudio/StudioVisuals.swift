#if os(macOS)
import SwiftUI
import AppKit

enum StudioPalette {
    static let blue = Color(red: 0.18, green: 0.43, blue: 0.94)
    static let violet = Color(red: 0.43, green: 0.28, blue: 0.88)
    static let cyan = Color(red: 0.12, green: 0.68, blue: 0.85)
    static let gradient = LinearGradient(colors: [blue, violet], startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// Static ambient blur. Never blur text or animate the full backdrop.
struct StudioBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var opaque
    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            if !opaque {
                GeometryReader { geo in
                    let w = geo.size.width, h = geo.size.height
                    ZStack {
                        Ellipse()
                            .fill(StudioPalette.blue.opacity(scheme == .dark ? 0.34 : 0.23))
                            .frame(width: w * 0.72, height: h * 0.88)
                            .blur(radius: 110)
                            .position(x: w * 0.12, y: h * 0.12)
                        Ellipse()
                            .fill(StudioPalette.violet.opacity(scheme == .dark ? 0.25 : 0.17))
                            .frame(width: w * 0.76, height: h * 0.82)
                            .blur(radius: 120)
                            .position(x: w * 0.88, y: h * 0.75)
                        Ellipse()
                            .fill(StudioPalette.cyan.opacity(scheme == .dark ? 0.12 : 0.10))
                            .frame(width: w * 0.45, height: h * 0.55)
                            .blur(radius: 100)
                            .position(x: w * 0.80, y: h * 0.08)
                    }
                }
            }
        }.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Typographic brand, no separate app glyph or pill in the header.
struct StudioWordmark: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text("VK")
                .font(.system(size: 25, weight: .black))
                .tracking(-1.6)
                .foregroundStyle(LinearGradient(
                    colors: scheme == .dark ? [Color(red: 0.51, green: 0.75, blue: 1), Color(red: 0.68, green: 0.62, blue: 1)] : [StudioPalette.blue, StudioPalette.violet],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
            Text("Patch")
                .font(.system(size: 25, weight: .semibold))
                .tracking(-1.2)
                .foregroundStyle(.primary)
            Text("STUDIO")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .tracking(2.1)
                .foregroundStyle(.secondary)
                .padding(.leading, 3)
        }
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("VK Patch Studio")
    }
}

/// One borderless frosted surface for source, status, patches and journal.
struct StudioWorkspaceSurface: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content
            .background {
                let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
                if opaque { shape.fill(Color(nsColor: .controlBackgroundColor)) }
                else { shape.fill(.ultraThinMaterial) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(scheme == .dark ? 0.18 : 0.07), radius: 16, y: 5)
    }
}

/// Quiet internal hierarchy without card outlines.
struct StudioSeparator: View {
    var vertical = false
    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.09))
            .frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
            .accessibilityHidden(true)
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
            .contentShape(Rectangle())
            .background(StudioPalette.gradient, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.white.opacity(0.20)))
            .opacity(enabled ? (configuration.isPressed ? 0.85 : 1) : 0.40)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .shadow(color: StudioPalette.blue.opacity(enabled ? 0.24 : 0), radius: 7, y: 3)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Make icon-only controls clickable in the whole padded area, not only
/// where the SF Symbol has painted pixels.
extension View {
    func studioIconHitArea() -> some View {
        self.frame(minWidth: 26, minHeight: 26)
            .contentShape(Rectangle())
    }
}

/// A single semantic control for the entire row, including wrapped labels,
/// descriptions and empty space. The native switch/checkbox is visual only;
/// the outer Button is the only mouse/keyboard action (no double toggles).
struct StudioRowToggleStyle: ToggleStyle {
    var switchAppearance = false

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(alignment: .center, spacing: 8) {
                if !switchAppearance { indicator(configuration) }
                configuration.label
                    .frame(maxWidth: .infinity, alignment: .leading)
                if switchAppearance { indicator(configuration) }
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            if switchAppearance {
                Toggle(isOn: configuration.$isOn) { configuration.label }
                    .toggleStyle(.switch)
            } else {
                Toggle(isOn: configuration.$isOn) { configuration.label }
                    .toggleStyle(.checkbox)
            }
        }
    }

    @ViewBuilder private func indicator(_ configuration: Configuration) -> some View {
        if switchAppearance {
            Toggle("", isOn: configuration.$isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else {
            Toggle("", isOn: configuration.$isOn)
                .labelsHidden()
                .toggleStyle(.checkbox)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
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
            .padding(.horizontal, 4).padding(.vertical, 4)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: active)
    }
}
#endif
