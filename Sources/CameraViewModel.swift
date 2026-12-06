import SwiftUI
import AVFoundation
import Vision
import CoreImage
import Photos
import CoreMotion
import UIKit

enum FilmLook: String, CaseIterable, Identifiable {
    case original = "Original", portra = "Portra", cinestill = "Glow"
    case mono = "Mono", faded = "Vintage", noir = "Noir"
    var id: String { rawValue }
}

enum PrintBorder: String, CaseIterable, Identifiable {
    case none = "None", white = "Gallery White", black = "Darkroom Black"
    case negative = "Film Negative", exif = "EXIF Specs"
    var id: String { rawValue }
}

final class CameraViewModel: NSObject, ObservableObject {
    @Published var isReady = false
    @Published var permissionDenied = false
    @Published var capturedImage: UIImage?
    @Published var originalImage: UIImage?
    @Published var showEditor = false
    @Published var manualControls = false
    @Published var showGrid = true
    @Published var showLevel = true
    @Published var autoFrameRect: CGRect?
    @Published var lockedFrame: CGRect?
    @Published var trackingMessage = "Compose your shot"
    @Published var poseGuide = "Off"
    @Published var levelDegrees: Double = 0
    @Published var zoom: CGFloat = 1
    @Published var aspect = "3:4"
    @Published var iso: Double = 400
    @Published var shutter: Double = 1.0 / 120.0
    @Published var exposureBias: Float = 0
    @Published var flashMode: AVCaptureDevice.FlashMode = .off
    @Published var rawEnabled = false
    @Published var filmLook: FilmLook = .original
    @Published var exposure: Double = 0
    @Published var contrast: Double = 1
    @Published var highlights: Double = 0
    @Published var shadows: Double = 0
    @Published var temperature: Double = 0
    @Published var grain: Double = 0
    @Published var vignette: Double = 0
    @Published var border: PrintBorder = .none
    @Published var focusPoint: CGPoint?

    let session = AVCaptureSession()
    let photoOutput = AVCapturePhotoOutput()
    let videoOutput = AVCaptureVideoDataOutput()
    private let sessionQueue = DispatchQueue(label: "lockon.session")
    private let visionQueue = DispatchQueue(label: "lockon.vision", qos: .userInitiated)
    private let motion = CMMotionManager()
    private let ciContext = CIContext()
    private var cameraDevice: AVCaptureDevice?
    private var tracker: VNTrackObjectRequest?
    private var sequenceHandler = VNSequenceRequestHandler()
    private var lastVisionTime = CFAbsoluteTimeGetCurrent()
    weak var previewLayer: AVCaptureVideoPreviewLayer?

    override init() {
        super.init()
        requestPermissionAndConfigure()
        startMotion()
    }

