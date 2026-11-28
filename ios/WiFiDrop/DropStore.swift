import Foundation
import SwiftUI
import Photos
import UniformTypeIdentifiers

struct RemoteFile: Codable, Identifiable, Hashable {
    let name: String
    let size: Int64
    let mtime: Double
    let type: String
    var id: String { name }
    var isImage: Bool { type.hasPrefix("image/") }
    var isVideo: Bool { type.hasPrefix("video/") }
    var ext: String { (name as NSString).pathExtension.uppercased() }
}

struct ClipText: Codable, Identifiable, Hashable {
    let id: String
    let text: String
    let from: String
    let time: Double
}

struct ServerState: Codable {
    let version: Int
    let files: [RemoteFile]
    let texts: [ClipText]
}

struct ServerInfo: Codable {
    let name: String
    let version: String
    let host: String
}

struct UploadJob: Identifiable {
    let id = UUID()
    let name: String
    var progress: Double = 0
    var done = false
    var failed = false
}

enum DropError: LocalizedError {
    case badAddress, badPin, server(String)
    var errorDescription: String? {
        switch self {
        case .badAddress: return "Manzil noto'g'ri. Masalan: 192.168.1.5:8765"
        case .badPin: return "PIN kod noto'g'ri"
        case .server(let m): return m
        }
    }
}

@MainActor
final class DropStore: ObservableObject {
    @Published var address: String = UserDefaults.standard.string(forKey: "address") ?? "" {
        didSet { UserDefaults.standard.set(address, forKey: "address") }
    }
    @Published var pin: String = UserDefaults.standard.string(forKey: "pin") ?? "" {
        didSet { UserDefaults.standard.set(pin, forKey: "pin") }
    }
    @Published var heicToJpeg: Bool = UserDefaults.standard.object(forKey: "heicToJpeg") as? Bool ?? true {
        didSet { UserDefaults.standard.set(heicToJpeg, forKey: "heicToJpeg") }
    }

    @Published var connected = false
    @Published var online = true
    @Published var hostName = ""
    @Published var files: [RemoteFile] = []
    @Published var texts: [ClipText] = []
    @Published var uploads: [UploadJob] = []
    @Published var toast: String?

    private var version = -1
    private var pollTask: Task<Void, Never>?
    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 15
        c.timeoutIntervalForResource = 60 * 60 * 6
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    // MARK: - URL helpers
    var baseURL: URL? {
        var a = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if a.isEmpty { return nil }
        if !a.hasPrefix("http://") && !a.hasPrefix("https://") { a = "http://" + a }
        if let u = URL(string: a), u.port == nil, u.host != nil {
            return URL(string: a.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + ":8765")
        }
        return URL(string: a)
    }

