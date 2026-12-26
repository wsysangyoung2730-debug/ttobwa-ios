import SwiftData
import SwiftUI
import UIKit

struct MemoSections: View {
    @Environment(\.modelContext) private var context
    let person: Person
    @State private var isAdding = false
    @State private var editing: Memo?
    @State private var planning: Memo?
    @State private var pendingDeletion: Memo?
    @State private var showDeleteConfirmation = false
    @State private var showError = false
    @State private var query = ""

    private var records: [Memo] {
        let search = RecordSearch(query)
        return person.memos.filter { memo in
            search.containsAllWords(in: memo.text)
        }.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            return lhs.createdAt > rhs.createdAt
        }
    }

    var body: some View {
        let filtered = records
        Section {
            if person.memos.count > 5 || !query.isEmpty {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("이 사람의 메모 검색", text: $query)
                        .submitLabel(.search)
                    if !query.isEmpty {
                        Button("검색어 지우기", systemImage: "xmark.circle.fill") { query = "" }
                            .labelStyle(.iconOnly)
                            .foregroundStyle(.secondary)
                            .buttonStyle(.borderless)
                    }
                }
            }
            if person.memos.isEmpty {
                Text("좋아하는 메뉴나 다음에 물어보고 싶은 이야기를 적어 보세요.")
                    .foregroundStyle(.secondary)
            } else if filtered.isEmpty {
                Text("일치하는 메모가 없어요.")
                    .foregroundStyle(.secondary)
            }
            ForEach(filtered) { memo in
                memoRow(memo)
            }
            Button("메모 추가", systemImage: "plus.circle") { isAdding = true }
        } header: {
            Text("메모 \(filtered.count)개")
        }
        .sheet(isPresented: $isAdding) { MemoEditor(person: person) }
        .sheet(item: $planning) { memo in
            FollowUpEditor(person: person, suggestion: memo.text)
        }
        .sheet(item: $editing) { MemoEditor(person: person, memo: $0) }
        .alert("메모를 삭제할까요?", isPresented: $showDeleteConfirmation, presenting: pendingDeletion) { memo in
            Button("삭제", role: .destructive) {
                context.delete(memo)
                commit()
                pendingDeletion = nil
            }
            Button("취소", role: .cancel) { pendingDeletion = nil }
        } message: { _ in
            Text("메모는 복구할 수 없어요. 프로필에 반영한 내용은 그대로 남아요.")
        }
        .alert("변경 사항을 저장하지 못했어요", isPresented: $showError) {
            Button("확인", role: .cancel) {}
        }
    }

    private func memoRow(_ memo: Memo) -> some View {
        Button {
            editing = memo
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 5) {
                    if memo.isPinned {
                        Image(systemName: "pin.fill")
                            .foregroundStyle(.tint)
                            .accessibilityLabel("고정됨")
                    }
                    Text(memo.createdAt, format: .dateTime.year().month().day().hour().minute())
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
                Text(memo.text)
                    .foregroundStyle(.primary)
                    .lineLimit(5)
                    .multilineTextAlignment(.leading)
                if memo.updatedAt.timeIntervalSince(memo.createdAt) > 1 {
                    Text("수정 \(memo.updatedAt, format: .dateTime.year().month().day().hour().minute())")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("전체 내용 보기 및 편집")
        .swipeActions(edge: .leading) { pinButton(for: memo) }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) { deleteButton(for: memo) }
        .contextMenu {
            Button("편집", systemImage: "pencil") { editing = memo }
            pinButton(for: memo)
            Button("챙길 일로 추가", systemImage: "checklist") { planning = memo }
            Button("복사", systemImage: "doc.on.doc") { UIPasteboard.general.string = memo.text }
            deleteButton(for: memo)
        }
    }

    private func pinButton(for memo: Memo) -> some View {
        Button(memo.isPinned ? "고정 해제" : "고정", systemImage: memo.isPinned ? "pin.slash" : "pin") {
            memo.isPinned.toggle()
            commit()
        }
        .tint(.orange)
    }

    private func deleteButton(for memo: Memo) -> some View {
        Button("삭제", systemImage: "trash", role: .destructive) {
            pendingDeletion = memo
            showDeleteConfirmation = true
        }
    }

    private func commit() {
        person.updatedAt = .now
        do {
            try context.commitChanges()
        } catch {
            showError = true
        }
    }
}
