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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var follow: Bool
    let animate: Bool
    let showTimestamps: Bool
    @State private var filter = Filter.all
    @State private var query = ""
    @State private var fontSize: CGFloat = 12

    private var visible: [JournalLine] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if filter == .all && term.isEmpty { return lines }
        return lines.filter { filter.includes($0) && (term.isEmpty || $0.text.localizedCaseInsensitiveContains(term)) }
    }

    var body: some View {
        let displayed = visible
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) {
                        filters
                        search
                        tools
                    }
                    VStack(spacing: 6) {
                        HStack(spacing: 6) { filters; tools }
                        search
                    }
                }.padding(7)
                Divider()
                HStack(spacing: 10) {
                    Text("\(displayed.count.formatted()) / \(lines.count.formatted()) строк").monospacedDigit()
                    Spacer(minLength: 0)
                    if filter != .all || !query.isEmpty {
                        Button("Сбросить фильтр") { filter = .all; query = "" }.buttonStyle(.borderless)
                    }
                    Text(follow ? "Следование за выводом" : "Ручная прокрутка")
                        .lineLimit(1)
                }.font(.caption2).foregroundStyle(.secondary).padding(.horizontal, 9).padding(.vertical, 5)
                Divider()
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        if displayed.isEmpty {
                            VStack(spacing: 7) {
                                Image(systemName: lines.isEmpty ? "terminal" : "magnifyingglass").font(.title2)
                                Text(lines.isEmpty ? "Журнал пока пуст" : "Нет подходящих строк").font(.subheadline.weight(.medium))
                                Text(lines.isEmpty ? "Выберите APK и начните обработку." : "Измените поиск или фильтр.")
                                    .font(.caption)
                            }.foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity).padding(.vertical, 36)
                        }
                        ForEach(displayed) { line in row(line) }
                        Color.clear.frame(height: 1).id("end")
                    }.padding(6)
                }
                .frame(maxHeight: .infinity)
                .layoutPriority(10)
                .onChange(of: lines.count) { count in
                    guard follow, filter == .all, query.isEmpty else { return }
                    if reduceMotion || !animate || count > 1000 { proxy.scrollTo("end", anchor: .bottom) }
                    else { withAnimation(.easeOut(duration: 0.14)) { proxy.scrollTo("end", anchor: .bottom) } }
                }
                .onAppear { if follow && filter == .all && query.isEmpty { proxy.scrollTo("end", anchor: .bottom) } }
                .onChange(of: follow) { enabled in
                    if enabled { filter = .all; query = ""; proxy.scrollTo("end", anchor: .bottom) }
                }
                .onChange(of: filter) { _ in
                    if filter != .all { follow = false }
                }
                .onChange(of: query) { value in
                    if !value.isEmpty { follow = false }
                }
            }
        }
    }

    private var filters: some View {
        Picker("Фильтр журнала", selection: $filter) {
            ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }.labelsHidden().pickerStyle(.segmented).fixedSize(horizontal: true, vertical: false)
    }

    private var search: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Поиск по журналу", text: $query).textFieldStyle(.plain)
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain)
                    .accessibilityLabel("Очистить поиск")
            }
        }.padding(5).background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5))
            .frame(minWidth: 100)
    }

    private var tools: some View {
        HStack(spacing: 5) {
            Menu {
                Button("Мелкий (11)") { fontSize = 11 }
                Button("Обычный (12)") { fontSize = 12 }
                Button("Крупный (14)") { fontSize = 14 }
                Button("Очень крупный (16)") { fontSize = 16 }
            } label: { Image(systemName: "textformat.size") }
                .menuStyle(.borderlessButton).fixedSize().help("Размер шрифта журнала")
            Button { follow.toggle() } label: {
                Image(systemName: follow ? "arrow.down.to.line" : "pause.circle")
                    .foregroundStyle(follow ? Color.accentColor : Color.secondary)
            }.buttonStyle(.borderless)
                .help(follow ? "Остановить автопрокрутку" : "Перейти к последней строке")
                .accessibilityLabel(follow ? "Остановить автопрокрутку" : "Перейти к последней строке")
        }.fixedSize()
    }

    private func row(_ line: JournalLine) -> some View {
        HStack(alignment: .top, spacing: 6) {
            if showTimestamps {
                Text(line.timestamp, format: .dateTime.hour().minute().second())
                    .font(.system(size: max(10, fontSize - 2), design: .monospaced)).foregroundStyle(.secondary)
                    .monospacedDigit().frame(minWidth: fontSize * 5, alignment: .leading)
            }
            Image(systemName: symbol(line.level)).foregroundStyle(tint(line.level))
                .font(.system(size: 10, weight: .semibold)).frame(width: 13)
                .padding(.top, 2).accessibilityHidden(true)
            Text(line.text.isEmpty ? " " : line.text)
                .font(.system(size: fontSize, design: .monospaced))
                .foregroundStyle(line.level == .error ? Color.red : Color.primary)
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.vertical, 2).padding(.horizontal, 5)
            .background(tint(line.level).opacity(line.level == .info ? (line.id.isMultiple(of: 2) ? 0.035 : 0) : 0.075),
                        in: RoundedRectangle(cornerRadius: 4))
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
