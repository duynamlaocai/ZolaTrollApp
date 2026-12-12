import AVFoundation
import CoreImage
import PhotosUI
import SwiftUI
import UIKit

struct QRScannerView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var scannedPayload: String?
    @State private var cameraError: String?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var isTorchOn = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                ZStack {
                    if let cameraError {
                        VStack(spacing: 12) {
                            Image(systemName: "camera.fill")
                                .font(.largeTitle)
                                .foregroundStyle(.secondary)
                            Text(cameraError)
                                .font(.footnote)
                                .multilineTextAlignment(.center)
                                .foregroundStyle(.secondary)
                        }
                        .padding()
                        .frame(maxWidth: .infinity)
                        .frame(height: 300)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    } else {
                        QRCameraPreview(isTorchOn: $isTorchOn) { code in
                            scannedPayload = code
                        } onError: { err in
                            cameraError = err
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 300)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay {
                            RoundedRectangle(cornerRadius: 16)
                                .stroke(Color.blue.opacity(0.75), lineWidth: 2)
                                .padding(48)
                        }
                    }
                }
                .padding(.horizontal)

                HStack(spacing: 12) {
                    Button {
                        isTorchOn.toggle()
                    } label: {
                        Label(isTorchOn ? "Tắt đèn" : "Bật đèn", systemImage: isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                    }
                    .buttonStyle(.bordered)
                    .disabled(cameraError != nil)

                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Label("Chọn ảnh QR", systemImage: "photo.on.rectangle")
                    }
                    .buttonStyle(.bordered)
                }

                if let payload = scannedPayload {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Đã quét mã QR:")
                            .font(.headline)
                        Text(payload)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 10))

                        Text("Lưu ý: SDK ZolaKit-Swift v1.0.0 hiện chưa có API xác nhận đăng nhập Zalo PC từ xa (`authen/qr`), nên chỉ đọc được nội dung QR chứ chưa gửi lệnh xác nhận sang PC được.")
                            .font(.caption)
                            .foregroundStyle(.orange)

                        HStack {
                            Button("Sao chép") {
                                UIPasteboard.general.string = payload
                            }
                            .buttonStyle(.bordered)

                            if let url = URL(string: payload), url.scheme?.hasPrefix("http") == true {
                                Link("Mở liên kết", destination: url)
                                    .buttonStyle(.borderedProminent)
                            }
                        }
                    }
                    .padding(.horizontal)
                } else {
                    Text("Hướng camera vào mã QR trên Zalo PC / chat.zalo.me hoặc chọn ảnh có mã QR.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                Spacer()
            }
            .padding(.top)
            .navigationTitle("Quét QR đăng nhập PC")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Đóng") { dismiss() }
                }
            }
            .onChange(of: selectedPhotoItem) { item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let code = Self.detectQR(in: data) {
                        scannedPayload = code
                    } else {
                        cameraError = "Không tìm thấy mã QR hợp lệ trong ảnh đã chọn."
                    }
                }
            }
        }
    }

    private static func detectQR(in imageData: Data) -> String? {
        guard let ciImage = CIImage(data: imageData) else { return nil }
        let detector = CIDetector(
            ofType: CIDetectorTypeQRCode,
            context: nil,
            options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
        )
        let features = detector?.features(in: ciImage) as? [CIQRCodeFeature]
        return features?.compactMap(\.messageString).first { !$0.isEmpty }
    }
}

private struct QRCameraPreview: UIViewRepresentable {
    @Binding var isTorchOn: Bool
    let onCode: (String) -> Void
    let onError: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onCode: onCode, onError: onError)
    }

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        context.coordinator.startSession(in: view)
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {
        context.coordinator.setTorch(isTorchOn)
    }

    static func dismantleUIView(_ uiView: PreviewUIView, coordinator: Coordinator) {
        coordinator.stopSession()
    }

    final class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer? { layer as? AVCaptureVideoPreviewLayer }
    }

    final class Coordinator: NSObject, AVCaptureMetadataOutputObjectsDelegate {
        private let session = AVCaptureSession()
        private let sessionQueue = DispatchQueue(label: "com.local.zalovn.qr.session")
        private let onCode: (String) -> Void
        private let onError: (String) -> Void
        private var started = false
        private var isConfigured = false

        init(onCode: @escaping (String) -> Void, onError: @escaping (String) -> Void) {
            self.onCode = onCode
            self.onError = onError
        }

        func startSession(in view: PreviewUIView) {
            guard !started else { return }
            started = true

            guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
                DispatchQueue.main.async {
                    self.onError("Thiết bị không hỗ trợ camera.")
                }
                return
            }

            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized:
                configureAndRun(in: view)
            case .notDetermined:
                AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                    DispatchQueue.main.async {
                        if granted {
                            self?.configureAndRun(in: view)
                        } else {
                            self?.onError("Chưa cấp quyền Camera. Bật trong Cài đặt > Zalovn.")
                        }
                    }
                }
            default:
                DispatchQueue.main.async {
                    self.onError("Quyền Camera bị từ chối. Bật trong Cài đặt > Zalovn.")
                }
            }
        }

        private func configureAndRun(in view: PreviewUIView) {
            view.previewLayer?.session = session
            view.previewLayer?.videoGravity = .resizeAspectFill

            sessionQueue.async { [weak self] in
                guard let self else { return }
                self.session.beginConfiguration()

                guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
                        ?? AVCaptureDevice.default(for: .video),
                      let input = try? AVCaptureDeviceInput(device: device),
                      self.session.canAddInput(input) else {
                    self.session.commitConfiguration()
                    DispatchQueue.main.async {
                        self.onError("Không mở được camera trên thiết bị.")
                    }
                    return
                }
                self.session.addInput(input)

                let output = AVCaptureMetadataOutput()
                guard self.session.canAddOutput(output) else {
                    self.session.commitConfiguration()
                    DispatchQueue.main.async {
                        self.onError("Không khởi tạo được bộ đọc mã QR.")
                    }
                    return
                }
                self.session.addOutput(output)
                output.setMetadataObjectsDelegate(self, queue: .main)
                if output.availableMetadataObjectTypes.contains(.qr) {
                    output.metadataObjectTypes = [.qr]
                }

                self.session.commitConfiguration()
                self.isConfigured = true
                self.session.startRunning()
            }
        }

        func stopSession() {
            sessionQueue.async { [weak self] in
                guard let self, self.session.isRunning else { return }
                self.session.stopRunning()
            }
        }

        func setTorch(_ on: Bool) {
            sessionQueue.async { [weak self] in
                guard let self, self.isConfigured, self.session.isRunning,
                      let device = AVCaptureDevice.default(for: .video),
                      device.hasTorch, device.isTorchAvailable else { return }
                do {
                    try device.lockForConfiguration()
                    device.torchMode = on ? .on : .off
                    device.unlockForConfiguration()
                } catch {}
            }
        }

        nonisolated func metadataOutput(
            _ output: AVCaptureMetadataOutput,
            didOutput metadataObjects: [AVMetadataObject],
            from connection: AVCaptureConnection
        ) {
            guard let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
                  let code = obj.stringValue, !code.isEmpty else { return }
            DispatchQueue.main.async {
                self.onCode(code)
            }
        }
    }
}
