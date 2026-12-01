#if os(macOS)
import SwiftUI
import AppKit
import Foundation
import CryptoKit
import Darwin
import PatchCore

private let releasePage = URL(string: "https://github.com/RedGreenBOX/VK-Patch/releases/tag/dev")!
private let releaseAPI = "https://api.github.com/repos/RedGreenBOX/VK-Patch/releases"

private enum UpdateFailure: LocalizedError {
    case auth, response, integrity, localBuild
    var errorDescription: String? {
        switch self {
        case .auth: return "Закрытый репозиторий: установите GitHub CLI и выполните gh auth login."
        case .response: return "Релиз недоступен или ещё публикуется. Повторите проверку позже."
        case .integrity: return "Контрольная сумма или размер DMG не совпадает. Файл не открыт."
        case .localBuild: return "Номер установленной сборки недоступен."
        }
    }
}

/// Do not send GitHub credentials to a release CDN after a redirect.
private final class UpdateRedirects: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard let url = request.url, url.scheme == "https", url.user == nil, url.password == nil,
              let host = url.host, ["api.github.com", "release-assets.githubusercontent.com", "objects.githubusercontent.com", "github.com"].contains(host) else {
            completionHandler(nil); return
        }
        var safe = request
        if host != "api.github.com" { safe.setValue(nil, forHTTPHeaderField: "Authorization") }
        completionHandler(safe)
    }
}

private enum UpdateTransport {
    static func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 900
        config.urlCache = nil
        config.httpShouldSetCookies = false
        return URLSession(configuration: config, delegate: UpdateRedirects(), delegateQueue: nil)
    }

    /// Reuse an existing GitHub CLI login. Never persist or display its token.
    static func token() async -> String? {
        await Task.detached(priority: .utility) {
            let paths = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh"]
            guard let executable = paths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else { return nil as String? }
            let process = Process(), pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = ["auth", "token", "--hostname", "github.com"]
            var env = ProcessInfo.processInfo.environment
            env["GH_PROMPT_DISABLED"] = "1"
            process.environment = env
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            process.standardInput = FileHandle.nullDevice
            do { try process.run() } catch { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0, let token = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !token.isEmpty, !token.contains(where: \.isWhitespace) else { return nil }
            return token
        }.value
    }

    static func request(_ suffix: String, token: String?, accept: String) -> URLRequest {
        var request = URLRequest(url: URL(string: releaseAPI + suffix)!)
        request.setValue(accept, forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("VKPatchStudio", forHTTPHeaderField: "User-Agent")
        if let token { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        return request
    }

    static func check() async throws -> StudioRelease {
        let token = await token()
        let session = session()
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request("/tags/dev", token: token, accept: "application/vnd.github+json"))
        guard let http = response as? HTTPURLResponse else { throw UpdateFailure.response }
        if [401, 403, 404].contains(http.statusCode) && token == nil { throw UpdateFailure.auth }
        guard http.statusCode == 200 else { throw UpdateFailure.response }
        return try StudioRelease.parse(data)
    }

    static func download(_ release: StudioRelease) async throws -> URL {
        let token = await token()
        let session = session()
        defer { session.finishTasksAndInvalidate() }
        let (temporary, response) = try await session.download(for: request("/assets/\(release.assetID)", token: token, accept: "application/octet-stream"))
        defer { try? FileManager.default.removeItem(at: temporary) }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateFailure.response }
        let size = try temporary.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard size.map(Int64.init) == release.size else { throw UpdateFailure.integrity }
        let handle = try FileHandle(forReadingFrom: temporary)
        defer { try? handle.close() }
        var sha = SHA256()
        while let block = try handle.read(upToCount: 1024 * 1024), !block.isEmpty {
            try Task.checkCancellation()
            sha.update(data: block)
        }
        let digest = sha.finalize().map { String(format: "%02x", Int($0)) }.joined()
        guard digest == release.sha256 else { throw UpdateFailure.integrity }
        let base = try FileManager.default.url(for: .downloadsDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let target = base.appendingPathComponent("VK-Patch-build-\(release.build)-\(UUID().uuidString.prefix(8)).dmg")
        try FileManager.default.moveItem(at: temporary, to: target)
        // Preserve the normal macOS Gatekeeper experience for downloaded software.
        let quarantine = "0081;\(String(Int(Date().timeIntervalSince1970), radix: 16));VKPatchStudio;"
        let result = quarantine.withCString { value in
            target.path.withCString { path in
                setxattr(path, "com.apple.quarantine", value, strlen(value), 0, 0)
            }
        }
        guard result == 0 else {
            try? FileManager.default.removeItem(at: target)
            throw UpdateFailure.integrity
        }
        return target
    }
}

@MainActor final class StudioUpdater: ObservableObject {
    @Published private(set) var release: StudioRelease?
    @Published private(set) var checking = false
    @Published private(set) var downloading = false
    @Published private(set) var message = "Проверка обновлений при запуске"
    @Published private(set) var downloaded: URL?
    let installed = Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0

    func monitor() async {
        while !Task.isCancelled {
            await check()
            do { try await Task.sleep(nanoseconds: 6 * 60 * 60 * 1_000_000_000) } catch { return }
        }
    }
    func check() async {
        guard !checking, !downloading else { return }
        guard installed > 0 else { message = UpdateFailure.localBuild.localizedDescription; return }
        checking = true
        defer { checking = false }
        do {
            let candidate = try await UpdateTransport.check()
            let next = candidate.isNewer(than: installed) ? candidate : nil
            if release != next { downloaded = nil }
            release = next
            message = release == nil ? "Установлена актуальная сборка" : "Доступна сборка \(candidate.build)"
        } catch is CancellationError {
            return
        } catch {
            message = error is StudioRelease.Invalid ? UpdateFailure.response.localizedDescription : error.localizedDescription
        }
    }
    func download() async {
        guard let release, !checking, !downloading else { return }
        downloading = true
        defer { downloading = false }
        do {
            downloaded = try await UpdateTransport.download(release)
            message = "DMG проверен. Откройте его для установки."
        } catch {
            message = error.localizedDescription
        }
    }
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
