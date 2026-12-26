import SwiftData
import SwiftUI

struct FollowUpRow: View {
    @Environment(\.modelContext) private var context
    let item: FollowUp
    var openProfile: ((Person) -> Void)?
    @State private var editing = false
    @State private var saveFailed = false

    private var done: Bool { item.completedAt != nil }

    var body: some View {
        if let person = item.person {
            HStack(alignment: .center, spacing: 6) {
                Button { toggle() } label: {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(done ? Color.forest : Color.secondary)
                        .frame(width: 44, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(item.title), \(done ? "다시 챙기기" : "완료하기")")
                .accessibilityIdentifier("followup.toggle")
                Button { editing = true } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        if openProfile != nil {
                            Text(person.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.forest)
                        }
                        Text(item.title).lineLimit(3).strikethrough(done)
                            .multilineTextAlignment(.leading)
                        HStack(spacing: 4) {
                            if let date = item.completedAt {
                                Text("완료")
                                Text(date, format: .dateTime.year().month().day())
                            } else {
                                if item.wantsAlert {
                                    Image(systemName: "bell.fill").accessibilityLabel("알림 설정")
                                }
                                if Calendar.current.isDate(item.dueAt, equalTo: .now, toGranularity: .year) {
                                    Text(item.dueAt, format: .dateTime.month().day().weekday().hour().minute())
                                } else {
                                    Text(item.dueAt, format: .dateTime.year().month().day().hour().minute())
                                }
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(!done && item.dueAt < .now ? Color.orange : Color.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("챙길 일을 편집합니다.")
                if let openProfile {
                    Button { openProfile(person) } label: {
                        PersonAvatar(person: person, size: 38)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("\(person.name) 프로필")
                }
            }
            .listRowInsets(EdgeInsets(top: 7, leading: 7, bottom: 7, trailing: 14))
            .contextMenu {
                Button("편집", systemImage: "pencil") { editing = true }
                if !done { postponeButtons }
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if !done { postponeButtons }
            }
            .sheet(isPresented: $editing) { FollowUpEditor(person: person, item: item) }
            .alert("변경 사항을 저장하지 못했어요", isPresented: $saveFailed) {
                Button("확인", role: .cancel) {}
            }
        }
    }

    @ViewBuilder
    private var postponeButtons: some View {
        Button("하루 미루기", systemImage: "clock.arrow.circlepath") { postpone(1) }
            .tint(.forest)
        Button("일주일 미루기", systemImage: "calendar.badge.clock") { postpone(7) }
            .tint(.indigo)
    }

    private func toggle() {
        do { try item.toggleCompletion(in: context) }
        catch { saveFailed = true }
    }

    private func postpone(_ days: Int) {
        do { try item.postpone(days: days, in: context) }
        catch { saveFailed = true }
    }
}

struct ProfileFollowUps: View {
    let person: Person
    @State private var creating = false
    @State private var expanded = false

    var body: some View {
        let active = FollowUp.upcoming(person.followUps)
        Section {
            ForEach(active.prefix(expanded ? active.count : 2)) { item in
                FollowUpRow(item: item)
            }
            if active.count > 2 {
                Button(expanded ? "접기" : "남은 \(active.count - 2)개 보기") { expanded.toggle() }
            }
            Button("챙길 일 추가", systemImage: "checklist") { creating = true }
                .accessibilityIdentifier("profile.followup")
        } header: {
            if !active.isEmpty { Text("챙길 일 \(active.count)개") }
        }
        .sheet(isPresented: $creating) { FollowUpEditor(person: person) }
    }
}
