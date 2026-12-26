import SwiftUI
import PhotosUI
import ImageIO

extension Color {
    static let forest = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.42, green: 0.85, blue: 0.69, alpha: 1)
            : UIColor(red: 0.14, green: 0.43, blue: 0.32, alpha: 1)
    })
}

struct PersonAvatar: View {
    let person: Person
    let size: CGFloat

    var body: some View {
        Group {
            if let data = person.photo, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                let tone = [Color.forest, .orange, .indigo, .pink, .teal][Int(person.id.uuid.0) % 5]
                ZStack {
                    Circle().fill(tone.opacity(0.17))
                    Text(person.monogram)
                        .font(.system(size: size * 0.43, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .foregroundStyle(.primary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

struct PhotoField: View {
    @Binding var data: Data?
    let isPortrait: Bool
    @State private var item: PhotosPickerItem?
    @Binding var loading: Bool
    @State private var failed = false

    var body: some View {
        VStack(spacing: 12) {
            if let data, let image = UIImage(data: data) {
                Color.clear
                    .frame(width: isPortrait ? 92 : nil, height: isPortrait ? 92 : 164)
                    .frame(maxWidth: isPortrait ? 92 : .infinity)
                    .overlay { Image(uiImage: image).resizable().scaledToFill() }
                    .clipShape(RoundedRectangle(cornerRadius: isPortrait ? 46 : 14))
                    .accessibilityLabel("선택한 사진")
            }
            HStack {
                PhotosPicker(selection: Binding(
                    get: { item },
                    set: { value in
                        item = value
                        loading = value != nil
                    }
                ), matching: .images) {
                    Label(data == nil ? "사진 추가" : "사진 변경", systemImage: "photo.badge.plus")
                }
                if loading {
                    ProgressView()
                } else if data != nil {
                    Spacer()
                    Button("사진 제거", role: .destructive) { data = nil }
                }
            }
            .buttonStyle(.borderless)
        }
        .task(id: item) {
            guard let selection = item else { return }
            defer {
                if item == selection {
                    loading = false
                    item = nil
                }
            }
            do {
                guard let source = try await selection.loadTransferable(type: Data.self),
                      let jpeg = await Self.convert(source, limit: isPortrait ? 600 : 1800)
                else { throw CocoaError(.fileReadCorruptFile) }
                try Task.checkCancellation()
                data = jpeg
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
        .alert("사진을 읽을 수 없어요", isPresented: $failed) { Button("확인") {} }
    }

    // Downsample before decoding and keep only the rendered pixels, without source location metadata.
    private nonisolated static func convert(_ data: Data, limit: Int) async -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: limit
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image).jpegData(compressionQuality: 0.82)
    }
}
