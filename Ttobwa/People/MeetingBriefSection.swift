import SwiftUI

struct MeetingBriefSection: View {
    private let person: Person
    private let brief: MeetingBrief
    @State private var editing: Memo?

    init(person: Person) {
        self.person = person
        brief = MeetingBrief(person: person)
    }

    var isEmpty: Bool { brief.isEmpty }

    var body: some View {
        if !isEmpty {
            Section("다음 만남 전에") {
                ForEach(brief.pinned) { memo in
                    Button {
                        editing = memo
                    } label: {
                        Label {
                            Text(memo.text)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        } icon: {
                            Image(systemName: "pin.fill").foregroundStyle(Color.forest)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("고정 메모, \(memo.text)")
                    .accessibilityHint("메모를 열어 편집합니다.")
                }
                if let event = brief.latest {
                    NavigationLink {
                        MemoryDetailView(event: event)
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(event.date, format: .dateTime.year().month().day())
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(event.title).lineLimit(2)
                            }
                        } icon: {
                            Image(systemName: "calendar").foregroundStyle(Color.forest)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityHint("최근 추억을 엽니다.")
                    }
                }
            }
            .sheet(item: $editing) { memo in
                MemoEditor(person: person, memo: memo)
            }
        }
    }
}
