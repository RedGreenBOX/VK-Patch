#if os(macOS)
import SwiftUI
import AppKit
import PatchCore

extension StudioPreferences.Appearance {
    var scheme: ColorScheme? {
        switch self { case .system: return nil; case .light: return .light; case .dark: return .dark }
    }
}

struct StudioSettingsView: View {
    private enum Section: String, CaseIterable, Identifiable {
        case general, performance, appearance, components, advanced
        var id: String { rawValue }
        var title: String {
            switch self {
            case .general: return "Основные"
            case .performance: return "Производительность"
            case .appearance: return "Внешний вид"
            case .components: return "Компоненты"
            case .advanced: return "Дополнительно"
            }
        }
        var symbol: String {
            switch self {
            case .general: return "gearshape.fill"
            case .performance: return "speedometer"
            case .appearance: return "paintbrush.pointed.fill"
            case .components: return "shippingbox.fill"
            case .advanced: return "slider.horizontal.3"
            }
        }
        var tint: Color {
            switch self {
            case .general: return .gray
            case .performance: return StudioPalette.blue
            case .appearance: return StudioPalette.violet
            case .components: return StudioPalette.cyan
            case .advanced: return .orange
            }
        }
        var subtitle: String {
            switch self {
            case .general: return "Сохранение файлов и поведение приложения"
            case .performance: return "Управление нагрузкой на Mac"
            case .appearance: return "Оформление окна и журнала"
            case .components: return "Проверка встроенного инструментария"
            case .advanced: return "Собственные инструменты и обслуживание"
            }
        }
    }

