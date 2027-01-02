import AVFoundation
import SwiftUI
import UIKit

/// The first step of an AI scan: asks for consent, then opens the camera. Without one it says why and offers
/// `chooser`, a button for picking a photo instead.
struct PhotoCapture<Chooser: View>: View {
    let onImage: (UIImage) -> Void
    let onCancel: () -> Void
    @ViewBuilder let chooser: Chooser
    @AppStorage(AIConsent.key) private var aiConsent = false
    @State private var access = AVCaptureDevice.authorizationStatus(for: .video)

    var body: some View {
        if !aiConsent {
            AIConsentView(onContinue: { aiConsent = true }, onCancel: onCancel)
        } else if !UIImagePickerController.isSourceTypeAvailable(.camera) {
            VStack(spacing: 12) {
                Text("The camera isn't available on this device.").multilineTextAlignment(.center)
                chooser.buttonStyle(.borderedProminent).tint(Theme.accent)
            }
            .padding()
        } else if access == .notDetermined {
            // Asked here: after "Don't Allow" the system camera stays open on a black screen and doesn't say why.
            ProgressView().task {
                _ = await AVCaptureDevice.requestAccess(for: .video)
                access = AVCaptureDevice.authorizationStatus(for: .video)
            }
        } else if access != .authorized {
            VStack(spacing: 12) {
                Text("Camera access is off. Allow it for NutraVision in Settings.").multilineTextAlignment(.center)
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .buttonStyle(.borderedProminent).tint(Theme.accent)
            }
            .padding()
        } else {
            CameraPicker(onImage: onImage, onCancel: onCancel).ignoresSafeArea()
        }
    }
}

private struct CameraPicker: UIViewControllerRepresentable {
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

    @MainActor
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onImage: (UIImage) -> Void
        let onCancel: () -> Void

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
