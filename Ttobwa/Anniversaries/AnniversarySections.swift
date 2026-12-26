import SwiftUI

struct AnniversarySections: View {
    let people: [Person]
    let today: Date
    @State private var planning: AnniversaryDigest.Birthday?

    @Environment(\.timeZone) private var timeZone

    var body: some View {
        let digest = AnniversaryDigest(people: people, today: today, timeZone: timeZone)
        AnniversarySection(title: "다가오는 생일", symbol: "birthday.cake", items: digest.birthdays) { birthday in
            NavigationLink {
                PersonDetailView(person: birthday.person)
            } label: {
                AnniversaryRow(
                    person: birthday.person,
                    detail: birthdayDetail(birthday),
                    timing: daysAway(birthday.daysAway),
                    highlight: birthday.daysAway == 0
                )
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button("생일 챙기기", systemImage: "birthday.cake") { planning = birthday }
                    .tint(.pink)
            }
            .contextMenu {
                Button("생일 챙기기", systemImage: "birthday.cake") { planning = birthday }
            }
            .accessibilityHint("길게 눌러 생일을 챙길 일에 추가할 수 있어요.")
        }
        .sheet(item: $planning) { birthday in
            FollowUpEditor(person: birthday.person, suggestion: "생일 축하하기", initialDay: birthday.date)
        }
        AnniversarySection(title: "지난 오늘", symbol: "clock.arrow.circlepath", items: digest.recollections) { memory in
            NavigationLink {
                PersonDetailView(person: memory.person, initialTab: .timeline)
            } label: {
                AnniversaryRow(
                    person: memory.person,
                    detail: memory.title,
                    timing: "\(memory.yearsAgo)년 전",
                    highlight: false
                )
            }
        }
    }

    private func birthdayDetail(_ birthday: AnniversaryDigest.Birthday) -> String {
        if birthday.observedEarly { return "2월 29일생 · 올해는 2월 28일에 표시" }
        let format = Date.FormatStyle(locale: Locale(identifier: "ko_KR"), timeZone: timeZone)
        let date = birthday.date.formatted(format.month().day())
        return "\(date) · \(birthday.person.subtitle)"
    }

    private func daysAway(_ days: Int) -> String {
        switch days {
        case 0: "오늘"
        case 1: "내일"
        default: "\(days)일 뒤"
        }
    }
}

private struct AnniversarySection<Item: Identifiable, Row: View>: View {
    let title: String
    let symbol: String
    let items: [Item]
    let row: (Item) -> Row

    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let limit = 3

    var body: some View {
        if !items.isEmpty {
            Section {
                ForEach(items.prefix(expanded ? items.count : limit), content: row)
                if items.count > limit {
                    Button {
                        withAnimation(reduceMotion ? nil : .snappy) { expanded.toggle() }
                    } label: {
                        Label(expanded ? "접기" : "\(items.count - limit)건 더 보기",
                              systemImage: expanded ? "chevron.up" : "chevron.down")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.forest)
                    }
                    .accessibilityLabel(expanded ? "\(title) 접기" : "\(title) \(items.count - limit)건 더 보기")
                }
            } header: {
                Label(title, systemImage: symbol)
            }
        }
    }
}

private struct AnniversaryRow: View {
    let person: Person
    let detail: String
    let timing: String
    let highlight: Bool

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3))
            : AnyLayout(HStackLayout(spacing: 8))

        HStack(spacing: 12) {
            PersonAvatar(person: person, size: 40)
            layout {
                VStack(alignment: .leading, spacing: 3) {
                    Text(person.name).font(.headline)
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(timing)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(highlight ? Color.forest : Color.secondary)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
