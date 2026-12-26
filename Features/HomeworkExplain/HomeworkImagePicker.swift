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

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("选择作业题目图片")
                .font(.headline)

            HStack(spacing: 12) {
                Button {
                    handleCameraTap()
                } label: {
                    Label("拍照", systemImage: "camera")
                }
                .buttonStyle(.borderedProminent)

                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Label("相册", systemImage: "photo.on.rectangle")
                }
                .buttonStyle(.bordered)
            }

            Text("示例题目")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(HomeworkSamples.all) { sample in
                        Button {
                            if let image = HomeworkSamples.image(for: sample) {
                                onPickImage(image)
                            }
                        } label: {
                            VStack(spacing: 6) {
                                if let image = HomeworkSamples.image(for: sample) {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 120, height: 80)
                                        .clipped()
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                                Text(sample.title)
                                    .font(.caption)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $isCameraPresented) {
            CameraPicker(
                onImagePicked: { image in
                    isCameraPresented = false
                    onPickImage(image)
                },
                onCancel: {
                    isCameraPresented = false
                }
            )
            .ignoresSafeArea()
        }
        .onChange(of: selectedPhotoItem) { _, item in
            guard let item else { return }
            Task {
                await loadPhoto(item)
            }
        }
        .alert("无法使用相机", isPresented: $isCameraDeniedAlertPresented) {
            Button("去设置") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("请在系统设置中允许访问相机，或改用相册与示例题目。")
        }
        .alert("相机不可用", isPresented: $isCameraUnavailableAlertPresented) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("当前设备没有可用相机，请从相册选择或使用示例题目。")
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
        defer { selectedPhotoItem = nil }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else {
            return
        }
        onPickImage(image)
    }
}
