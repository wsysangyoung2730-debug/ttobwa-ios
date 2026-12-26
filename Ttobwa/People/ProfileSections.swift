import SwiftUI

struct ProfileSections: View {
    let person: Person
    @Environment(\.openURL) private var openURL
    @State private var couldNotOpen = false

    private var hasMeeting: Bool {
        person.metDate != nil || !person.metPlace.isEmpty || !person.metContext.isEmpty
    }

    private var hasInfo: Bool {
        person.birthday != nil || [person.organization, person.occupation, person.mbti,
            person.likes, person.dislikes, person.hobbies, person.traits].contains { !$0.isEmpty }
    }

    var body: some View {
        let brief = MeetingBriefSection(person: person)
        let hasPlans = person.followUps.contains { $0.completedAt == nil }
        if hasPlans { ProfileFollowUps(person: person) }
        if hasMeeting {
            Section("첫 만남") {
                if let date = person.metDate {
                    LabeledContent("날짜", value: date.formatted(
                        .dateTime.locale(Locale(identifier: "ko_KR")).year().month().day()
                    ))
                }
                ProfileItem(title: "장소", value: person.metPlace)
                ProfileItem(title: "계기", value: person.metContext)
            }
        }
        brief
        if !person.circles.isEmpty {
            Section("함께하는 모임") {
                ForEach(person.circles, id: \.self) { name in
                    NavigationLink {
                        CircleMembersView(name: name)
                    } label: {
                        Label(name, systemImage: "person.3").foregroundStyle(.primary)
                    }
                    .accessibilityHint("같은 모임의 사람을 봅니다.")
                }
            }
        }
        if hasInfo {
            Section("기본 정보") {
                ProfileItem(title: "소속", value: person.organization, icon: "building.2")
                ProfileItem(title: "직업", value: person.occupation, icon: "briefcase")
                if let date = person.birthday {
                    ProfileItem(title: "생일", value: "\(MonthDay.month(of: date))월 \(MonthDay.day(of: date))일",
                                icon: "birthday.cake")
                }
                ProfileItem(title: "MBTI", value: person.mbti, icon: "square.grid.2x2")
                ProfileItem(title: "좋아해요", value: person.likes, icon: "heart")
                ProfileItem(title: "싫어해요", value: person.dislikes, icon: "minus.circle")
                ProfileItem(title: "취미", value: person.hobbies, icon: "mountain.2")
                ProfileItem(title: "특징", value: person.traits, icon: "text.quote")
            }
        }
        if !person.phone.isEmpty || !person.instagram.isEmpty {
            Section("연락처") {
                contact(person.phone, icon: "phone", action: "전화 걸기", url: ProfileContact.phoneURL(person.phone))
                if !person.instagram.isEmpty {
                    contact("@" + person.instagram, icon: "camera", action: "인스타그램 열기",
                            url: ProfileContact.instagramURL(person.instagram))
                }
            }
            .alert("연락처를 열 수 없어요", isPresented: $couldNotOpen) {
                Button("확인", role: .cancel) {}
            } message: {
                Text("이 기기에서 사용할 수 있는 앱과 연락처 정보를 확인해 주세요.")
            }
        }
        if !hasPlans { ProfileFollowUps(person: person) }
        if !hasPlans && !hasInfo && !hasMeeting && person.circles.isEmpty && brief.isEmpty && person.phone.isEmpty && person.instagram.isEmpty {
            Section {
                ContentUnavailableView("아직 프로필이 비어 있어요", systemImage: "person.text.rectangle",
                    description: Text("편집을 눌러 첫 만남이나 취향을 남겨 보세요."))
            }
        }
    }

    @ViewBuilder
    private func contact(_ value: String, icon: String, action: String, url: URL?) -> some View {
        if !value.isEmpty {
            if let url {
                Button {
                    openURL(url) { accepted in couldNotOpen = !accepted }
                } label: {
                    HStack {
                        Label(value, systemImage: icon)
                        Spacer()
                        Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("\(action), \(value)")
                .contextMenu {
                    Button("복사", systemImage: "doc.on.doc") { UIPasteboard.general.string = value }
                }
            } else {
                Label(value, systemImage: icon).textSelection(.enabled)
            }
        }
    }
}

private struct ProfileItem: View {
    let title: String
    let value: String
    var icon: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if !value.isEmpty {
            Group {
                if typeSize.isAccessibilitySize || value.count > 19 || value.contains("\n") {
                    VStack(alignment: .leading, spacing: 6) {
                        label
                        Text(value).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    LabeledContent { Text(value).multilineTextAlignment(.trailing) } label: { label }
                }
            }
            .textSelection(.enabled)
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private var label: some View {
        if let icon {
            Label { Text(title) } icon: { Image(systemName: icon).foregroundStyle(Color.forest) }
        } else {
            Text(title)
        }
    }
}
