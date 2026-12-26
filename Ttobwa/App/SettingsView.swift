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
                Text("관계를 바꿔도 기록은 유지돼요. 접힌 항목을 펼치면 어떤 관계에서든 세부 정보를 남길 수 있어요.")
            }
            Section("메모") {
                Text("‘고양이를 좋아하고 요즘 수영을 배우고 있어요’처럼 적으면 기기에서 문장을 분석해 취향을 제안해요. 선택한 항목만 프로필에 반영해요.")
                Text("메모를 수정하거나 지워도 이전에 프로필에 반영한 내용은 남아요. 바꾸려면 프로필에서 편집하세요.")
            }
            Section("추억") {
                Text("타임라인에는 함께한 날짜와 사진을 남겨 보세요. 첫 만남은 프로필과 날짜를 공유해요.")
            }
            Section("검색") {
                Text("‘부산 라떼’처럼 여러 단서를 띄어 쓰면 프로필과 기록에 그 단어가 모두 있는 사람을 찾을 수 있어요.")
            }
        }
        .navigationTitle("사용 방법")
        .navigationBarTitleDisplayMode(.inline)
    }
}
