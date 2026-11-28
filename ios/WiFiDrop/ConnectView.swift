import SwiftUI

struct ConnectView: View {
    @EnvironmentObject var store: DropStore
    @State private var busy = false
    @State private var error: String?
    @State private var scanning = false
    @FocusState private var focus: Field?
    enum Field { case address, pin }

    var body: some View {
        ZStack {
            WarmBackground()
            ScrollView {
                VStack(spacing: 22) {
                    LogoBadge(size: 78).padding(.top, 50)
                    VStack(spacing: 6) {
                        Text("WiFiDrop").font(.system(size: 34, weight: .bold, design: .rounded))
                        Text("Kompyuter bilan Wi-Fi orqali fayl, rasm va matn almashing")
                            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        Label("Kompyuter manzili", systemImage: "desktopcomputer")
                            .font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                        HStack {
                            TextField("192.168.1.5:8765", text: $store.address)
                                .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                                .focused($focus, equals: .address)
                            Button { scanning = true } label: {
                                Image(systemName: "qrcode.viewfinder").font(.title3)
                            }
                        }
                        .padding(14).background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                        Label("PIN kod", systemImage: "lock.fill")
                            .font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                        SecureField("••••", text: $store.pin)
                            .keyboardType(.numberPad).focused($focus, equals: .pin)
                            .font(.system(size: 22, weight: .bold, design: .monospaced))
                            .padding(14).background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                        if let error {
                            Label(error, systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote).foregroundStyle(Theme.danger)
                        }

                        Button {
                            Task { await connect() }
                        } label: {
                            HStack {
                                if busy { ProgressView().tint(.white) }
                                Text(busy ? "Ulanmoqda…" : "Ulanish")
                            }
                        }
                        .buttonStyle(PrimaryButton())
                        .disabled(busy || store.address.isEmpty || store.pin.count < 4)
                        .padding(.top, 4)
                    }
                    .card()

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Qanday ulanadi?").font(.headline)
                        step(1, "Kompyuterda WiFiDrop dasturini ishga tushiring")
                        step(2, "iPhone va kompyuter bitta Wi-Fi tarmog'ida bo'lsin")
                        step(3, "QR kodni skanerlang yoki manzilni yozing, PIN kiriting")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                }
                .padding(.horizontal, 16).padding(.bottom, 40)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .sheet(isPresented: $scanning) {
            QRScannerSheet { code in
                store.apply(scanned: code)
                scanning = false
                focus = .pin
            }
        }
        .task {
            if !store.address.isEmpty && store.pin.count >= 4 { await connect(silent: true) }
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").font(.footnote.bold()).foregroundStyle(.white)
                .frame(width: 24, height: 24).background(Theme.gradient, in: Circle())
            Text(text).font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private func connect(silent: Bool = false) async {
        busy = true; error = nil
        defer { busy = false }
        do {
            try await store.connect()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            if !silent { self.error = error.localizedDescription }
        }
    }
}