    func requestPermissionAndConfigure() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: configure()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                if granted { self?.configure() }
                else { DispatchQueue.main.async { self?.permissionDenied = true } }
            }
        default: DispatchQueue.main.async { self.permissionDenied = true }
        }
    }

    private func configure() {
        sessionQueue.async {
            self.session.beginConfiguration()
            self.session.sessionPreset = .photo
            let device = AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back)
                ?? AVCaptureDevice.default(.builtInDualWideCamera, for: .video, position: .back)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
            guard let device, let input = try? AVCaptureDeviceInput(device: device),
                  self.session.canAddInput(input) else {
                self.session.commitConfiguration(); return
            }
            self.cameraDevice = device
            self.session.addInput(input)
            if self.session.canAddOutput(self.photoOutput) { self.session.addOutput(self.photoOutput) }
            self.photoOutput.maxPhotoQualityPrioritization = .quality
            self.videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            self.videoOutput.alwaysDiscardsLateVideoFrames = true
            self.videoOutput.setSampleBufferDelegate(self, queue: self.visionQueue)
            if self.session.canAddOutput(self.videoOutput) { self.session.addOutput(self.videoOutput) }
            self.session.commitConfiguration()
            self.session.startRunning()
            DispatchQueue.main.async { self.isReady = true }
        }
    }

    func focus(at point: CGPoint, in bounds: CGRect) {
        guard let layer = previewLayer, let device = cameraDevice else { return }
        let devicePoint = layer.captureDevicePointConverted(fromLayerPoint: point)
        do {
            try device.lockForConfiguration()
            if device.isFocusPointOfInterestSupported {
                device.focusPointOfInterest = devicePoint
                device.focusMode = .autoFocus
            }
            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = devicePoint
                device.exposureMode = .continuousAutoExposure
            }
            device.unlockForConfiguration()
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            DispatchQueue.main.async { self.focusPoint = point }
        } catch { }
    }

    func setZoom(_ requested: CGFloat) {
        guard let device = cameraDevice else { return }
        // Clamp to the active camera's supported range; physical lens transitions are device-managed.
        let value = min(max(requested, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
        do {
            try device.lockForConfiguration()
            device.ramp(toVideoZoomFactor: value, withRate: 8)
            device.unlockForConfiguration()
            zoom = value
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        } catch { }
    }

    func setISO(_ value: Double) {
        iso = value
        applyManualExposure()
    }
    func setShutter(_ value: Double) {
        shutter = value
        applyManualExposure()
    }
    private func applyManualExposure() {
        guard let device = cameraDevice else { return }
        do {
            try device.lockForConfiguration()
            let duration = CMTime(seconds: min(max(shutter, 1.0/8000.0), 1.0/2.0), preferredTimescale: 1_000_000_000)
            let safeISO = min(max(Float(iso), device.activeFormat.minISO), device.activeFormat.maxISO)
            device.setExposureModeCustom(duration: duration, iso: safeISO, completionHandler: nil)
            device.unlockForConfiguration()
        } catch { }
    }
    func setBias(_ value: Float) {
        exposureBias = value
        guard let device = cameraDevice else { return }
        do {
            try device.lockForConfiguration()
            device.setExposureTargetBias(value, completionHandler: nil)
            device.unlockForConfiguration()
        } catch { }
    }
    func cycleFlash() {
        let modes: [AVCaptureDevice.FlashMode] = [.off, .auto, .on]
        flashMode = modes[(modes.firstIndex(of: flashMode).map { ($0 + 1) % modes.count }) ?? 0]
    }

    func capture() {
        guard isReady else { return }
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        let settings: AVCapturePhotoSettings
        if rawEnabled, let raw = photoOutput.availableRawPhotoPixelFormatTypes.first {
            settings = AVCapturePhotoSettings(rawPixelFormatType: raw)
        } else {
            settings = AVCapturePhotoSettings()
            settings.photoQualityPrioritization = .quality
        }
        if let device = cameraDevice, device.hasFlash, settings.flashMode != flashMode {
            settings.flashMode = flashMode
        }
        photoOutput.capturePhoto(with: settings, delegate: self)
    }

    func lockCustomFrame(_ rect: CGRect) {
        lockedFrame = rect.standardized
        let request = VNTrackObjectRequest(detectedObjectObservation: VNDetectedObjectObservation(boundingBox: visionRect(fromTopLeft: rect)))
        request.trackingLevel = .accurate
        tracker = request
        trackingMessage = "Tracking subject"
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) { autoFrameRect = rect }
    }
    func clearFrame() {
        tracker = nil; lockedFrame = nil; autoFrameRect = nil
        trackingMessage = "Compose your shot"
    }

    func autoFrame() {
        // Use the most recent tracked salient region; the live Vision pass updates this asynchronously.
        if let rect = autoFrameRect ?? lockedFrame {
            lockCustomFrame(rect)
        } else {
            trackingMessage = "Scanning scene…"
        }
    }

    private func visionRect(fromTopLeft rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: 1 - rect.maxY, width: rect.width, height: rect.height)
    }
    private func topLeftRect(fromVision rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: 1 - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Converts a Vision box (bottom-left origin) into preview-layer points.
    /// AVCapture metadata coordinates are normalized with a top-left origin.
    func previewLayerRect(fromVision rect: CGRect) -> CGRect? {
        guard let previewLayer else { return nil }
        let metadataRect = topLeftRect(fromVision: rect)
        return previewLayer.layerRectConverted(fromMetadataOutputRect: metadataRect)
    }

    private func startMotion() {
        guard motion.isDeviceMotionAvailable else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 30.0
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let data else { return }
            self?.levelDegrees = data.attitude.roll * 180 / .pi
        }
    }

    func renderedImage() -> UIImage? {
        guard let image = originalImage, let cg = image.cgImage else { return image }
        var ci = CIImage(cgImage: cg)
        switch filmLook {
        case .portra:
            ci = ci.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0.92, kCIInputContrastKey: 0.94])
                .applyingFilter("CITemperatureAndTint", parameters: ["inputNeutral": CIVector(x: 6500, y: 0), "inputTargetNeutral": CIVector(x: 5900, y: 0)])
        case .cinestill:
            ci = ci.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.22, kCIInputContrastKey: 1.12])
                .applyingFilter("CIBloom", parameters: [kCIInputIntensityKey: 0.45, kCIInputRadiusKey: 8])
        case .mono:
            ci = ci.applyingFilter("CIPhotoEffectMono")
        case .faded:
            ci = ci.applyingFilter("CIPhotoEffectFade")
        case .noir:
            ci = ci.applyingFilter("CIPhotoEffectNoir")
        case .original: break
        }
        ci = ci.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: exposure])
        ci = ci.applyingFilter("CIColorControls", parameters: [kCIInputContrastKey: contrast])
        ci = ci.applyingFilter("CITemperatureAndTint", parameters: ["inputNeutral": CIVector(x: 6500, y: 0), "inputTargetNeutral": CIVector(x: 6500 + temperature * 18, y: 0)])
        if vignette > 0 { ci = ci.applyingFilter("CIVignette", parameters: [kCIInputIntensityKey: vignette, kCIInputRadiusKey: 2]) }
        if grain > 0 { ci = ci.applyingFilter("CIRandomGenerator").cropped(to: ci.extent)
            .applyingFilter("CIColorMatrix", parameters: ["inputRVector": CIVector(x: grain/100, y: 0, z: 0, w: 0)]) }
        guard let output = ciContext.createCGImage(ci, from: ci.extent) else { return image }
        return UIImage(cgImage: output, scale: image.scale, orientation: image.imageOrientation)
    }

    func saveToPhotos() {
        guard let image = renderedImage() else { return }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { return }
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: self.addBorder(to: image))
            } completionHandler: { _, _ in }
        }
    }

    private func addBorder(to image: UIImage) -> UIImage {
        guard border != .none else { return image }
        let pad: CGFloat = border == .exif ? 76 : 44
        let size = CGSize(width: image.size.width, height: image.size.height + pad * 2)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let color: UIColor = border == .black ? .black : .white
            color.setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            image.draw(in: CGRect(x: 0, y: pad, width: image.size.width, height: image.size.height))
            if border == .negative {
                UIColor.black.setFill()
                for x in stride(from: 8, to: Int(size.width), by: 24) { ctx.fill(CGRect(x: x, y: 8, width: 10, height: 12)); ctx.fill(CGRect(x: x, y: size.height - 20, width: 10, height: 12)) }
            }
            if border == .exif {
                let text = "LOCKON  •  ISO \\(Int(iso))  •  1/\\(Int(1 / max(shutter, 0.0001)))s  •  \\(Date().formatted(date: .numeric, time: .omitted))"
                let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.monospacedSystemFont(ofSize: 13, weight: .medium), .foregroundColor: UIColor.black]
                text.draw(at: CGPoint(x: 14, y: size.height - 30), withAttributes: attrs)
            }
        }
    }
}

