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

    @UIApplicationDelegateAdaptor(AlertDelegate.self) private var alerts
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
            RootView(alerts: alerts, isolated: Self.isUITest)
                .defaultAppStorage(defaults)
                .environmentObject(DeviceLock())
        } else {
            PrivacyContainer { RootView(alerts: alerts, isolated: Self.isUITest) }
        }
        #else
        PrivacyContainer { RootView(alerts: alerts, isolated: Self.isUITest) }
        #endif
    }
}

struct RootView: View {
    @ObservedObject var alerts: AlertDelegate
    let isolated: Bool
    @StateObject private var notifications = FollowUpNotifications()
    @Query private var items: [FollowUp]
    @Environment(\.scenePhase) private var phase
    @State private var selection = Tab.people
    @State private var planFilter = FollowUpsView.Filter.pending
    @State private var now = Date.now

    private enum Tab { case people, journal, plans, search }

    var body: some View {
        let agenda = FollowUpAgenda(items, now: now)
        let schedule = AlertSchedule(items)
        TabView(selection: $selection) {
            PeopleView().tabItem { Label("사람", systemImage: "person.2.fill") }.tag(Tab.people)
            JournalView().tabItem { Label("기록", systemImage: "book.closed") }.tag(Tab.journal)
            FollowUpsView(agenda: agenda, notice: notifications.notice, filter: $planFilter)
                .tabItem { Label("챙길 일", systemImage: "checklist") }
                .badge(agenda.badge)
                .tag(Tab.plans)
            SearchView().tabItem { Label("검색", systemImage: "magnifyingglass") }.tag(Tab.search)
        }
        .onChange(of: alerts.openAgenda, initial: true) { _, requested in
            if requested {
                planFilter = .pending
                selection = .plans
                alerts.openAgenda = false
            }
        }
        .onChange(of: schedule, initial: true) { _, current in
            if !isolated { notifications.refresh(current) }
        }
        .onChange(of: phase) { _, phase in
            if phase == .active {
                now = .now
                if !isolated { notifications.refresh(schedule) }
            }
        }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) {
            if !items.isEmpty { now = $0 }
        }
    }
}
