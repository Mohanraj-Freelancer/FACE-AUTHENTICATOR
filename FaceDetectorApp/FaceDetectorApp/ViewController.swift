//
//  ViewController.swift
//  FaceDetectorApp
//
//  Created by Mohanraj on 17/11/25.
//

import UIKit
import AVFoundation
import Vision

class FaceDetectorViewController: UIViewController, AVCaptureVideoDataOutputSampleBufferDelegate {
    
    // MARK: - UI Components
    private let circlePreview = UIView()
    private let statusLabel = UILabel()
    private let captureButton = UIButton()
    private let titleLabel = UILabel()
    private let scanningRing = CAShapeLayer()
    
    // MARK: - Camera
    private var captureSession = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer!
    private var currentCameraPosition: AVCaptureDevice.Position = .front
    
    // MARK: - Vision
    private var faceLayers: [CAShapeLayer] = []
    private var isFaceDetectionEnabled = true
    
    // Scanner circle config
    private let circleDiameter: CGFloat = 320
    private var circleCenter: CGPoint { CGPoint(x: view.bounds.midX, y: circlePreview.frame.midY) }
    private var circleRadius: CGFloat { circleDiameter / 2 }
    
    private var autoCaptureEnabled = true
    private var stableAlignmentFrames = 0
    private let requiredStableFrames = 12   // ~0.2 sec
    private var isCapturing = false
    
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(white: 0.85, alpha: 1.0)
        
