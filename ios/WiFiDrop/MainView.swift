import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct MainView: View {
    @EnvironmentObject var store: DropStore

    var body: some View {
        TabView {
            SendView().tabItem { Label("Yuborish", systemImage: "arrow.up.circle.fill") }
            FilesView().tabItem { Label("Fayllar", systemImage: "square.grid.2x2.fill") }
            ClipboardView().tabItem { Label("Bufer", systemImage: "doc.on.clipboard.fill") }
        }
    }
}

struct Header: View {
    @EnvironmentObject var store: DropStore
    let title: String
    var body: some View {
        HStack(spacing: 12) {
            LogoBadge(size: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(.title3, design: .rounded).bold())
                Text(store.hostName).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Menu {
                Toggle("HEIC → JPEG", isOn: $store.heicToJpeg)
                Button(role: .destructive) { store.disconnect() } label: {
                    Label("Uzish", systemImage: "xmark.circle")
                }
            } label: {
                HStack(spacing: 6) {
                    Circle().fill(store.online ? Theme.ok : Theme.danger).frame(width: 8, height: 8)
                    Text(store.online ? "Ulangan" : "Aloqa yo'q").font(.caption.weight(.medium))
                }
                .padding(.horizontal, 11).padding(.vertical, 7)
                .background(.ultraThinMaterial, in: Capsule())
                .foregroundStyle(.primary)
            }
        }
    }
}

// MARK: - Send
struct SendView: View {
    @EnvironmentObject var store: DropStore
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var importing = false

    var body: some View {
        ZStack {
            WarmBackground()
            ScrollView {
                VStack(spacing: 16) {
                    Header(title: "Yuborish")
                    VStack(spacing: 16) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 34)).foregroundStyle(Theme.gradient)
                        Text("Kompyuterga yuborish").font(.title3.bold())
                        Text("Rasm, video yoki istalgan faylni tanlang").font(.subheadline).foregroundStyle(.secondary)

                        PhotosPicker(selection: $photoItems, maxSelectionCount: 100, matching: .any(of: [.images, .videos])) {
                            Label("Rasm va videolar", systemImage: "photo.on.rectangle.angled")
                        }
                        .buttonStyle(PrimaryButton())

                        Button { importing = true } label: {
                            Label("Fayllar", systemImage: "folder.fill")
                        }
                        .buttonStyle(PrimaryButton(filled: false))
                    }
                    .padding(.vertical, 8)
                    .card()

                    if !store.uploads.isEmpty {
                        VStack(spacing: 10) {
                            ForEach(store.uploads) { job in UploadRow(job: job) }
                        }
                        .card()
                    }
                }
                .padding(16)
            }
        }
        .onChange(of: photoItems) { items in
            guard !items.isEmpty else { return }
            photoItems = []
            Task { await sendPhotos(items) }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            Task {
                for u in urls { await store.upload(fileAt: u) }
                store.show("\(urls.count) ta fayl yuborildi ✓")
            }
        }
    }

    private func sendPhotos(_ items: [PhotosPickerItem]) async {
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyyMMdd_HHmmss"
        let base = stamp.string(from: Date())
        for (i, item) in items.enumerated() {
            guard var data = try? await item.loadTransferable(type: Data.self) else { continue }
            let type = item.supportedContentTypes.first
            var ext = type?.preferredFilenameExtension ?? "jpg"
            if store.heicToJpeg, type?.conforms(to: .heic) == true || type?.conforms(to: .heif) == true,
               let img = UIImage(data: data), let jpg = img.jpegData(compressionQuality: 0.92) {
                data = jpg; ext = "jpg"
            }
            let prefix = (type?.conforms(to: .movie) ?? false) ? "VID" : "IMG"
            await store.upload(data: data, name: "\(prefix)_\(base)_\(i + 1).\(ext)")
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        store.show("\(items.count) ta yuborildi ✓")
    }
}

struct UploadRow: View {
    let job: UploadJob
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(job.name).font(.footnote.weight(.medium)).lineLimit(1)
                Spacer()
                if job.failed {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.danger)
                } else if job.done {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.ok)
                } else {
                    Text("\(Int(job.progress * 100))%").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
                    Capsule().fill(Theme.gradient).frame(width: g.size.width * job.progress)
                }
            }
            .frame(height: 5)
            .animation(.linear(duration: 0.15), value: job.progress)
        }
    }
}

// MARK: - Files
struct FilesView: View {
    @EnvironmentObject var store: DropStore
    @State private var shareURL: URL?
    @State private var busyFile: String?
    private let cols = [GridItem(.adaptive(minimum: 150), spacing: 12)]

