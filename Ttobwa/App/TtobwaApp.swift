import SwiftData
import SwiftUI

@main
struct TtobwaApp: App {
    private static var isUITest: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-uitesting")
        #else
        false
        #endif
    }

    @State private var container = try? Storage.makeContainer(inMemory: isUITest)

    var body: some Scene {
        WindowGroup {
            if let container {
                content
                    .modelContainer(container)
                    .tint(.forest)
                    .environment(\.locale, Locale(identifier: "ko_KR"))
            } else {
                ContentUnavailableView {
                    Label("기록을 열 수 없어요", systemImage: "externaldrive.badge.exclamationmark")
                } description: {
                    Text("저장 공간을 확인한 뒤 다시 시도해 주세요. 앱을 삭제하면 저장된 기록도 사라져요.")
                } actions: {
                    Button("다시 시도") { container = try? Storage.makeContainer(inMemory: Self.isUITest) }
                }
            }
        }
    }

    @ViewBuilder private var content: some View {
        #if DEBUG
        if Self.isUITest, let defaults = UserDefaults(suiteName: "com.wsysangyoung.ttobwa.uitests") {
            RootView()
                .defaultAppStorage(defaults)
                .environmentObject(DeviceLock())
        } else {
            PrivacyContainer { RootView() }
        }
        #else
        PrivacyContainer { RootView() }
        #endif
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            PeopleView().tabItem { Label("사람", systemImage: "person.2.fill") }
            JournalView().tabItem { Label("기록", systemImage: "book.closed") }
            SearchView().tabItem { Label("검색", systemImage: "magnifyingglass") }
        }
    }
}
