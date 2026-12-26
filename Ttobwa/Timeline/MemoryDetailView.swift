import SwiftData
import SwiftUI

struct MemoryDetailView: View {
    let event: MemoryEvent

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var editing = false
    @State private var confirmingDelete = false
    @State private var deleteFailed = false

    var body: some View {
        Group {
            if event.modelContext != nil, let person = event.person {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 10) {
                            PersonAvatar(person: person, size: 36)
                            Text(person.name).font(.headline)
                        }
                        .accessibilityElement(children: .combine)
                        Text(event.title)
                            .font(.title.bold())
                            .accessibilityAddTraits(.isHeader)
                        VStack(alignment: .leading, spacing: 8) {
                            Label {
                                Text(event.date, format: .dateTime.year().month().day().locale(Locale(identifier: "ko_KR")))
                            } icon: {
                                Image(systemName: "calendar")
                            }
                            if !event.place.isEmpty {
                                Label(event.place, systemImage: "mappin.and.ellipse")
                            }
                        }
                        .foregroundStyle(.secondary)
                        if let data = event.photo, let image = UIImage(data: data) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .accessibilityLabel("추억 사진")
                        }
                        if !event.details.isEmpty {
                            Text(event.details).lineSpacing(5)
                        }
                    }
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                }
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button("편집", systemImage: "square.and.pencil") { editing = true }
                            .labelStyle(.titleAndIcon)
                    }
                    ToolbarItem(placement: .destructiveAction) {
                        Button("추억 삭제", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                            .confirmationDialog("이 추억을 삭제할까요?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                                Button("삭제", role: .destructive) { delete(person: person) }
                                Button("취소", role: .cancel) {}
                            } message: {
                                Text("추억과 함께 저장한 사진도 삭제돼요. 되돌릴 수 없어요.")
                            }
                    }
                }
                .sheet(isPresented: $editing) {
                    MemoryEditor(person: person, event: event)
                }
            }
        }
        .navigationTitle("추억")
        .navigationBarTitleDisplayMode(.inline)
        .alert("추억을 삭제하지 못했어요", isPresented: $deleteFailed) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("잠시 후 다시 시도해 주세요.")
        }
    }

    private func delete(person: Person) {
        person.updatedAt = .now
        context.delete(event)
        do {
            try context.commitChanges()
            dismiss()
        } catch {
            deleteFailed = true
        }
    }
}
