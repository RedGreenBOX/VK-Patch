#if os(macOS)
import SwiftUI
import PatchCore

struct StudioJournalView: View {
    let lines: [JournalLine]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var follow: Bool
    let animate: Bool
    let showTimestamps: Bool
    var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                HStack {
                    Label("Полный журнал", systemImage: "list.bullet.rectangle").font(.caption2)
                    Spacer()
                    Button {
                        follow.toggle()
                        if follow { proxy.scrollTo("end", anchor: .bottom) }
                    } label: {
                        Label(follow ? "Автопрокрутка" : "Прокрутка вручную", systemImage: follow ? "arrow.down.to.line" : "pause.circle")
                            .font(.caption2)
                    }.buttonStyle(.borderless)
                }.padding(.horizontal, 10).padding(.vertical, 6).foregroundStyle(.secondary)
                Divider()
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        if lines.isEmpty {
                            Text("Выберите APK и начните обработку.").font(.caption).foregroundStyle(.secondary).padding(10)
                        }
                        ForEach(lines) { line in
                            row(line).transition(.opacity.combined(with: .offset(y: 3)))
                        }
                        Color.clear.frame(height: 1).id("end")
                    }.padding(9)
                }
                .onChange(of: lines.count) { count in
                    guard follow else { return }
                    if reduceMotion || !animate || count > 1000 { proxy.scrollTo("end", anchor: .bottom) }
                    else { withAnimation(.easeOut(duration: 0.18)) { proxy.scrollTo("end", anchor: .bottom) } }
                }
                .onAppear { if follow { proxy.scrollTo("end", anchor: .bottom) } }
                .onChange(of: follow) { enabled in if enabled { proxy.scrollTo("end", anchor: .bottom) } }
                .animation(reduceMotion || !animate || lines.count > 1000 ? nil : .easeOut(duration: 0.18), value: lines.count)
            }
        }
    }
    private func row(_ line: JournalLine) -> some View {
        HStack(alignment: .top, spacing: 7) {
            if showTimestamps {
                Text(line.timestamp, format: .dateTime.hour().minute().second())
                    .font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
                    .monospacedDigit().frame(minWidth: 50, alignment: .leading)
            }
            Image(systemName: symbol(line.level)).foregroundStyle(tint(line.level))
                .font(.system(size: 10, weight: .semibold)).frame(width: 14)
            Text(line.text.isEmpty ? " " : line.text)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(line.level == .error ? Color.red : Color.primary)
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.vertical, 3).padding(.horizontal, 5)
            .background(tint(line.level).opacity(line.level == .info ? 0 : 0.065), in: RoundedRectangle(cornerRadius: 5))
    }
    private func symbol(_ level: JournalLine.Level) -> String {
        switch level {
        case .stage: return "arrow.right.circle.fill"
        case .info: return "circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.circle.fill"
        case .success: return "checkmark.circle.fill"
        }
    }
    private func tint(_ level: JournalLine.Level) -> Color {
        switch level {
        case .stage: return StudioPalette.blue
        case .info: return .secondary
        case .warning: return .orange
        case .error: return .red
        case .success: return .green
        }
    }
}
#endif