extension CameraViewModel: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let data = photo.fileDataRepresentation(), let image = UIImage(data: data) else { return }
        DispatchQueue.main.async {
            self.originalImage = image
            self.capturedImage = image
            self.showEditor = true
        }
    }
}

extension CameraViewModel: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastVisionTime > 0.12, let pixel = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastVisionTime = now
        let image = CIImage(cvPixelBuffer: pixel)
        if let tracker {
            do {
                try sequenceHandler.perform([tracker], on: pixel, orientation: .right)
                if let observation = tracker.results?.first as? VNDetectedObjectObservation, observation.confidence > 0.25 {
                    let rect = topLeftRect(fromVision: observation.boundingBox)
                    DispatchQueue.main.async {
                        self.lockedFrame = rect
                        self.autoFrameRect = rect
                        self.trackingMessage = "Tracking subject"
                    }
                } else {
                    DispatchQueue.main.async { self.trackingMessage = "Subject lost — reframe" }
                }
            } catch { }
        } else {
            let saliency = VNGenerateAttentionBasedSaliencyImageRequest()
            let faces = VNDetectFaceRectanglesRequest()
            let pose = VNDetectHumanBodyPoseRequest()
            do {
                try VNImageRequestHandler(ciImage: image, orientation: .right).perform([saliency, faces, pose])
                var candidate: CGRect?
                if let salient = saliency.results?.first as? VNSaliencyImageObservation,
                   let object = salient.salientObjects?.max(by: { $0.confidence < $1.confidence }) {
                    candidate = topLeftRect(fromVision: object.boundingBox)
                } else if let face = faces.results?.first {
                    candidate = topLeftRect(fromVision: face.boundingBox.insetBy(dx: -0.35, dy: -0.55))
                }
                if let candidate {
                    DispatchQueue.main.async {
                        self.autoFrameRect = candidate
                        self.trackingMessage = "Subject found"
                    }
                }
            } catch { }
        }
    }
}