    @ObservedObject var model: Model
    var isSheet = false
    @State private var section: Section = .general
    @State private var confirmReset = false
    @State private var cleaning = false
    @State private var cleanupMessage: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var locked: Bool { model.busy || model.checkingTools }
    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Dev" }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    StudioGlyph(symbol: section.symbol, color: section.tint, size: 44)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(section.title).font(.title2.bold())
                        Text(section.subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if isSheet { Button("Готово") { dismiss() }.keyboardShortcut(.defaultAction) }
                }.padding(22)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        switch section {
                        case .general: general
                        case .performance: performance
                        case .appearance: appearance
                        case .components: components
                        case .advanced: advanced
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(22)
                }
                Divider()
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text(locked ? "Обработка выполняется; изменения ограничены." : "Настройки сохраняются автоматически.")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Text(version).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                }.padding(.horizontal, 22).padding(.vertical, 12)
            }
        }
        .background { StudioBackdrop() }
        .frame(width: 780, height: 565)
        .confirmationDialog("Восстановить настройки по умолчанию?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Сбросить настройки", role: .destructive) {
                model.preferences = StudioPreferences()
                model.resetToolChecks()
            }
            Button("Отмена", role: .cancel) {}
        } message: { Text("Ключ подписи, исходные APK, результаты и журнал не удаляются.") }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Настройки").font(.title3.bold()).padding(.horizontal, 9).padding(.bottom, 12)
            ForEach(Section.allCases) { item in
                Button {
                    if reduceMotion { section = item }
                    else { withAnimation(.easeInOut(duration: 0.18)) { section = item } }
                } label: {
                    HStack(spacing: 9) {
                        StudioGlyph(symbol: item.symbol, color: item.tint, size: 25)
                        Text(item.title).font(.subheadline.weight(section == item ? .semibold : .regular))
                        Spacer(minLength: 0)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(section == item ? StudioPalette.blue.opacity(0.13) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 9))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityAddTraits(section == item ? .isSelected : [])
            }
            Spacer()
            Divider()
            HStack(spacing: 9) {
                StudioGlyph(symbol: "checkmark.shield.fill", size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text("VK Patch Studio").font(.caption.weight(.semibold))
                    Text("Apple Silicon · \(version)").font(.caption2).foregroundStyle(.secondary)
                }
            }.padding(6)
        }.padding(13).frame(width: 216)
            .frame(maxHeight: .infinity, alignment: .topLeading)
            .background(.regularMaterial)
    }

    private func panel<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            content()
        }.padding(16).modifier(GlassPanel())
    }

    private func setting(_ title: String, detail: String, binding: Binding<Bool>) -> some View {
        Toggle(isOn: binding) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.medium))
                Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.toggleStyle(StudioRowToggleStyle(switchAppearance: true))
    }

    private var general: some View {
        VStack(alignment: .leading, spacing: 16) {
            panel("Результат обработки") {
                Picker("Сохранять APK", selection: $model.preferences.destination) {
                    Text("Рядом с исходным файлом").tag(StudioPreferences.Destination.besideSource)
                    Text("Спрашивать каждый раз").tag(StudioPreferences.Destination.ask)
                }.pickerStyle(.menu)
                Divider()
                setting("Показывать готовый APK в Finder", detail: "Открывать папку после успешной проверки подписи.",
                        binding: $model.preferences.revealResult)
                Text("Исходный APK никогда не перезаписывается.").font(.caption).foregroundStyle(.secondary)
            }.disabled(locked)
            panel("Безопасность обработки") {
                Label("Строгая проверка включена", systemImage: "checkmark.shield.fill").foregroundStyle(.green)
                Text("Несовместимые модификации не записываются. Частичная обработка доступна отдельным действием в главном окне. Подпись и целостность готового APK проверяются всегда.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var performance: some View {
        VStack(alignment: .leading, spacing: 16) {
            panel("Режим производительности") {
                Picker("Количество потоков", selection: $model.preferences.workers) {
                    Text("Авто — рекомендуется").tag(0)
                    Text("1 — минимальная нагрузка").tag(1)
                    Text("2").tag(2)
                    Text("4").tag(4)
                    Text("8").tag(8)
                    Text("12").tag(12)
                }.pickerStyle(.menu)
                Divider()
                HStack(spacing: 22) {
                    metric("Активных CPU", String(ProcessInfo.processInfo.activeProcessorCount))
                    metric("ОЗУ", "\(ProcessInfo.processInfo.physicalMemory / 1_073_741_824) ГБ")
                    metric("Макс. потоков", String(model.preferences.effectiveWorkers))
                }
                Text("Это верхний предел. Декомпиляция, анализ и пересборка адаптируют число потоков к размеру файлов и оценке доступной памяти. JVM выбирает лимит автоматически.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }.disabled(locked)
            panel("Ресурсы APK") {
                Label("Автоматический быстрый режим", systemImage: "bolt.fill").foregroundStyle(StudioPalette.blue)
                Text("Оригинальные ресурсы сохраняются без перекомпиляции. Поддерживаемые изменения AndroidManifest выполняются напрямую в бинарном XML. AAPT2 не запускается.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    private func metric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(.title2.weight(.semibold)).monospacedDigit()
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var appearance: some View {
        VStack(alignment: .leading, spacing: 16) {
            panel("Оформление") {
                Picker("Тема", selection: $model.preferences.appearance) {
                    Text("Системная").tag(StudioPreferences.Appearance.system)
                    Text("Светлая").tag(StudioPreferences.Appearance.light)
                    Text("Тёмная").tag(StudioPreferences.Appearance.dark)
                }.pickerStyle(.segmented)
                Text("Системные параметры уменьшения движения и прозрачности учитываются автоматически.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            panel("Журнал выполнения") {
                setting("Автопрокрутка", detail: "Следовать за новыми сообщениями.", binding: $model.preferences.followJournal)
                Divider()
                setting("Анимация строк", detail: "Плавное появление и прокрутка журнала.", binding: $model.preferences.animateJournal)
                Divider()
                setting("Время сообщений", detail: "Показывать время каждой строки.", binding: $model.preferences.journalTimestamps)
                Text("Полный журнал сохраняется независимо от оформления.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var components: some View {
        VStack(alignment: .leading, spacing: 16) {
            panel("Проверка работоспособности") {
                HStack {
                    Label(model.preferences.customTools == nil ? "Автоматический комплект" : "Собственные пути", systemImage: "shippingbox")
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    if model.checkingTools { ProgressView().controlSize(.small) }
                    Button(model.checkingTools ? "Проверка…" : "Проверить компоненты") { model.diagnoseTools() }
                        .buttonStyle(StudioPrimaryStyle()).disabled(locked)
                }
                Text("Проверка Java, Apktool и инструментов подписи без декомпиляции APK. AAPT2 не требуется для штатной обработки и не запускается. Никаких изменений системной защиты.")
                    .font(.caption).foregroundStyle(.secondary)
                if model.checkingTools || !model.toolChecks.isEmpty {
                    let passed = model.toolChecks.filter { $0.state == .passed }.count
                    ProgressView(value: Double(model.toolChecks.count), total: 6)
                    Text("Проверено \(model.toolChecks.count) из 6 · Успешный запуск: \(passed)")
                        .font(.caption).monospacedDigit()
                }
                if let error = model.toolCheckError { Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled) }
                ForEach(model.toolChecks) { check in
                    Divider()
                    DisclosureGroup {
                        Text(check.detail).font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
                    } label: {
                        HStack {
                            Image(systemName: check.state == .passed ? "checkmark.circle.fill" : check.state == .failed ? "xmark.circle.fill" : "minus.circle")
                                .foregroundStyle(check.state == .passed ? Color.green : check.state == .failed ? Color.red : Color.secondary)
                            Text(check.title)
                            Spacer()
                            Text(check.state == .passed ? "Работает" : check.state == .failed ? "Ошибка" : "Не проверен")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            panel("Разрешение запуска AAPT2") {
                Text("Компилятор не нужен для обычной модификации VK. При необходимости можно отдельно проверить его подпись и запуск. macOS может показать системное предупреждение.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button(model.aapt2Check == nil ? "Проверить запуск AAPT2" : "Повторить проверку") {
                    model.diagnoseAAPT2()
                }.buttonStyle(StudioPrimaryStyle()).disabled(locked || model.preferences.customTools != nil)
                if let result = model.aapt2Check {
                    switch result.state {
                    case .ready:
                        Label("Подпись проверена, запуск успешен", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        Text("Разрешение не сохраняется приложением: при использовании компилятор проверяется повторно.")
                            .font(.caption).foregroundStyle(.secondary)
                    case .launchFailed:
                        Label("Компилятор не запустился", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        Text("Если macOS сообщает, что Apple не удалось проверить файл, и вы уверены в происхождении файла: закройте предупреждение, откройте «Конфиденциальность и безопасность», в разделе «Безопасность» найдите AAPT2 и выберите «Всё равно открыть», если кнопка доступна. Подтвердите действие и вернитесь сюда для повторной проверки. Если система сообщает о вредоносном ПО или повреждении файла, не разрешайте запуск. Если кнопки нет, используйте обычную обработку без AAPT2 или дождитесь нотарифицированной сборки.")
                            .font(.caption).fixedSize(horizontal: false, vertical: true)
                        Button("Открыть настройки безопасности") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    case .invalidSignature:
                        Label("Проверка подписи не пройдена", systemImage: "xmark.shield.fill").foregroundStyle(.red)
                        Text("Не разрешайте запуск. Установите проверенный DMG заново или обратитесь к разработчику.").font(.caption)
                    case .unavailable:
                        Label("Проверка недоступна", systemImage: "exclamationmark.circle").foregroundStyle(.orange)
                        Text("Проверьте встроенные инструменты и доступ к каталогу Application Support.").font(.caption)
                    }
                    DisclosureGroup("Технические подробности") {
                        Text(result.detail).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            panel("Версии встроенного комплекта") {
                componentRow("Oracle JDK", "27.0.1.1")
                componentRow("Apktool", "3.0.3")
                componentRow("Android Build Tools", "37.0.0")
                componentRow("AAPT2 для пересборки", "Из Apktool")
                Text("Версии относятся к штатному DMG. Внешние инструменты могут отличаться; проверка показывает их фактический вывод. Dev DMG подписан ad-hoc, не нотарифицирован.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    private func componentRow(_ title: String, _ value: String) -> some View {
        HStack { Text(title).font(.subheadline); Spacer(); Text(value).font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
    }

    private var advanced: some View {
        VStack(alignment: .leading, spacing: 16) {
            panel("Пути к инструментам") {
                Toggle("Использовать собственные инструменты", isOn: Binding(
                    get: { model.preferences.customTools != nil },
                    set: { enabled in
                        model.preferences.customTools = enabled ? Tools.discover() : nil
                        model.resetToolChecks()
                    })).toggleStyle(StudioRowToggleStyle(switchAppearance: true))
                Text("Автоматический режим заново определяет расположение встроенного комплекта при каждом запуске. Ручной режим предназначен для опытных пользователей.")
                    .font(.caption).foregroundStyle(.secondary)
                if model.preferences.customTools != nil {
                    toolPath("Apktool", \.apktool)
                    toolPath("APKSigner", \.apksigner)
                    toolPath("Zipalign", \.zipalign)
                    toolPath("Keytool", \.keytool)
                    Button("Вернуть автоматический выбор") {
                        model.preferences.customTools = nil
                        model.resetToolChecks()
                    }
                }
            }.disabled(locked)
            panel("Обслуживание") {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Временные файлы").font(.subheadline.weight(.medium))
                        Text("Только старые неактивные рабочие каталоги.").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(cleaning ? "Очистка…" : "Очистить") {
                        cleaning = true
                        Task {
                            let result = await Task.detached(priority: .utility) { Pipeline.cleanupStaleWorkspaces() }.value
                            cleanupMessage = "Удалено: \(result.removed) · Ошибок: \(result.failed)"
                            cleaning = false
                        }
                    }.disabled(locked || cleaning)
                }
                if let cleanupMessage { Text(cleanupMessage).font(.caption).foregroundStyle(.secondary) }
                Divider()
                Button("Сбросить настройки…", role: .destructive) { confirmReset = true }.disabled(locked)
                Text("Ключ подписи и готовые APK сохраняются.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
    private func toolPath(_ label: String, _ keyPath: WritableKeyPath<Tools, String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.caption.weight(.medium))
            HStack {
                TextField("Абсолютный путь", text: Binding(
                    get: { model.preferences.customTools?[keyPath: keyPath] ?? "" },
                    set: { value in
                        model.preferences.customTools?[keyPath: keyPath] = value
                        model.resetToolChecks()
                    })).font(.system(.caption, design: .monospaced))
                Button {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = false; panel.allowsMultipleSelection = false
                    if panel.runModal() == .OK, let url = panel.url {
                        model.preferences.customTools?[keyPath: keyPath] = url.path
                        model.resetToolChecks()
                    }
                } label: { Image(systemName: "folder") }.help("Выбрать \(label)")
            }
        }
    }
}
#endif
