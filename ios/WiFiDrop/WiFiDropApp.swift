import SwiftUI

@main
struct WiFiDropApp: App {
    @StateObject private var store = DropStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .tint(Theme.accent)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: DropStore

    var body: some View {
        ZStack(alignment: .bottom) {
            if store.connected {
                MainView().transition(.opacity.combined(with: .move(edge: .trailing)))
            } else {
                ConnectView().transition(.opacity)
            }
            if let t = store.toast {
                Text(t)
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 16).padding(.vertical, 11)
                    .background(.thinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08)))
                    .padding(.bottom, 90)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: store.connected)
        .animation(.spring(), value: store.toast)
    }
}
