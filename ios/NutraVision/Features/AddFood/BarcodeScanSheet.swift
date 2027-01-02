import AVFoundation
import SwiftUI
import UIKit
import Vision
import VisionKit

/// Live barcode scanner, with the number as typed text for a damaged code or no camera. Calls `onCode` once, after
/// the sheet has closed: the caller shows the product in a sheet of its own, which can't open while this one closes.
struct BarcodeScanSheet: View {
    let onCode: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    /// `DataScannerViewController.isAvailable` stays false until camera access is granted, and nothing else
    /// on this path asks for it, so the sheet asks itself.
    @State private var cameraAccess = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var code: String?
    @State private var typed = ""

    /// Food barcodes have 8 (EAN-8, UPC-E), 12 (UPC-A), 13 (EAN-13) or 14 digits.
    private var typedCode: String? {
        let digits = typed.filter(\.isASCII).filter(\.isNumber)
        return [8, 12, 13, 14].contains(digits.count) ? digits : nil
    }

    var body: some View {
        NavigationStack {
            Group {
                if !DataScannerViewController.isSupported {
                    message("Barcode scanning isn't supported on this device")
                } else if cameraAccess == .notDetermined {
                    ProgressView()
                        .task {
                            _ = await AVCaptureDevice.requestAccess(for: .video)
                            cameraAccess = AVCaptureDevice.authorizationStatus(for: .video)
                        }
                } else if cameraAccess != .authorized || !DataScannerViewController.isAvailable {
                    VStack(spacing: 12) {
                        message("Camera access is needed to scan barcodes.")
                        if cameraAccess == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
                            Button("Open Settings") { UIApplication.shared.open(url) }.buttonStyle(.borderedProminent)
                        }
                    }
                } else {
                    ScannerView { use($0) }.ignoresSafeArea()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom) { typeIn }
            .navigationTitle("Scan barcode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .onDisappear { if let code { onCode(code) } }
    }

    private var typeIn: some View {
        HStack {
            TextField("Or type the barcode number", text: $typed)
                .keyboardType(.numberPad)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Barcode number")
            Button("Look up") { if let typedCode { use(typedCode) } }
                .buttonStyle(.borderedProminent).tint(Theme.accent)
                .disabled(typedCode == nil)
        }
        .padding()
        .background(.bar)
    }

    private func use(_ code: String) {
        self.code = code
        dismiss()
    }

    private func message(_ text: String) -> some View {
        Text(text).multilineTextAlignment(.center).foregroundStyle(.secondary).padding()
    }
}

private struct ScannerView: UIViewControllerRepresentable {
    let onCode: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean8, .ean13, .upce, .code128])],
            qualityLevel: .balanced, recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false, isPinchToZoomEnabled: true,
            isGuidanceEnabled: true, isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        if !scanner.isScanning { try? scanner.startScanning() }
    }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        private var done = false

        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            guard !done else { return }
            for case .barcode(let barcode) in addedItems {
                if let payload = barcode.payloadStringValue {
                    done = true
                    dataScanner.stopScanning()
                    onCode(payload)
                    return
                }
            }
        }
    }
}