    var body: some View {
        ZStack {
            WarmBackground()
            ScrollView {
                VStack(spacing: 16) {
                    Header(title: "Fayllar")
                    if store.files.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "tray").font(.system(size: 40)).foregroundStyle(.secondary)
                            Text("Hali fayl yo'q").font(.headline)
                            Text("Kompyuterdan fayl yuboring yoki uni WiFiDrop papkasiga tashlang")
                                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 30).card()
                    } else {
                        LazyVGrid(columns: cols, spacing: 12) {
                            ForEach(store.files) { f in
                                FileTile(file: f, busy: busyFile == f.name) { action in
                                    Task { await handle(action, f) }
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
            .refreshable { await store.refresh(force: true) }
        }
        .sheet(item: $shareURL) { url in ShareSheet(items: [url]) }
    }

    enum Action { case share, photos, delete }

    private func handle(_ a: Action, _ f: RemoteFile) async {
        busyFile = f.name
        defer { busyFile = nil }
        switch a {
        case .share:
            do { shareURL = try await store.download(f) } catch { store.show("Yuklab bo'lmadi") }
        case .photos:
            await store.saveToPhotos(f)
        case .delete:
            await store.delete(f)
        }
    }
}

extension URL: Identifiable { public var id: String { absoluteString } }

struct FileTile: View {
    @EnvironmentObject var store: DropStore
    @Environment(\.colorScheme) private var scheme
    let file: RemoteFile
    let busy: Bool
    let onAction: (FilesView.Action) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Theme.soft(scheme)
                if file.isImage, let u = store.fileURL(file, inline: true) {
                    AsyncImage(url: u) { phase in
                        if let img = phase.image { img.resizable().scaledToFill() }
                        else { ProgressView() }
                    }
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: file.isVideo ? "play.rectangle.fill" : "doc.fill")
                            .font(.system(size: 30)).foregroundStyle(Theme.gradient)
                        Text(file.ext.isEmpty ? "FAYL" : file.ext)
                            .font(.caption.weight(.heavy)).foregroundStyle(Theme.accent)
                    }
                }
                if busy { Color.black.opacity(0.35); ProgressView().tint(.white) }
            }
            .frame(height: 140).frame(maxWidth: .infinity).clipped()

            VStack(alignment: .leading, spacing: 2) {
                Text(file.name).font(.footnote.weight(.semibold)).lineLimit(1)
                Text(formatSize(file.size)).font(.caption2).foregroundStyle(.secondary)
            }
            .padding(10)
        }
        .background(Theme.card(scheme))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.07)))
        .contentShape(RoundedRectangle(cornerRadius: 18))
        .onTapGesture { onAction(.share) }
        .contextMenu {
            if file.isImage || file.isVideo {
                Button { onAction(.photos) } label: { Label("Galereyaga saqlash", systemImage: "photo.badge.arrow.down") }
            }
            Button { onAction(.share) } label: { Label("Ulashish / Fayllarga saqlash", systemImage: "square.and.arrow.up") }
            Button(role: .destructive) { onAction(.delete) } label: { Label("O'chirish", systemImage: "trash") }
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

// MARK: - Clipboard
struct ClipboardView: View {
    @EnvironmentObject var store: DropStore
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            WarmBackground()
            ScrollView {
                VStack(spacing: 16) {
                    Header(title: "Umumiy bufer")
                    VStack(spacing: 12) {
                        TextField("Matn yoki havola…", text: $text, axis: .vertical)
                            .lineLimit(3...8).focused($focused)
                            .padding(12)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        HStack(spacing: 10) {
                            Button {
                                if let s = UIPasteboard.general.string { text = s }
                            } label: { Label("Qo'yish", systemImage: "doc.on.clipboard") }
                                .buttonStyle(PrimaryButton(filled: false))
                            Button {
                                let t = text; text = ""; focused = false
                                Task { await store.send(text: t) }
                            } label: { Label("Yuborish", systemImage: "paperplane.fill") }
                                .buttonStyle(PrimaryButton())
                        }
                    }
                    .card()

                    ForEach(store.texts) { t in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(t.from).font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                                Text(Date(timeIntervalSince1970: t.time), style: .time).font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                Button {
                                    UIPasteboard.general.string = t.text
                                    store.show("Nusxalandi ✓")
                                } label: { Image(systemName: "doc.on.doc") }
                            }
                            Text(t.text).font(.body).textSelection(.enabled)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                    }
                    if !store.texts.isEmpty {
                        Button("Hammasini tozalash", role: .destructive) { Task { await store.clearTexts() } }
                            .font(.footnote)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }
}
