import SwiftUI
import UIKit

struct PrivacyContainer<Content: View>: View {
    @StateObject private var lock = DeviceLock()
    @ViewBuilder let content: () -> Content

    var body: some View {
        // 잠가도 편집 중인 시트와 입력 내용이 사라지지 않도록 뷰를 교체하지 않는다.
        content()
            .environmentObject(lock)
            .allowsHitTesting(!lock.session.locked)
            .accessibilityHidden(lock.session.locked)
            .opacity(lock.session.locked ? 0 : 1)
            .background(PrivacyAnchor(lock: lock).frame(width: 0, height: 0))
    }
}

private struct PrivacyScreen: View {
    @ObservedObject var lock: DeviceLock

    var body: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: lock.session.locked ? "lock.fill" : "person.2.fill")
                    .font(.largeTitle)
                    .foregroundStyle(Color.forest)
                    .accessibilityHidden(true)
                Text("또봐").font(.largeTitle.bold())
                if lock.session.locked {
                    Text(lock.notice ?? "기록이 잠겨 있어요.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("잠금 해제", systemImage: "lock.open") {
                        lock.authenticate(.unlock)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(.forest)
                    .disabled(lock.session.requestID != nil)
                }
            }
            .padding(24)
        }
    }
}

private struct PrivacyAnchor: UIViewRepresentable {
    @ObservedObject var lock: DeviceLock

    func makeUIView(context: Context) -> AnchorView { AnchorView(lock: lock) }

    func updateUIView(_ view: AnchorView, context: Context) { view.refresh() }

    static func dismantleUIView(_ view: AnchorView, coordinator: ()) { view.detach() }

    /// 루트 뷰 위에 붙인 overlay는 시트를 덮지 못하므로 같은 장면에 별도 창을 둔다.
    final class AnchorView: UIView {
        private let lock: DeviceLock
        private weak var host: UIWindow?
        private var cover: UIWindow?
        private var active = false

        init(lock: DeviceLock) {
            self.lock = lock
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let window, let scene = window.windowScene, window !== host else { return }
            detach()
            host = window
            active = scene.activationState == .foregroundActive
            let shield = UIWindow(windowScene: scene)
            shield.windowLevel = .alert + 1
            shield.backgroundColor = .systemGroupedBackground
            shield.rootViewController = UIHostingController(rootView: PrivacyScreen(lock: lock))
            shield.accessibilityViewIsModal = true
            cover = shield
            let center = NotificationCenter.default
            center.addObserver(self, selector: #selector(deactivate), name: UIScene.willDeactivateNotification, object: scene)
            center.addObserver(self, selector: #selector(background), name: UIScene.didEnterBackgroundNotification, object: scene)
            center.addObserver(self, selector: #selector(activate), name: UIScene.didActivateNotification, object: scene)
            refresh()
        }

        @objc private func deactivate() {
            // 인증 창이나 전화 등 일시적인 중단에서는 화면만 가린다.
            active = false
            refresh()
        }

        @objc private func background() {
            active = false
            lock.lock()
            refresh()
        }

        @objc private func activate() {
            active = true
            refresh()
        }

        func refresh() {
            guard let cover, let host else { return }
            let shouldCover = !active || lock.session.locked
            host.accessibilityElementsHidden = shouldCover
            if shouldCover {
                if cover.isHidden {
                    host.endEditing(true)
                    cover.isHidden = false
                }
                if active && !cover.isKeyWindow {
                    cover.makeKeyAndVisible()
                }
            } else if !cover.isHidden {
                if cover.isKeyWindow { host.makeKey() }
                cover.isHidden = true
            }
        }

        func detach() {
            NotificationCenter.default.removeObserver(self)
            host?.accessibilityElementsHidden = false
            if cover?.isKeyWindow == true { host?.makeKey() }
            cover?.isHidden = true
            cover = nil
            host = nil
        }
    }
}
