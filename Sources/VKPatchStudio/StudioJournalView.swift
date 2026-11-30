#if os(macOS)
import SwiftUI
import PatchCore

struct StudioJournalView: View {
    private enum Filter: String, CaseIterable {
        case all = "Все", stages = "Этапы", issues = "Проблемы"
        func includes(_ line: JournalLine) -> Bool {
            switch self {
            case .all: return true
            case .stages: return line.level == .stage || line.level == .success
            case .issues: return line.level == .warning || line.level == .error
            }
        }
    }

    let lines: [JournalLine]
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var follow: Bool
    let animate: Bool
    let showTimestamps: Bool
    @State private var filter = Filter.all
    @State private var query = ""
    @AppStorage("VKPatchStudio.journalFontSize") private var storedFontSize = 12
    @State private var paused = false
    @State private var jump = 0

    private var fontSize: CGFloat { CGFloat([11,12,14,16].contains(storedFontSize) ? storedFontSize : 12) }
    private var following: Bool { active && follow && !paused && filter == .all && query.isEmpty }
    private var visible: [JournalLine] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if filter == .all && term.isEmpty { return lines }
        return lines.filter { filter.includes($0) && (term.isEmpty || $0.text.localizedCaseInsensitiveContains(term)) }
    }

    var body: some View {
        let displayed = visible
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    filters.layoutPriority(1)
                    Spacer(minLength: 0)
                    tools
                }
                search
            }.padding(8)
            Divider()
            HStack(spacing: 8) {
                Text("\(displayed.count.formatted()) / \(lines.count.formatted()) строк").monospacedDigit()
                Spacer(minLength: 0)
                if filter != .all || !query.isEmpty {
                    Button { filter = .all; query = "" } label: {
                        Image(systemName: "xmark.circle").studioIconHitArea()
                    }.buttonStyle(.borderless).help("Сбросить фильтр").accessibilityLabel("Сбросить фильтр")
                }
                Circle().fill(following ? Color.green : Color.secondary.opacity(0.65)).frame(width: 6,height: 6)
                Text(following ? "Прямой эфир" : "Просмотр").lineLimit(1)
            }.font(.caption2).foregroundStyle(.secondary).padding(.horizontal, 9).padding(.vertical, 6)
            Divider()
            ZStack {
                NativeJournalView(lines: displayed, renderKey: filter.rawValue + "\u{0}" + query,
                                  active: active, following: following, animate: animate && !reduceMotion,
                                  timestamps: showTimestamps, fontSize: fontSize, jump: jump,
                                  onManualReview: { if active { paused = true } })
                if displayed.isEmpty {
                    VStack(spacing: 7) {
                        Image(systemName: lines.isEmpty ? "terminal" : "magnifyingglass").font(.title2)
                        Text(lines.isEmpty ? "Журнал пока пуст" : "Нет подходящих строк").font(.subheadline.weight(.medium))
                        Text(lines.isEmpty ? "Выберите APK и начните обработку." : "Измените поиск или фильтр.").font(.caption)
                    }.foregroundStyle(.secondary).allowsHitTesting(false)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).clipped().layoutPriority(10)
            Divider()
            HStack {
                Text("⌘C — копировать · ⌘A — всё")
                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    .truncationMode(.tail)
                    .help("Выделяйте строки мышью; ⌘C — копировать; ⌘A — выделить всё")
                Spacer(minLength: 0)
                if !following && !displayed.isEmpty {
                    Button { jumpToLatest() } label: { Image(systemName: "arrow.down.to.line").studioIconHitArea() }
                        .buttonStyle(.borderless).help("К последней строке").accessibilityLabel("К последней строке")
                }
            }.padding(.horizontal, 9).padding(.vertical, 5)
        }
        .onChange(of: active) { running in
            if running { paused = false; filter = .all; query = "" }
            // No scroll request on completion. Keep the last reading position.
        }
        .onChange(of: filter) { _ in if filter != .all { paused = true } }
        .onChange(of: query) { value in if !value.isEmpty { paused = true } }
    }

    private func jumpToLatest() {
        filter = .all; query = ""; paused = false
        if active { follow = true }
        jump += 1
    }

    private var filters: some View {
        Picker("Фильтр журнала", selection: $filter) {
            ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }.labelsHidden().pickerStyle(.segmented)
    }

    private var search: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Поиск по журналу", text: $query).textFieldStyle(.plain)
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").studioIconHitArea() }.buttonStyle(.plain)
                    .accessibilityLabel("Очистить поиск")
            }
        }.padding(5).background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5))
            .frame(minWidth: 100)
    }

    private var tools: some View {
        HStack(spacing: 5) {
            Menu {
                Button("Мелкий (11)") { storedFontSize = 11 }
                Button("Обычный (12)") { storedFontSize = 12 }
                Button("Крупный (14)") { storedFontSize = 14 }
                Button("Очень крупный (16)") { storedFontSize = 16 }
            } label: { Image(systemName: "textformat.size").studioIconHitArea() }
                .menuStyle(.borderlessButton).fixedSize().help("Размер шрифта журнала")
            Button {
                if following { paused = true }
                else { jumpToLatest() }
            } label: {
                Image(systemName: following ? "pause.circle" : "arrow.down.to.line")
                    .foregroundStyle(following ? Color.accentColor : Color.secondary)
                    .studioIconHitArea()
            }.buttonStyle(.borderless)
                .help(following ? "Остановить автопрокрутку" : "К последней строке")
                .accessibilityLabel(following ? "Остановить автопрокрутку" : "К последней строке")
        }.fixedSize()
    }

}
#endif
