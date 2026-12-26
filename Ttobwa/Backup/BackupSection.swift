import CoreTransferable
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

private struct BackupFile: Transferable {
    static let protectedType = UTType(filenameExtension: "ttobwa", conformingTo: .data) ?? .data
    let data: Data
    let encrypted: Bool
    var type: UTType { encrypted ? Self.protectedType : .json }

    var filename: String {
        let date = Date.now.ISO8601Format(.iso8601.year().month().day())
        if !encrypted { return "또봐-암호없음-" + date }
        return "또봐-백업-" + date + (type.preferredFilenameExtension == nil ? ".ttobwa" : "")
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: protectedType) { file in file.data }
            .exportingCondition { $0.encrypted }
        DataRepresentation(exportedContentType: .json) { file in file.data }
            .exportingCondition { !$0.encrypted }
    }
}

struct BackupSection: View {
    @Environment(\.modelContext) private var context
    @State private var notice: Notice?
    @State private var exporting = false
    @State private var importing = false
    @State private var exportFile: BackupFile?
    @State private var activity: String?

    @State private var request: BackupPasswordSheet.Action?
    @State private var output: BackupPasswordSheet.Output?

    private enum Import: Sendable {
        case protectedFile(SecureBackup)
        case legacy(BackupPreview)
    }

    private enum Notice: Identifiable {
        case warn, confirm(BackupPreview), message(String, String)

        var id: Int {
            switch self {
            case .warn: 1
            case .confirm: 2
            case .message: 3
            }
        }
    }

    var body: some View {
        Section {
            Button("암호화 백업 저장", systemImage: "lock.doc") { request = .create }
                .accessibilityIdentifier("backup.create")
            Button("백업에서 복원", systemImage: "square.and.arrow.down") { importing = true }
                .accessibilityIdentifier("backup.restore")
            DisclosureGroup("다른 형식으로 내보내기") {
                Button("암호 없이 JSON 저장", systemImage: "lock.open", role: .destructive) { notice = .warn }
            }
            if let activity {
                HStack {
                    ProgressView()
                    Text(activity).foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("백업과 복원")
        } footer: {
            Text("연락처, 모임, 메모, 추억, 챙길 일과 사진을 함께 저장해요. 암호화 백업(.ttobwa)과 이전 JSON 파일 모두 복원할 수 있어요. 원본 기록은 최대 64MB까지 지원해요.")
        }
        .disabled(activity != nil)
        .alert(item: $notice, content: alert)
        .sheet(item: $request, onDismiss: handleOutput) { action in
            BackupPasswordSheet(action: action) { output = $0 }
        }
        .fileExporter(isPresented: $exporting, item: exportFile, contentTypes: [exportFile?.type ?? BackupFile.protectedType],
                      defaultFilename: exportFile?.filename) { result in
            exportFile = nil
            switch result {
            case .success: notice = .message("백업을 저장했어요", "저장한 파일은 안전한 곳에 보관해 주세요.")
            case .failure: notice = .message("파일을 저장하지 못했어요", "저장 공간과 선택한 폴더를 확인해 주세요.")
            }
        } onCancellation: {
            exportFile = nil
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.data]) { result in
            switch result {
            case .success(let url): preview(url)
            case .failure: notice = .message("파일을 열 수 없어요", "다시 선택해 주세요.")
            }
        }
    }

    private func alert(_ notice: Notice) -> Alert {
        switch notice {
        case .warn:
            return Alert(title: Text("암호 없이 내보낼까요?"),
                         message: Text("파일은 암호화되지 않아요. 이 파일을 가진 누구나 연락처와 사진, 모든 메모를 볼 수 있어요."),
                         primaryButton: .destructive(Text("암호 없이 저장"), action: exportLegacy),
                         secondaryButton: .cancel(Text("취소")))
        case .confirm(let plan):
            let date = plan.exportedAt.formatted(.dateTime.locale(Locale(identifier: "ko_KR")).year().month().day())
            let details = "\(date) 백업\n사람 \(plan.people)명 · 메모 \(plan.memos)개 · 추억 \(plan.memories)개 · 챙길 일 \(plan.followUps)개"
            let skipped = "기존 프로필 \(plan.skipped)명과 그 기록은 건너뛰어요. 이름이 같아도 ID가 다르면 별도로 추가해요.\n챙길 일의 알림은 복원 후 다시 켜 주세요."
            return Alert(title: Text("새 기록을 추가할까요?"),
                         message: Text(details + "\n\n" + skipped),
                         primaryButton: .default(Text("복원")) { restore(plan) },
                         secondaryButton: .cancel(Text("취소")))
        case .message(let title, let message):
            return Alert(title: Text(title), message: Text(message), dismissButton: .default(Text("확인")))
        }
    }

    private func handleOutput() {
        defer { output = nil }
        switch output {
        case .encrypted(let data):
            exportFile = BackupFile(data: data, encrypted: true)
            exporting = true
        case .preview(let plan):
            showPreview(plan)
        case nil: break
        }
    }

    private func exportLegacy() {
        perform("백업 파일을 준비하고 있어요", operation: { store in
            try store.export()
        }) { data in
            exportFile = BackupFile(data: data, encrypted: false)
            exporting = true
        }
    }

    private func preview(_ url: URL) {
        perform("백업을 확인하고 있어요", operation: { store -> Import in
            let data = try BackupArchive.readFile(from: url)
            if let file = try SecureBackup(detecting: data) { return .protectedFile(file) }
            return .legacy(try store.preview(BackupArchive.decode(data)))
        }) { result in
            switch result {
            case .protectedFile(let file): request = .unlock(file)
            case .legacy(let plan): showPreview(plan)
            }
        }
    }

    private func showPreview(_ plan: BackupPreview) {
        if plan.people == 0 {
            notice = .message("추가할 사람이 없어요", "백업 속 \(plan.skipped)명이 모두 등록되어 있어요. 기존 기록은 그대로 유지했어요.")
        } else {
            notice = .confirm(plan)
        }
    }

    private func restore(_ plan: BackupPreview) {
        perform("기록을 복원하고 있어요", operation: { store in
            try store.restore(plan)
        }) {
            notice = .message("복원했어요", "사람 \(plan.people)명과 메모 \(plan.memos)개, 추억 \(plan.memories)개, 챙길 일 \(plan.followUps)개를 추가했어요.")
        }
    }

    private func perform<Value: Sendable>(
        _ message: String,
        operation: @escaping @Sendable (BackupStore) throws -> Value,
        success: @escaping (Value) -> Void
    ) {
        guard activity == nil else { return }
        activity = message
        let store = BackupStore(container: context.container)
        Task { @MainActor in
            defer { activity = nil }
            do {
                let value = try await Task.detached(priority: .userInitiated) {
                    try operation(store)
                }.value
                success(value)
            } catch {
                notice = .message("작업을 완료하지 못했어요",
                                  (error as? BackupFailure)?.errorDescription ?? "파일과 저장 공간을 확인한 뒤 다시 시도해 주세요.")
            }
        }
    }
}