    func url(_ path: String, query: [URLQueryItem] = []) -> URL? {
        guard let base = baseURL,
              var comps = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return nil }
        comps.percentEncodedPath = path
        comps.queryItems = [URLQueryItem(name: "pin", value: pin)] + query
        return comps.url
    }

    func fileURL(_ f: RemoteFile, inline: Bool = false) -> URL? {
        let enc = f.name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#"))) ?? f.name
        return url("/api/file/" + enc, query: inline ? [URLQueryItem(name: "inline", value: "1")] : [])
    }

    private func request(_ path: String, method: String = "GET", json: [String: Any]? = nil,
                         query: [URLQueryItem] = []) throws -> URLRequest {
        guard let u = url(path, query: query) else { throw DropError.badAddress }
        var r = URLRequest(url: u)
        r.httpMethod = method
        r.setValue(pin, forHTTPHeaderField: "X-Pin")
        if let json {
            r.httpBody = try JSONSerialization.data(withJSONObject: json)
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return r
    }

    // MARK: - Connection
    func connect() async throws {
        guard baseURL != nil else { throw DropError.badAddress }
        let (data, _) = try await session.data(for: try request("/api/info"))
        let info = try JSONDecoder().decode(ServerInfo.self, from: data)
        let (_, resp) = try await session.data(for: try request("/api/auth", method: "POST", json: ["pin": pin]))
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw DropError.badPin }
        hostName = info.host
        connected = true
        version = -1
        startPolling()
    }

    func disconnect() {
        pollTask?.cancel()
        connected = false
        files = []
        texts = []
    }

    /// QR kod ichidagi manzilni qabul qiladi: http://192.168.1.5:8765
    func apply(scanned: String) {
        if let u = URL(string: scanned), let host = u.host {
            address = "\(host):\(u.port ?? 8765)"
        } else {
            address = scanned
        }
    }

    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    func refresh(force: Bool = false) async {
        do {
            let (data, resp) = try await session.data(for: try request("/api/state"))
            if (resp as? HTTPURLResponse)?.statusCode == 401 { disconnect(); return }
            let s = try JSONDecoder().decode(ServerState.self, from: data)
            online = true
            if force || s.version != version {
                version = s.version
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    files = s.files
                    texts = s.texts.reversed()
                }
            }
        } catch {
            online = false
        }
    }

    func show(_ message: String) {
        toast = message
        Task { try? await Task.sleep(nanoseconds: 2_200_000_000); if toast == message { toast = nil } }
    }

    // MARK: - Upload
    func upload(data: Data, name: String) async {
        let job = UploadJob(name: name)
        uploads.insert(job, at: 0)
        do {
            var req = try request("/api/upload", method: "POST", query: [URLQueryItem(name: "name", value: name)])
            req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            let delegate = ProgressDelegate { [weak self] p in
                Task { @MainActor in self?.setProgress(job.id, p) }
            }
            let (_, resp) = try await session.upload(for: req, from: data, delegate: delegate)
            finish(job.id, ok: (resp as? HTTPURLResponse)?.statusCode == 200)
        } catch {
            finish(job.id, ok: false)
        }
    }

    func upload(fileAt fileURL: URL) async {
        let name = fileURL.lastPathComponent
        let job = UploadJob(name: name)
        uploads.insert(job, at: 0)
        let scoped = fileURL.startAccessingSecurityScopedResource()
        defer { if scoped { fileURL.stopAccessingSecurityScopedResource() } }
        do {
            // Fayl nusxasini vaqtinchalik papkaga olamiz (security-scope tugaganda ham yuklash davom etishi uchun)
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-" + name)
            try FileManager.default.copyItem(at: fileURL, to: tmp)
            defer { try? FileManager.default.removeItem(at: tmp) }
            var req = try request("/api/upload", method: "POST", query: [URLQueryItem(name: "name", value: name)])
            req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            let delegate = ProgressDelegate { [weak self] p in
                Task { @MainActor in self?.setProgress(job.id, p) }
            }
            let (_, resp) = try await session.upload(for: req, fromFile: tmp, delegate: delegate)
            finish(job.id, ok: (resp as? HTTPURLResponse)?.statusCode == 200)
        } catch {
            finish(job.id, ok: false)
        }
    }

    private func setProgress(_ id: UUID, _ p: Double) {
        if let i = uploads.firstIndex(where: { $0.id == id }) { uploads[i].progress = p }
    }

    private func finish(_ id: UUID, ok: Bool) {
        if let i = uploads.firstIndex(where: { $0.id == id }) {
            uploads[i].progress = 1
            uploads[i].done = ok
            uploads[i].failed = !ok
        }
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            withAnimation { uploads.removeAll { $0.id == id } }
        }
        Task { await refresh(force: true) }
    }

    // MARK: - Download
    func download(_ f: RemoteFile) async throws -> URL {
        guard let u = fileURL(f) else { throw DropError.badAddress }
        let (tmp, resp) = try await session.download(from: u)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw DropError.server("Yuklab bo'lmadi") }
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        var dest = dir.appendingPathComponent(f.name)
        if FileManager.default.fileExists(atPath: dest.path) {
            let stem = (f.name as NSString).deletingPathExtension, ext = (f.name as NSString).pathExtension
            dest = dir.appendingPathComponent("\(stem)-\(Int(Date().timeIntervalSince1970))" + (ext.isEmpty ? "" : ".\(ext)"))
        }
        try FileManager.default.moveItem(at: tmp, to: dest)
        return dest
    }

    func saveToPhotos(_ f: RemoteFile) async {
        do {
            let local = try await download(f)
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else { show("Galereyaga ruxsat berilmagan"); return }
            try await PHPhotoLibrary.shared().performChanges {
                if f.isVideo {
                    PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: local)
                } else {
                    PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: local)
                }
            }
            try? FileManager.default.removeItem(at: local)
            show("Galereyaga saqlandi ✓")
        } catch {
            show("Saqlab bo'lmadi: \(error.localizedDescription)")
        }
    }

    func delete(_ f: RemoteFile) async {
        let enc = f.name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#"))) ?? f.name
        _ = try? await session.data(for: try request("/api/file/" + enc, method: "DELETE"))
        await refresh(force: true)
    }

    // MARK: - Text
    func send(text: String) async {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        _ = try? await session.data(for: try request("/api/text", method: "POST", json: ["text": text]))
        show("Yuborildi ✓")
        await refresh(force: true)
    }

    func clearTexts() async {
        _ = try? await session.data(for: try request("/api/texts", method: "DELETE"))
        await refresh(force: true)
    }
}

final class ProgressDelegate: NSObject, URLSessionTaskDelegate {
    let onProgress: (Double) -> Void
    init(_ onProgress: @escaping (Double) -> Void) { self.onProgress = onProgress }
    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
                    totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        guard totalBytesExpectedToSend > 0 else { return }
        onProgress(Double(totalBytesSent) / Double(totalBytesExpectedToSend))
    }
}
