import SwiftUI

struct CircleFilterBar: View {
    let groups: [SocialCircle]
    let hasUnassigned: Bool
    @Binding var selection: CircleFilter

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    option(.all, title: "모임 전체")
                    ForEach(groups) { group in
                        option(.group(group.id), title: group.name)
                    }
                    if hasUnassigned { option(.unassigned, title: "미분류") }
                }
            }
            .scrollIndicators(.hidden)
            .onChange(of: selection) { _, updated in
                withAnimation { reader.scrollTo(updated) }
            }
            .onAppear { reader.scrollTo(selection) }
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("모임별 보기")
    }

    private func option(_ item: CircleFilter, title: String) -> some View {
        let selected = item == selection
        return Button {
            selection = selected ? .all : item
        } label: {
            HStack(spacing: 5) {
                if selected { Image(systemName: "checkmark").font(.caption.bold()) }
                Text(title).font(.subheadline.weight(.medium)).lineLimit(1)
            }
            .foregroundStyle(selected ? Color.forest : Color.secondary)
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(selected ? Color.forest.opacity(0.14) : Color(uiColor: .secondarySystemGroupedBackground),
                        in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .id(item)
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
