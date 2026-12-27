import AVFoundation
import PhotosUI
import SwiftUI
import UIKit

enum CameraAccess {
    enum State {
        case available
        case notDetermined
        case denied
        case unavailable
    }

    static func currentState() -> State {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            return .unavailable
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return .available
        case .notDetermined:
            return .notDetermined
        case .denied, .restricted:
            return .denied
        @unknown default:
            return .denied
        }
    }

    static func requestAccess() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .video)
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    let onImagePicked: (UIImage) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: CameraPicker

        init(_ parent: CameraPicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImagePicked(image)
            } else {
                parent.onCancel()
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onCancel()
        }
    }
}

struct HomeworkImagePicker: View {
    let onPickImage: (UIImage) -> Void

    @Environment(\.openURL) private var openURL
    @State private var isCameraPresented = false
    @State private var isCameraDeniedAlertPresented = false
    @State private var isCameraUnavailableAlertPresented = false
    @State private var selectedPhotoItem: PhotosPickerItem?

    @State private var capturedImage: UIImage?
    @State private var photoError = false
    @State private var pendingCrop: PendingCrop?

    private struct PendingCrop: Identifiable {
        enum Source { case camera, photoLibrary }
        let id = UUID()
        let image: UIImage
        let source: Source
    }

    var body: some View {
        VStack(spacing: CoachTheme.Space.medium) {
            HStack(spacing: CoachTheme.Space.page) {
                CoachIcon(kind: .camera)
                VStack(alignment: .leading, spacing: CoachTheme.Space.tiny) {
                    Text("拍下题目，分步讲解").font(CoachTheme.sectionTitle)
                    Text("一次拍一道题，把题干和选项拍清楚。")
                        .font(CoachTheme.note).foregroundStyle(CoachTheme.muted)
                }
                Spacer(minLength: 0)
            }
            CoachButton(title: "拍照识题", action: handleCameraTap)
            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                Label("从相册选择", systemImage: "photo.on.rectangle")
                    .font(CoachTheme.action)
                    .foregroundStyle(CoachTheme.accent)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(CoachTheme.surface, in: RoundedRectangle(cornerRadius: CoachTheme.buttonRadius))
            }
            if selectedPhotoItem != nil { ProgressView("正在读取图片…") }
            if photoError { Text("图片读取失败，请重新选择。").foregroundStyle(CoachTheme.attention) }
        }
        .padding(CoachTheme.Space.page)
        .background(CoachTheme.lavender.gradient, in: RoundedRectangle(cornerRadius: CoachTheme.cardRadius))
        .fullScreenCover(isPresented: $isCameraPresented, onDismiss: {
            if let image = capturedImage {
                capturedImage = nil
                pendingCrop = PendingCrop(image: image, source: .camera)
            }
        }) {
            CameraPicker(
                onImagePicked: { image in
                    capturedImage = image
                    isCameraPresented = false
                },
                onCancel: {
                    isCameraPresented = false
                }
            )
            .ignoresSafeArea()
        }
        .fullScreenCover(item: $pendingCrop) { pending in
            HomeworkCropView(
                image: pending.image,
                retakeTitle: pending.source == .camera ? "重拍" : "重新选择",
                onRetake: {
                    pendingCrop = nil
                    guard pending.source == .camera else { return }
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 350_000_000)
                        isCameraPresented = true
                    }
                },
                onCancel: { pendingCrop = nil },
                onConfirm: { corrected in
                    pendingCrop = nil
                    onPickImage(corrected)
                }
            )
        }
        .task(id: selectedPhotoItem) {
            guard let item = selectedPhotoItem else { return }
            await loadPhoto(item)
        }
        .alert("无法使用相机", isPresented: $isCameraDeniedAlertPresented) {
            Button("去设置") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("请在系统设置中允许访问相机，或从相册选择图片。")
        }
        .alert("相机不可用", isPresented: $isCameraUnavailableAlertPresented) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("当前设备没有可用相机，请从相册选择图片。")
        }
    }

    private func handleCameraTap() {
        switch CameraAccess.currentState() {
        case .available:
            isCameraPresented = true
        case .notDetermined:
            Task {
                let granted = await CameraAccess.requestAccess()
                if granted {
                    isCameraPresented = true
                } else {
                    isCameraDeniedAlertPresented = true
                }
            }
        case .denied:
            isCameraDeniedAlertPresented = true
        case .unavailable:
            isCameraUnavailableAlertPresented = true
        }
    }

    @MainActor
    private func loadPhoto(_ item: PhotosPickerItem) async {
        photoError = false
        defer { if selectedPhotoItem == item { selectedPhotoItem = nil } }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else {
            if !Task.isCancelled { photoError = true }
            return
        }
        if !Task.isCancelled { pendingCrop = PendingCrop(image: image, source: .photoLibrary) }
    }
}
