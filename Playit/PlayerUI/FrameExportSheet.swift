import ImageIO
import Photos
import SwiftUI
import UIKit

struct FramePresentation: Identifiable {
    let url: URL
    var id: URL { url }
}

@MainActor
struct FrameExportSheet: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var preview: UIImage?
    @State private var exportingToFiles = false
    @State private var savingPhoto = false
    @State private var savedPhoto = false
    @State private var photoError: String?
    @State private var photosDenied = false
    @State private var pageHeight: CGFloat = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let preview {
                        Image(uiImage: preview)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            // Keeps a dark frame from melting into the sheet, like the thumbnails.
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Theme.hairline, lineWidth: 0.5))
                            .accessibilityLabel("保存的画面")
                            .frame(maxWidth: widest(preview))
                    }
                    Text("原始完整画面，不含显示增强和外挂字幕。")
                        .font(AppTypography.caption)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                    // Saving to Photos is the common case, so it is the primary action.
                    Button(action: saveToPhotos) {
                        Label(savedPhoto ? "已保存到相册" : savingPhoto ? "正在保存…" : "保存到相册",
                              systemImage: savedPhoto ? "checkmark" : "photo")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(savingPhoto || savedPhoto)
                    .accessibilityIdentifier("player.frame.savePhotos")
                    // Next to the button it is about: the end of the page can be
                    // out of sight below a tall picture.
                    if let photoError {
                        VStack(spacing: 4) {
                            Text(photoError)
                                .font(AppTypography.caption)
                                .foregroundStyle(Theme.danger)
                                .multilineTextAlignment(.center)
                            // iOS asks only once.
                            if photosDenied, let settings = URL(string: UIApplication.openSettingsURLString) {
                                Button { openURL(settings) } label: {
                                    Text("打开设置").padding(.horizontal, 16).touchArea()
                                }
                                .font(AppTypography.subheadline)
                                .accessibilityIdentifier("player.frame.openSettings")
                            }
                        }
                    }
                    ButtonPair { singleLine in
                        Button { exportingToFiles = true } label: {
                            // Both as tall as the taller one: the share symbol
                            // stands higher than the folder in larger text.
                            Label("存储到文件", systemImage: "folder")
                                .singleLineTitle(singleLine)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        .accessibilityIdentifier("player.frame.saveFiles")
                        ShareLink(item: url) {
                            Label("分享", systemImage: "square.and.arrow.up")
                                .singleLineTitle(singleLine)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        .accessibilityIdentifier("player.frame.share")
                    }
                }
                .padding(.vertical, 20)
                .insidePageMargins()
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pageHeight = $0 }
            .readingPageMargins()
            .background(Theme.bg)
            .appBar(tr("保存原帧"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        // White, as in the other sheets.
                        .foregroundStyle(Theme.text)
                        .accessibilityIdentifier("player.frame.done")
                }
            }
        }
        .appTextStyle()
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $exportingToFiles) { FrameDocumentExporter(url: url) }
        .task {
            preview = await Task.detached(priority: .userInitiated) {
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceThumbnailMaxPixelSize: 1024,
                        kCGImageSourceShouldCacheImmediately: true
                      ] as CFDictionary) else { return nil as UIImage? }
                return UIImage(cgImage: image)
            }.value
        }
    }

    /// A picture held upright filled the page and pushed the buttons out of it.
    /// At this width it takes little more than half of the height.
    private func widest(_ picture: UIImage) -> CGFloat? {
        guard pageHeight > 0, picture.size.height > 0 else { return nil }
        return pageHeight * 0.55 * picture.size.width / picture.size.height
    }

    private func saveToPhotos() {
        savingPhoto = true
        photoError = nil
        photosDenied = false
        Task {
            defer { savingPhoto = false }
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                photoError = tr("请在设置中允许 Prism 添加照片。")
                photosDenied = true
                return
            }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    _ = PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: url)
                }
                savedPhoto = true
                Haptics.success()
            } catch {
                photoError = userMessage(for: error)
            }
        }
    }
}

private struct FrameDocumentExporter: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        UIDocumentPickerViewController(forExporting: [url], asCopy: true)
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
}
