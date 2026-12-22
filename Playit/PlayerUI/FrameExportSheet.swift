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
    @State private var preview: UIImage?
    @State private var exportingToFiles = false
    @State private var savingPhoto = false
    @State private var savedPhoto = false
    @State private var photoError: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let preview {
                        Image(uiImage: preview)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            // Keeps a dark frame from melting into the sheet, like the thumbnails.
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Theme.hairline, lineWidth: 0.5))
                            .accessibilityLabel("保存的画面")
                    }
                    Text("原始完整画面，不含显示增强和外挂字幕。")
                        .font(AppTypography.caption)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                    // Saving to Photos is the common case, so it is the primary action.
                    Button(action: saveToPhotos) {
                        Label(savedPhoto ? "已保存到相册" : savingPhoto ? "正在保存…" : "保存到相册",
                              systemImage: savedPhoto ? "checkmark" : "photo")
                            .frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(savingPhoto || savedPhoto)
                    .accessibilityIdentifier("player.frame.savePhotos")
                    ButtonPair { singleLine in
                        Button { exportingToFiles = true } label: {
                            Label("存储到文件", systemImage: "folder")
                                .singleLineTitle(singleLine)
                                .frame(maxWidth: .infinity, minHeight: 36)
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        .accessibilityIdentifier("player.frame.saveFiles")
                        ShareLink(item: url) {
                            Label("分享", systemImage: "square.and.arrow.up")
                                .singleLineTitle(singleLine)
                                .frame(maxWidth: .infinity, minHeight: 36)
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        .accessibilityIdentifier("player.frame.share")
                    }
                    if let photoError {
                        Text(photoError).font(AppTypography.caption).foregroundStyle(Theme.danger)
                    }
                }
                .padding(20)
            }
            .background(Theme.bg)
            .navigationTitle("保存原帧")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.bg, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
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

    private func saveToPhotos() {
        savingPhoto = true
        photoError = nil
        Task {
            defer { savingPhoto = false }
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                photoError = tr("请在设置中允许 Prism 添加照片。")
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
