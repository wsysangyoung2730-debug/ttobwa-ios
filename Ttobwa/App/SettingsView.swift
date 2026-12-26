import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var people: [Person]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("사람", value: "\(people.count)명")
                    LabeledContent("메모", value: "\(people.reduce(0) { $0 + $1.memos.count })개")
                    LabeledContent("챙길 일", value: "\(people.reduce(0) { $0 + $1.followUps.filter { $0.completedAt == nil }.count })개")
                    LabeledContent("모임", value: "\(SocialCircle.directory(people).count)개")
                    LabeledContent("추억", value: "\(people.reduce(0) { $0 + $1.memories.count })개")
                } header: {
                    Text("나의 기록")
                } footer: {
                    Text("또봐는 이 기기에 기록을 저장해요. 앱을 삭제하면 기록도 함께 삭제돼요.")
                }
                LockSection()
                BackupSection()
                Section("또봐 정보") {
                    NavigationLink("사용 방법") { GuideView() }
                    LabeledContent("버전", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                }
            }
            .navigationTitle("설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("완료") { dismiss() } }
            }
        }
    }
}

private struct GuideView: View {
    var body: some View {
        List {
            Section("사람") {
                Text("이름이나 별명만으로 시작할 수 있어요. 사람을 오른쪽으로 쓸어 즐겨찾기에 추가하거나 왼쪽으로 쓸어 편집하세요.")
                Text("모임을 여러 개 고를 수 있어요. ‘친구’와 ‘독서 모임’을 함께 선택하면 그 모임에서 만난 친구만 보여요.")
                Text("관계를 바꿔도 기록은 유지돼요. 접힌 항목을 펼치면 어떤 관계에서든 세부 정보를 남길 수 있어요.")
            }
            Section("메모") {
                Text("‘고양이를 좋아하고 요즘 수영을 배우고 있어요’처럼 적으면 기기에서 문장을 분석해 취향을 제안해요. 선택한 항목만 프로필에 반영해요.")
                Text("‘딸기랑 수박을 좋아해’처럼 적으면 취향을 나눠 보여 줘요. 제안이 잘못됐다면 연필을 눌러 고치세요. 소속과 직업은 항목 이름 뒤에 콜론을 붙여 적어 보세요.")
                Text("메모를 수정하거나 지워도 이전에 프로필에 반영한 내용은 남아요. 바꾸려면 프로필에서 편집하세요.")
            }
            Section("추억") {
                Text("타임라인에는 함께한 날짜와 사진을 남겨 보세요. 첫 만남은 프로필과 날짜를 공유해요.")
                Text("새 추억의 ‘함께한 사람’에서 다른 사람을 선택하면 각자 타임라인에 별도로 저장해요. 나중에 한 사람의 기록만 고칠 수도 있어요.")
            }
            Section("달력과 챙길 일") {
                Text("기록 탭의 달력을 눌러 날짜별로 추억과 약속을 확인해 보세요. 화살표를 길게 누르면 연도별로 이동해요.")
                Text("다음에 연락할 날은 프로필에서 추가해요. 메모나 다가오는 생일을 길게 눌러 챙길 일로 만들 수도 있어요.")
                Text("일을 왼쪽으로 쓸어 하루나 일주일 미뤄 보세요. 동그라미를 누르면 완료되고, 완료 목록에서 다시 누르면 예정으로 돌아와요.")
                Text("알림은 원하는 일만 켜 주세요. 가까운 알림부터 60개씩 예약해요. 화면에 이름과 메모는 표시하지 않아요.")
            }
            Section("백업") {
                Text("설정에서 암호화 백업을 만들 수 있어요. 암호를 잊으면 파일을 다시 열 수 없어요. 복원할 때 이미 등록된 사람의 기록은 건너뛰며, 알림은 다시 켜야 해요.")
            }
            Section("검색") {
                Text("‘#독서모임’처럼 #을 붙이면 모임 이름으로 찾아요.")
                Text("‘부산 라떼’처럼 여러 단서를 띄어 쓰면 프로필과 기록에 그 단어가 모두 있는 사람을 찾을 수 있어요.")
            }
        }
        .navigationTitle("사용 방법")
        .navigationBarTitleDisplayMode(.inline)
    }
}
