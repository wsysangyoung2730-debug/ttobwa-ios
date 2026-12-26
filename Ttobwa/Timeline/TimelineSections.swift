import SwiftUI

struct TimelineSections: View {
    let person: Person

    @Environment(\.timeZone) private var timeZone

    var body: some View {
        let years = TimelineYear.grouped(for: person, timeZone: timeZone)
        if years.isEmpty {
            Section {
                ContentUnavailableView {
                    Label("아직 추억이 없어요", systemImage: "calendar")
                } description: {
                    Text("함께한 날을 기록하거나 프로필에 첫 만남 날짜를 추가해 보세요.")
                }
                AddMemoryButton(person: person)
            }
        } else {
            ForEach(years) { year in
                YearSection(person: person, year: year, showsAddButton: year.id == years.last?.id)
            }
        }
    }
}

private struct AddMemoryButton: View {
    let person: Person

    @State private var adding = false

    var body: some View {
        Button {
            adding = true
        } label: {
            Label("추억 추가", systemImage: "plus.circle")
                .font(.headline)
                .foregroundStyle(Color.forest)
                .padding(.vertical, 3)
        }
        .accessibilityIdentifier("timeline.add")
        .sheet(isPresented: $adding) {
            MemoryEditor(person: person, event: nil)
        }
    }
}

private struct YearSection: View {
    let person: Person
    let year: TimelineYear
    let showsAddButton: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = true

    var body: some View {
        Section {
            Button {
                withAnimation(reduceMotion ? nil : .snappy) { expanded.toggle() }
            } label: {
                HStack(spacing: 9) {
                    Text("\(String(year.year))년")
                        .font(.title3.bold())
                    Image(systemName: "chevron.right")
                        .font(.subheadline.bold())
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(expanded ? "펼쳐짐" : "접힘")
            .accessibilityHint(expanded ? "이 해의 추억을 접습니다." : "이 해의 추억을 펼칩니다.")
            .onChange(of: year.entries.count) { old, new in
                if new > old { expanded = true }
            }

            if expanded {
                ForEach(year.entries) { entry in
                    TimelineRow(
                        entry: entry,
                        first: entry.id == year.entries.first?.id,
                        last: entry.id == year.entries.last?.id
                    )
                }
            }

            if showsAddButton { AddMemoryButton(person: person) }
        }
    }
}

private struct TimelineRow: View {
    let entry: TimelineYear.Entry
    let first: Bool
    let last: Bool

    @State private var editingMeeting = false
    @ScaledMetric(relativeTo: .subheadline) private var dateOffset = 9.0

    var body: some View {
        Group {
            switch entry {
            case let .firstMeeting(person, _):
                Button {
                    editingMeeting = true
                } label: {
                    HStack {
                        contents
                        Image(systemName: "chevron.right")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("프로필의 첫 만남을 편집합니다.")
                .sheet(isPresented: $editingMeeting) {
                    MemoryEditor(firstMeetingOf: person)
                }
            case let .memory(event):
                NavigationLink {
                    MemoryDetailView(event: event)
                } label: {
                    contents
                }
            }
        }
        .listRowInsets(EdgeInsets(top: 0, leading: 18, bottom: 0, trailing: 16))
        .alignmentGuide(.listRowSeparatorLeading) { _ in last ? 0 : 26 }
    }

    private var contents: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.date, format: .dateTime.month().day().locale(Locale(identifier: "ko_KR")))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(entry.title)
                .font(.headline)
                .lineLimit(2)
            if !entry.summary.isEmpty {
                Text(entry.summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            if case let .memory(event) = entry,
               let data = event.photo, let image = UIImage(data: data) {
                Color.clear
                    .aspectRatio(3, contentMode: .fit)
                    .overlay { Image(uiImage: image).resizable().scaledToFill() }
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.top, 6)
                    .accessibilityLabel("사진")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 10)
        .padding(.leading, 26)
        .overlay(alignment: .leading) {
            VStack(spacing: 2) {
                Color.forest.opacity(first ? 0 : 0.3)
                    .frame(width: 2, height: dateOffset + 2)
                Circle().strokeBorder(Color.forest, lineWidth: 2.5)
                    .frame(width: 12, height: 12)
                Color.forest.opacity(last ? 0 : 0.3)
                    .frame(width: 2)
            }
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}