        setupTitle()
        setupCirclePreview()
        setupStatusLabel()
        setupCaptureButton()
        setupCamera()
        setupScanningRing()
    }
    
    
    // MARK: - UI Setup
    
    private func setupTitle() {
        titleLabel.frame = CGRect(x: 0, y: 70, width: view.bounds.width, height: 40)
        titleLabel.text = "Authenticate"
        titleLabel.textAlignment = .center
        titleLabel.font = UIFont.systemFont(ofSize: 22, weight: .semibold)
        titleLabel.textColor = .white
        view.addSubview(titleLabel)
    }
    
    private func setupCirclePreview() {
        let yPosition: CGFloat = 130
        
        circlePreview.frame = CGRect(
            x: (view.bounds.width - circleDiameter) / 2,
            y: yPosition,
            width: circleDiameter,
            height: circleDiameter
        )
        
        circlePreview.layer.cornerRadius = circleDiameter / 2
        circlePreview.clipsToBounds = true   // IMPORTANT: masks preview only inside circle
        view.addSubview(circlePreview)
    }
    
    private func setupStatusLabel() {
        statusLabel.frame = CGRect(x: 0, y: circlePreview.frame.maxY + 20, width: view.bounds.width, height: 30)
        statusLabel.text = "Move closer — face too small"
        statusLabel.textAlignment = .center
        statusLabel.font = UIFont.systemFont(ofSize: 18, weight: .medium)
        statusLabel.textColor = .white
        view.addSubview(statusLabel)
    }
    
    private func setupCaptureButton() {
        captureButton.frame = CGRect(
            x: (view.bounds.width - 200) / 2,
            y: statusLabel.frame.maxY + 30,
            width: 200,
            height: 50
        )
        
        captureButton.setTitle("CAPTURE", for: .normal)
        captureButton.backgroundColor = UIColor.systemPurple
        captureButton.layer.cornerRadius = 10
        captureButton.addTarget(self, action: #selector(onCapture), for: .touchUpInside)
        
        view.addSubview(captureButton)
    }
    
    
    // MARK: - Camera Setup
    
    private func setupCamera() {
        captureSession = AVCaptureSession()
        captureSession.sessionPreset = .high
        
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: currentCameraPosition) else { return }
        
        do {
            let input = try AVCaptureDeviceInput(device: camera)
            captureSession.addInput(input)
        } catch {
            print("Camera error:", error)
            return
        }
        
        let output = AVCaptureVideoDataOutput()
        output.setSampleBufferDelegate(self, queue: DispatchQueue(label: "faceQueue"))
        captureSession.addOutput(output)
        
        previewLayer = AVCaptureVideoPreviewLayer(session: captureSession)
        previewLayer.frame = circlePreview.bounds
        previewLayer.videoGravity = .resizeAspectFill
        
        if UIDevice.current.userInterfaceIdiom == .pad {
            previewLayer.connection?.videoOrientation = .landscapeRight
        }
        
        circlePreview.layer.addSublayer(previewLayer)   // ONLY circle shows preview
        
        captureSession.startRunning()
    }
    
    
    // MARK: - Scanning Ring
    
    private func setupScanningRing() {
        let circlePath = UIBezierPath(
            arcCenter: CGPoint(x: circleDiameter/2, y: circleDiameter/2),
            radius: circleRadius,
            startAngle: 0,
            endAngle: .pi * 2,
            clockwise: true
        )
        
        scanningRing.path = circlePath.cgPath
        scanningRing.strokeColor = UIColor.red.cgColor
        scanningRing.fillColor = UIColor.clear.cgColor
        scanningRing.lineWidth = 4
        scanningRing.lineCap = .round
        
        circlePreview.layer.addSublayer(scanningRing)
    }
    
    
    // MARK: - Face Detection
    
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        if !isFaceDetectionEnabled { return }
        
        let request = VNDetectFaceRectanglesRequest { [weak self] req, err in
            DispatchQueue.main.async { self?.handleFaces(req.results) }
        }
        
        let orientation: CGImagePropertyOrientation

        if UIDevice.current.userInterfaceIdiom == .pad {
            orientation = currentCameraPosition == .front ? .upMirrored : .up
        } else {
            // iPhone Portrait
            orientation = currentCameraPosition == .front ? .rightMirrored : .right
        }
        
        let handler = VNImageRequestHandler(
            cvPixelBuffer: pixelBuffer,
            orientation: orientation
        )
        
        try? handler.perform([request])
    }
    
    
    private func handleFaces(_ results: [Any]?) {
        
        // Remove old boxes
        faceLayers.forEach { $0.removeFromSuperlayer() }
        faceLayers.removeAll()
        
        guard let faces = results as? [VNFaceObservation], !faces.isEmpty else {
            scanningRing.strokeColor = UIColor.red.cgColor
            statusLabel.text = "No face detected"
            stableAlignmentFrames = 0
            return
        }
        
        // DRAW boxes for all faces (keeps UX informative)
        for face in faces {
            let faceFrame = convertToViewRect(face: face)
            let box = CAShapeLayer()
            box.frame = faceFrame
            box.borderColor = UIColor.yellow.cgColor
            box.borderWidth = 2
            box.cornerRadius = 4
            circlePreview.layer.addSublayer(box)
            faceLayers.append(box)
        }
        
        // If more than 1 face in the camera frame, block capture immediately
        if faces.count > 1 {
            scanningRing.strokeColor = UIColor.red.cgColor
            statusLabel.text = "Multiple faces detected — try again"
            stableAlignmentFrames = 0
            return
        }
        
        // At this point we know there is exactly 1 face in the frame
        guard let onlyFace = faces.first else {
            scanningRing.strokeColor = UIColor.red.cgColor
            statusLabel.text = "No face detected"
            stableAlignmentFrames = 0
            return
        }
        
        // Convert the single face to view space and check alignment
        let converted = convertToViewRect(face: onlyFace)
        let aligned = isFacePerfectlyAligned(faceFrame: converted)
        
        if aligned {
            scanningRing.strokeColor = UIColor.green.cgColor
            statusLabel.text = "Perfect — ready to capture"
            handleAutoCapture()
        } else {
            scanningRing.strokeColor = UIColor.red.cgColor
            statusLabel.text = alignmentMessage
            stableAlignmentFrames = 0
        }
    }
    
    // Convert VN box → screen box
    private func convertToViewRect(face: VNFaceObservation) -> CGRect {
        
        let boundingBox = face.boundingBox
        
        let width = boundingBox.width * circlePreview.frame.width
        let height = boundingBox.height * circlePreview.frame.height
        
        let x = boundingBox.minX * circlePreview.frame.width
        let y = (1 - boundingBox.minY - boundingBox.height) * circlePreview.frame.height
        
        if UIDevice.current.userInterfaceIdiom == .pad {
            // Swap width/height for landscape
            let newX = boundingBox.minY * circlePreview.frame.width
            let newY = (1 - boundingBox.minX - boundingBox.width) * circlePreview.frame.height
            let newWidth = boundingBox.height * circlePreview.frame.width
            let newHeight = boundingBox.width * circlePreview.frame.height
            
            return CGRect(x: newX, y: newY, width: newWidth, height: newHeight)
        }
        
        return CGRect(x: x, y: y, width: width, height: height)
    }
    
    
    // MARK: - Perfect Alignment Algorithm
    
    private var alignmentMessage = ""
    
    private func isFacePerfectlyAligned(faceFrame: CGRect) -> Bool {
        
        let faceCenter = CGPoint(x: faceFrame.midX, y: faceFrame.midY)
        
        // 1. Center tolerance
        let dx = abs(faceCenter.x - circleDiameter/2)
        let dy = abs(faceCenter.y - circleDiameter/2)
        
        if dx > 40 || dy > 40 {
            alignmentMessage = "Center your face"
            return false
        }
        
        // 2. Face size
        let size = max(faceFrame.width, faceFrame.height)
        
        if size < 130 {
            alignmentMessage = "Move closer — face too small"
            return false
        }
        
        if size > 260 {
            alignmentMessage = "Move back — face too big"
            return false
        }
        
        alignmentMessage = "Perfect — ready to capture"
        return true
    }
    
    
    // MARK: - Capture Action
    @objc private func onCapture() {

        guard var img = getCurrentFrameImage() else { return }

        if UIDevice.current.userInterfaceIdiom == .pad {
            img = forceLandscapeImage(img) ?? img
        }

        sendBase64ToServer(image: img)
    }
    
    private func imageToBase64(_ image: UIImage) -> String? {
        guard let imageData = image.jpegData(compressionQuality: 0.85) else { return nil }
        return imageData.base64EncodedString()
    }
    
    private func sendBase64ToServer(image: UIImage) {

        guard let base64String = imageToBase64(image) else {
            print("❌ Failed to encode Base64")
            return
        }

        let url = URL(string: "https://yourserver.com/api/verify-face")!  // CHANGE

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        // Optional values to include
        let payload: [String: Any] = [
            "userId": "12345",
            "faceImage": base64String,     // Base64 string
            "format": "jpeg",
            "operation": "kyc-auth"
        ]
        
        let jsonData = try! JSONSerialization.data(withJSONObject: payload)
        request.httpBody = jsonData

        let task = URLSession.shared.dataTask(with: request) { data, response, error in
            
            if let error = error {
                print("❌ Network error:", error.localizedDescription)
                return
            }
            
            guard let data = data else {
                print("❌ No response data")
                return
            }

            if let json = try? JSONSerialization.jsonObject(with: data) {
                print("✅ Server Response:", json)
            } else {
                print("⚠️ Raw:", String(data: data, encoding: .utf8) ?? "")
            }
        }

        task.resume()
    }
    
    private func forceLandscapeImage(_ image: UIImage) -> UIImage? {

        if image.size.width > image.size.height {
            return image // already landscape
        }

        let newSize = CGSize(width: image.size.height, height: image.size.width)

        UIGraphicsBeginImageContext(newSize)
        guard let ctx = UIGraphicsGetCurrentContext() else { return nil }

        // Rotate 90 degrees clockwise for iPad front camera
        ctx.translateBy(x: newSize.width / 2, y: newSize.height / 2)
        ctx.rotate(by: CGFloat.pi / 2)
        ctx.translateBy(x: -image.size.width / 2, y: -image.size.height / 2)

        image.draw(in: CGRect(origin: .zero, size: image.size))

        let rotated = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return rotated
    }

    
    private func handleAutoCapture() {
        
        guard autoCaptureEnabled else { return }
        if isCapturing { return }
        
        stableAlignmentFrames += 1
        
        // Need stable alignment for X frames
        if stableAlignmentFrames >= requiredStableFrames {
            triggerAutoCapture()
        }
    }
    
    private func triggerAutoCapture() {
        isCapturing = true
        autoCaptureEnabled = false
        
        statusLabel.text = "Capturing..."
        scanningRing.strokeColor = UIColor.blue.cgColor
        
        // Flash animation
        let flash = UIView(frame: view.bounds)
        flash.backgroundColor = .white
        flash.alpha = 0
        view.addSubview(flash)
        
        UIView.animate(withDuration: 0.15, animations: {
            flash.alpha = 1
        }) { _ in
            UIView.animate(withDuration: 0.2, animations: {
                flash.alpha = 0
            }) { _ in
                flash.removeFromSuperview()
                self.onCapture()             // Actual capture callback
                self.resetAutoCaptureState() // Ready for next
            }
        }
    }
    private func resetAutoCaptureState() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {   // cooldown
            self.isCapturing = false
            self.stableAlignmentFrames = 0
            self.autoCaptureEnabled = true
            self.statusLabel.text = "Align your face"
        }
    }
    private func getCurrentFrameImage() -> UIImage? {
        UIGraphicsBeginImageContextWithOptions(circlePreview.bounds.size, false, 1.0)
        circlePreview.drawHierarchy(in: circlePreview.bounds, afterScreenUpdates: true)
        let img = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()

        if UIDevice.current.userInterfaceIdiom == .pad {
            return img?.rotateToLandscape()
        }
        
        return img
    }
    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = circlePreview.bounds
    }
}


extension UIImage {
    func rotateToLandscape() -> UIImage? {
        
        if self.size.width > self.size.height {
            return self  // already landscape
        }
        
        let newSize = CGSize(width: self.size.height, height: self.size.width)
        
        UIGraphicsBeginImageContext(newSize)
        guard let ctx = UIGraphicsGetCurrentContext() else { return nil }
        
        // Rotate 90 degrees clockwise
        ctx.translateBy(x: newSize.width / 2, y: newSize.height / 2)
        ctx.rotate(by: CGFloat.pi / 2)
        ctx.translateBy(x: -self.size.width / 2, y: -self.size.height / 2)
        
        self.draw(in: CGRect(x: 0, y: 0, width: self.size.width, height: self.size.height))
        
        let rotatedImage = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        
        return rotatedImage
    }
}
