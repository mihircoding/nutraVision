import AVFoundation
import SwiftUI
import UIKit

/// The camera for a nutrition label. Unlike `PhotoCapture` it asks for no AI consent, as the photo stays on the phone.
struct LabelCamera<Chooser: View>: View {
    let onImage: (UIImage) -> Void
    let onCancel: () -> Void
    @ViewBuilder let chooser: Chooser
    @State private var access = AVCaptureDevice.authorizationStatus(for: .video)

    var body: some View {
        if [.denied, .restricted].contains(access) {
            VStack(spacing: 12) {
                Text("Camera access is off. Allow it for NutraVision in Settings, or choose a photo of the label.")
                    .multilineTextAlignment(.center)
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .buttonStyle(.borderedProminent).tint(Theme.accent)
                chooser.buttonStyle(.bordered)
            }
            .padding()
        } else if UIImagePickerController.isSourceTypeAvailable(.camera) {
            if access == .notDetermined {
                // Asked here, as in `PhotoCapture`: after "Don't Allow" the system camera stays black.
                ProgressView().task {
                    _ = await AVCaptureDevice.requestAccess(for: .video)
                    access = AVCaptureDevice.authorizationStatus(for: .video)
                }
            } else {
                LabelCameraPicker(onImage: onImage, onCancel: onCancel).ignoresSafeArea()
            }
        } else {
            VStack(spacing: 12) {
                Text("The camera isn't available on this device.").multilineTextAlignment(.center)
                chooser.buttonStyle(.borderedProminent).tint(Theme.accent)
            }
            .padding()
        }
    }
}

private struct LabelCameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onImage: onImage, onCancel: onCancel) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let onImage: (UIImage) -> Void
        private let onCancel: () -> Void

        init(onImage: @escaping (UIImage) -> Void, onCancel: @escaping () -> Void) {
            self.onImage = onImage
            self.onCancel = onCancel
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { onImage(image) } else { onCancel() }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onCancel() }
    }
}
