import Foundation
import Observation

/// Waar de kaartgegevens op het toestel staan. Los van `MapDataStore`, zodat ook code buiten
/// de hoofddraad kan nagaan of ze er zijn.
enum MapDataFiles {
    static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("MapData", isDirectory: true)
    }

    static var tar: URL { directory.appendingPathComponent("nederland.tar") }
    static var manifest: URL { directory.appendingPathComponent("nederland.json") }

    static var installedTar: URL? {
        FileManager.default.fileExists(atPath: tar.path) ? tar : nil
    }

    static var isInstalled: Bool { installedTar != nil }
}

/// Beschrijving van een pakket kaartgegevens (`nederland.json` naast de download).
struct MapDataManifest: Codable, Equatable {
    var version: String
    var bytes: Int64
    var sha256: String?
}

/// Haalt de kaartgegevens van Nederland één keer op en bewaart ze op het toestel.
/// Daarna rekent de app routes uit zonder internet.
@MainActor
@Observable
final class MapDataStore: NSObject {
    static let shared = MapDataStore()

    enum State: Equatable {
        case missing
        case downloading(Double)
        case ready
        case failed
    }

    private(set) var state: State = MapDataFiles.isInstalled || (DemoMode.isActive && DemoMode.screen != "settings") ? .ready : .missing
    /// Wat er nu te downloaden is; `nil` zolang dat nog niet is opgehaald.
    private(set) var available: MapDataManifest?
    private(set) var installed: MapDataManifest?

    @ObservationIgnored private var session: URLSession!
    @ObservationIgnored private var task: URLSessionDownloadTask?

    override private init() {
        super.init()
        installed = (try? Data(contentsOf: MapDataFiles.manifest)).flatMap { try? JSONDecoder().decode(MapDataManifest.self, from: $0) }
        // Een achtergrondsessie: de download loopt door als je de app even verlaat.
        let configuration = URLSessionConfiguration.background(withIdentifier: (Bundle.main.bundleIdentifier ?? "nuweg") + ".mapdata")
        configuration.isDiscretionary = false
        configuration.sessionSendsLaunchEvents = false
        configuration.allowsCellularAccess = true
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        session.getAllTasks { tasks in
            let running = tasks.compactMap { $0 as? URLSessionDownloadTask }.first { $0.state == .running }
            Task { @MainActor in
                guard let running, self.task == nil else { return }
                self.task = running
                if self.state != .ready { self.state = .downloading(0) }
            }
        }
    }

    var isReady: Bool { state == .ready }

    var updateAvailable: Bool {
        guard state == .ready, let available, let installed else { return false }
        return available.version > installed.version
    }

    /// Grootte van de download in MB, als die bekend is.
    var downloadMegabytes: Int? {
        available.map { Int(($0.bytes + 524_288) / 1_048_576) }
    }

    /// Kijkt wat er te downloaden is. Faalt stil zonder internet.
    func refreshAvailable() async {
        guard let url = AppConfig.mapDataURL(file: "nederland.json") else { return }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let manifest = try? JSONDecoder().decode(MapDataManifest.self, from: data) else { return }
        available = manifest
    }

    func startDownload() {
        guard task == nil, let url = AppConfig.mapDataURL(file: "nederland.tar") else {
            if task == nil { state = .failed }
            return
        }
        state = .downloading(0)
        Task {
            if available == nil { await refreshAvailable() }
            let download = session.downloadTask(with: url)
            task = download
            download.resume()
        }
    }

    func cancelDownload() {
        task?.cancel()
        task = nil
        state = MapDataFiles.isInstalled ? .ready : .missing
    }

    func deleteData() {
        cancelDownload()
        LocalRouter.shared.reset()
        try? FileManager.default.removeItem(at: MapDataFiles.directory)
        installed = nil
        state = .missing
    }

    private func finish(success: Bool) {
        task = nil
        if success {
            installed = available
            if let available, let data = try? JSONEncoder().encode(available) {
                try? data.write(to: MapDataFiles.manifest, options: .atomic)
            }
            state = .ready
        } else {
            state = MapDataFiles.isInstalled ? .ready : .failed
        }
    }
}

extension MapDataStore: URLSessionDownloadDelegate {
    nonisolated func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
    ) {
        Task { @MainActor in
            let total = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : (self.available?.bytes ?? 0)
            guard total > 0, case .downloading = self.state else { return }
            self.state = .downloading(min(1, Double(totalBytesWritten) / Double(total)))
        }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // Het tijdelijke bestand verdwijnt zodra deze functie klaar is: meteen verplaatsen.
        var success = false
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 200 {
            let files = FileManager.default
            do {
                try files.createDirectory(at: MapDataFiles.directory, withIntermediateDirectories: true)
                LocalRouter.shared.reset()
                if files.fileExists(atPath: MapDataFiles.tar.path) {
                    try files.removeItem(at: MapDataFiles.tar)
                }
                try files.moveItem(at: location, to: MapDataFiles.tar)
                // Niet meenemen in de iCloud-reservekopie: het bestand is opnieuw te downloaden.
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                var directory = MapDataFiles.directory
                try? directory.setResourceValues(values)
                success = true
            } catch {
                success = false
            }
        }
        let moved = success
        Task { @MainActor in self.finish(success: moved) }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        let cancelled = (error as? URLError)?.code == .cancelled
        Task { @MainActor in
            guard !cancelled else { return }
            self.finish(success: false)
        }
    }
}
