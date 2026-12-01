#if os(macOS)
import SwiftUI
import AppKit
import Foundation
import Combine
import PatchCore

private let releasePage = URL(string: "https://github.com/RedGreenBOX/VK-Patch/releases/tag/dev")!
@MainActor final class StudioUpdater: StudioUpdateSession, ObservableObject {
    let objectWillChange = ObservableObjectPublisher()
    init() {
        super.init(installed: Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0)
    }
    override func stateWillChange() { objectWillChange.send() }
}

struct UpdateStatusButton: View {
    @ObservedObject var updater: StudioUpdater
    let busy: Bool
    @State private var expanded = false

    var body: some View {
        Button { expanded.toggle() } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "arrow.down.circle")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(updater.release != nil ? Color.green : Color.secondary)
                    .studioIconHitArea()
                if updater.release != nil {
                    Circle().fill(Color.green).frame(width: 6, height: 6).offset(x: -1, y: 1)
                }
            }
        }
        .buttonStyle(.borderless)
        .help(updater.message)
        .accessibilityLabel("Обновления")
        .accessibilityValue(updater.message)
        .popover(isPresented: $expanded, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Обновление VK Patch Studio").font(.headline)
                Text("Установлена сборка: \(updater.installed)").font(.caption).foregroundStyle(.secondary)
                Text(updater.message).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                if updater.checking || updater.downloading { ProgressView().controlSize(.small) }
                if let release = updater.release {
                    Text("Новая сборка: \(release.build) · \(ByteCountFormatter.string(fromByteCount: release.size, countStyle: .file))").font(.caption)
                    if let file = updater.downloaded {
                        Button("Открыть проверенный DMG") { NSWorkspace.shared.open(file) }.disabled(busy)
                    } else {
                        Button("Скачать обновление") { Task { await updater.download() } }
                            .disabled(updater.checking || updater.downloading)
                    }
                }
                HStack {
                    Button("Проверить") { Task { await updater.check() } }.disabled(updater.checking || updater.downloading)
                    Button("GitHub Releases") { NSWorkspace.shared.open(releasePage) }
                }
                Text("Проверка автоматически при запуске и каждые 6 часов. Установка — через системный DMG.").font(.caption2).foregroundStyle(.secondary)
            }.padding(16).frame(width: 330)
        }
    }
}
#endif
