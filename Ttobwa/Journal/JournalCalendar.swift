import SwiftUI

struct JournalCalendar: View {
    let people: [Person]
    let filter: RecordFilter
    let query: String
    let today: Date
    @Binding var selection: Date
    let add: (Date?) -> Void
    @Binding var selectedProfile: Person?
    @State private var planning = false
    @Environment(\.timeZone) private var timeZone

    var body: some View {
        let month = JournalMonth(people: people, containing: selection, filter: filter,
                                 query: query, timeZone: timeZone)
        Section {
            MonthGrid(month: month, selection: $selection, today: today, isSearching: !query.trimmed.isEmpty)
                .listRowInsets(EdgeInsets(top: 6, leading: 8, bottom: 14, trailing: 8))
        }

        if let day = month.days.first(where: { month.calendar.isDate($0.date, inSameDayAs: selection) }) {
            Section {
                ForEach(day.birthdays) { birthday in
                    NavigationLink {
                        PersonDetailView(person: birthday.person)
                    } label: {
                        HStack(spacing: 12) {
                            PersonAvatar(person: birthday.person, size: 36)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(birthday.person.name).font(.headline)
                                Label(birthday.observedEarly ? "2월 29일생 · 하루 일찍 표시" : "생일",
                                      systemImage: "birthday.cake")
                                    .font(.subheadline)
                                    .foregroundStyle(.pink)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                ForEach(day.plans) { item in
                    FollowUpRow(item: item, openProfile: { selectedProfile = $0 })
                }
                ForEach(day.entries) { JournalLink(entry: $0) }
                if day.entries.isEmpty && day.birthdays.isEmpty && day.plans.isEmpty {
                    Text(emptyMessage).font(.subheadline).foregroundStyle(.secondary)
                }
                if query.trimmed.isEmpty {
                    if people.isEmpty {
                        Button("사람 추가", systemImage: "person.badge.plus") { add(nil) }
                    } else if filter != .memos, month.calendar.compare(selection, to: today, toGranularity: .day) != .orderedDescending {
                        Button("이날 추억 추가", systemImage: "plus.circle") { add(day.date) }
                            .accessibilityIdentifier("calendar.addMemory")
                    } else if filter == .memos, month.calendar.isDate(selection, inSameDayAs: today) {
                        Button("메모 추가", systemImage: "plus.circle") { add(nil) }
                    }
                    if !people.isEmpty, filter == .all,
                       month.calendar.compare(selection, to: today, toGranularity: .day) != .orderedAscending {
                        Button("이날 챙길 일 추가", systemImage: "checklist") { planning = true }
                            .accessibilityIdentifier("calendar.addPlan")
                    }
                }
            } header: {
                Text(day.date, format: .dateTime.month().day().weekday(.wide))
                    .font(.headline)
                    .foregroundStyle(.primary)
            }
            .sheet(isPresented: $planning) { NewFollowUp(initialDay: day.date) }
        }
    }

    private var emptyMessage: String {
        if !query.trimmed.isEmpty { return "이날은 검색어와 일치하는 기록이 없어요." }
        switch filter {
        case .all: return "이날 남긴 기록이 없어요."
        case .memories: return "이날 남긴 추억이 없어요."
        case .memos: return "이날 작성한 메모가 없어요."
        }
    }
}

private struct MonthGrid: View {
    let month: JournalMonth
    @Binding var selection: Date
    let today: Date
    let isSearching: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                Text(selection, format: .dateTime.year().month(.wide))
                    .font(.title3.bold())
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                jumpButton(-1)
                jumpButton(1)
            }
            .padding(.leading, 10)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 0), count: 7), spacing: 2) {
                ForEach(["일", "월", "화", "수", "목", "금", "토"], id: \.self) { weekday in
                    Text(weekday).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                ForEach(0..<month.leadingSpaces, id: \.self) { _ in
                    Color.clear.frame(height: 1).accessibilityHidden(true)
                }
                ForEach(month.days) { day in
                    dayButton(day)
                }
            }
            Divider().padding(.horizontal, 8)
            if month.totals.isEmpty {
                Text(isSearching ? "이달의 검색 결과가 없어요." : "이달에 표시할 항목이 없어요.")
                    .foregroundStyle(.secondary)
                    .font(.subheadline)
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { legend }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 6) { legend }
                }
            }
        }
    }

    private func jumpButton(_ direction: Int) -> some View {
        let backward = direction < 0
        return Button {
            move(months: direction)
        } label: {
            Image(systemName: backward ? "chevron.left" : "chevron.right")
                .font(.body.bold())
                .foregroundStyle(Color.forest)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(backward ? "이전 달" : "다음 달")
        .accessibilityIdentifier(backward ? "calendar.previous" : "calendar.next")
        .contextMenu {
            Button(backward ? "1년 전" : "1년 뒤") { move(months: direction * 12) }
        }
    }

    private func move(months: Int) {
        guard let date = month.calendar.date(byAdding: .month, value: months, to: selection) else { return }
        selection = date
    }

    private func dayButton(_ day: JournalMonth.Day) -> some View {
        let selected = month.calendar.isDate(day.date, inSameDayAs: selection)
        let isToday = month.calendar.isDate(day.date, inSameDayAs: today)
        let counts = day.counts
        let summary = JournalMonth.Marker.allCases.compactMap { item in
            counts[item].map { "\(item.rawValue) \($0)건" }
        }.joined(separator: ", ")

        return Button {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { selection = day.date }
        } label: {
            VStack(spacing: 2) {
                Text("\(day.number)")
                    .font(.body.weight(selected || isToday ? .bold : .regular).monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.55)
                    .padding(.horizontal, 3)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .foregroundStyle(selected ? Color(uiColor: .systemBackground) : Color.primary)
                    .background {
                        if selected {
                            Circle().fill(Color.forest)
                        } else if isToday {
                            Circle().strokeBorder(Color.forest, lineWidth: 1.5)
                        }
                    }
                HStack(spacing: 1) {
                    ForEach(JournalMonth.Marker.allCases, id: \.self) { item in
                        if counts[item] != nil { item.symbol }
                    }
                }
                .frame(height: 8)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(day.date, format: .dateTime.year().month().day().weekday(.wide)))
        .accessibilityValue([isToday ? "오늘" : "", summary.isEmpty ? "기록 없음" : summary]
            .filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("calendar.day.\(day.number)")
    }

    private var legend: some View {
        ForEach(JournalMonth.Marker.allCases, id: \.self) { item in
            if let count = month.totals[item] {
                HStack(spacing: 4) {
                    item.symbol
                    Text("\(item.rawValue) \(count)").font(.caption.weight(.medium))
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private extension JournalMonth.Marker {
    @ViewBuilder var symbol: some View {
        switch self {
        case .memory: Circle().fill(Color.forest).frame(width: 6, height: 6)
        case .meeting: Rectangle().fill(.orange).frame(width: 5, height: 5).rotationEffect(.degrees(45))
        case .memo: RoundedRectangle(cornerRadius: 1).fill(.blue).frame(width: 6, height: 6)
        case .followUp: Image(systemName: "checkmark").font(.system(size: 7, weight: .bold)).foregroundStyle(.indigo).accessibilityHidden(true)
        case .birthday: Image(systemName: "heart.fill").font(.system(size: 7)).foregroundStyle(.pink).accessibilityHidden(true)
        }
    }
}
