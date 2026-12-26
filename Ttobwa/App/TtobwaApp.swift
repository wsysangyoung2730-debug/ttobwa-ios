import SwiftData
import SwiftUI

@main
struct TtobwaApp: App {
    @State private var container = try? Storage.makeContainer()

    var body: some Scene {
        WindowGroup {
            if let container {
                PrivacyContainer { RootView() }
                    .modelContainer(container)
                    .tint(.forest)
                    .environment(\.locale, Locale(identifier: "ko_KR"))
            } else {
                ContentUnavailableView {
                    Label("기록을 열 수 없어요", systemImage: "externaldrive.badge.exclamationmark")
                } description: {
                    Text("저장 공간을 확인한 뒤 다시 시도해 주세요. 앱을 삭제하면 저장된 기록도 사라져요.")
                } actions: {
                    Button("다시 시도") { container = try? Storage.makeContainer() }
                }
            }
        }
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
