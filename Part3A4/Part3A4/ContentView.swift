//
//  ContentView.swift
//  Part3A4
//
//  Created by Dalton Fitzsimmons on 11/30/25.
//
// ContentView.swift
// BFSK VLC Communication System
// Create a new iOS App project in Xcode and replace ContentView.swift with this code
import SwiftUI
import AVFoundation
import Accelerate
internal import Combine

// MARK: - Main View
struct ContentView: View {
    @StateObject private var coordinator = CommunicationCoordinator()
    
    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                Text("BFSK VLC Communication")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .padding()
                
                // Configuration Section
                ConfigurationView(coordinator: coordinator)
                
                // Mode Selection
                HStack(spacing: 20) {
                    NavigationLink(destination: TransmitterView(coordinator: coordinator)) {
                        ModeButton(title: "Transmitter", subtitle: "For Simulator", icon: "antenna.radiowaves.left.and.right", color: .blue)
                    }
                    
                    NavigationLink(destination: ReceiverView(coordinator: coordinator)) {
                        ModeButton(title: "Receiver", subtitle: "For Phone", icon: "camera.fill", color: .green)
                    }
                }
                .padding()
                
                // Results Section
                if !coordinator.testResults.isEmpty {
                    ResultsView(coordinator: coordinator)
                }
                
                Spacer()
            }
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Configuration View
struct ConfigurationView: View {
    @ObservedObject var coordinator: CommunicationCoordinator
    
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("Test Configuration")
                .font(.headline)
                .padding(.horizontal)
            
            VStack(spacing: 12) {
                HStack {
                    Text("Delta Alpha (Δα):")
                        .frame(width: 150, alignment: .leading)
                    Picker("", selection: $coordinator.deltaAlpha) {
                        Text("0.1").tag(0.1)
                        Text("0.5").tag(0.5)
                    }
                    .pickerStyle(SegmentedPickerStyle())
                }
                
                HStack {
                    Text("Distance (cm):")
                        .frame(width: 150, alignment: .leading)
                    Picker("", selection: $coordinator.distance) {
                        Text("20").tag(20)
                        Text("40").tag(40)
                        Text("80").tag(80)
                        Text("120").tag(120)
                    }
                    .pickerStyle(SegmentedPickerStyle())
                }
                
                HStack {
                    Text("Data Rate (bits/s):")
                        .frame(width: 150, alignment: .leading)
                    Text("\(Int(coordinator.dataRate))")
                        .foregroundColor(.blue)
                        .fontWeight(.semibold)
                }
                Slider(value: $coordinator.dataRate, in: 1...20, step: 1)
                
                HStack {
                    Text("Test Message:")
                        .frame(width: 150, alignment: .leading)
                    Text(coordinator.testMessage)
                        .font(.system(.body, design: .monospaced))
                        .fontWeight(.bold)
                }
            }
            .padding(.horizontal)
        }
        .padding()
        .background(Color.gray.opacity(0.1))
        .cornerRadius(12)
        .padding()
    }
}

// MARK: - Mode Button
struct ModeButton: View {
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 40))
                .foregroundColor(color)
            Text(title)
                .font(.headline)
                .foregroundColor(.primary)
            Text(subtitle)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(color.opacity(0.1))
        .cornerRadius(12)
    }
}

// MARK: - Transmitter View
struct TransmitterView: View {
    @ObservedObject var coordinator: CommunicationCoordinator
    @State private var currentAlpha: Double = 1.0
    @State private var isTransmitting = false
    @State private var tickTimer: Timer?
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        ZStack {
            // Background image with modulated alpha
            Image("static_bg") // you can replace with asset or keep system below
                .resizable()
                .scaledToFill()
                .clipped()
                .opacity(currentAlpha)
                .background(Color.white)
                .edgesIgnoringSafeArea(.all)
            
            // Fallback if no static_bg asset
            if UIImage(named: "static_bg") == nil {
                Image(systemName: "waveform.path.ecg")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 300, height: 300)
                    .opacity(currentAlpha)
                    .foregroundColor(.blue)
            }
            
            VStack {
                Spacer()
                
                // Status overlay
                VStack(spacing: 12) {
                    Text("Alpha: \(String(format: "%.2f", currentAlpha))")
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                    
                    if isTransmitting {
                        Text("Transmitting...")
                            .font(.headline)
                            .foregroundColor(.green)
                    } else {
                        Text("Ready")
                            .font(.headline)
                            .foregroundColor(.orange)
                    }
                    
                    HStack(spacing: 12) {
                        Button(action: {
                            if isTransmitting {
                                stopTransmission()
                            } else {
                                startTransmission()
                            }
                        }) {
                            Text(isTransmitting ? "Stop" : "Start Transmission")
                                .fontWeight(.semibold)
                                .foregroundColor(.white)
                                .frame(width: 180)
                                .padding()
                                .background(isTransmitting ? Color.red : Color.blue)
                                .cornerRadius(10)
                        }
                        
                        Button("Send once") {
                            // send testMessage once
                            startTransmission(singleRun: true)
                        }
                        .foregroundColor(.white)
                        .padding(8)
                        .background(Color.gray.opacity(0.4))
                        .cornerRadius(8)
                    }
                }
                .padding()
                .background(Color.black.opacity(0.7))
                .cornerRadius(15)
                .padding()
            }
        }
        .navigationTitle("Transmitter")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            stopTransmission()
        }
    }
    
    // TRANSMITTER: smooth sinusoidal BFSK modulation
    func startTransmission(singleRun: Bool = false) {
        guard !isTransmitting else { return }
        isTransmitting = true
        
        // Prepare bit array
        let bits = Array(coordinator.testMessage)
        let symbolDuration = max(0.05, 1.0 / max(1.0, coordinator.dataRate)) // seconds per bit
        
        // Choose cycles-per-symbol (low vs high)
        // low cycles: 1, high cycles: 3 (tunable)
        let cyclesLow = 1.0
        let cyclesHigh = 3.0
        
        // Frequencies:
        // f = cycles / symbolDuration
        let f0Base = cyclesLow / symbolDuration
        let f1Base = cyclesHigh / symbolDuration
        
        var symbolIndex = 0
        var symbolStart = Date()
        var elapsed: TimeInterval = 0
        
        // Timer at display-ish rate (60 Hz)
        tickTimer?.invalidate()
        tickTimer = Timer.scheduledTimer(withTimeInterval: 1.0/60.0, repeats: true) { t in
            let now = Date()
            elapsed = now.timeIntervalSince(symbolStart)
            
            // If finished symbol, advance
            if elapsed >= symbolDuration {
                symbolIndex += 1
                if symbolIndex >= bits.count {
                    // finished
                    t.invalidate()
                    tickTimer = nil
                    isTransmitting = false
                    // record transmission
                    coordinator.recordTransmission(bits: String(bits))
                    if singleRun { return }
                    return
                }
                symbolStart = Date()
                elapsed = 0
            }
            
            // current bit
            guard symbolIndex < bits.count else { return }
            let bit = bits[symbolIndex]
            let freq = (bit == "0") ? f0Base : f1Base
            
            // Sinusoidal modulation centered at 1 - deltaAlpha/2
            // amplitude = deltaAlpha/2
            let amp = coordinator.deltaAlpha / 2.0
            let base = 1.0 - amp
            let phase = 2.0 * Double.pi * freq * elapsed
            let alpha = base + amp * (sin(phase))
            
            // clamp to [1-deltaAlpha,1]
            let clamped = max(1.0 - coordinator.deltaAlpha, min(1.0, alpha))
            
            DispatchQueue.main.async {
                withAnimation(.linear(duration: 1.0/60.0)) {
                    currentAlpha = clamped
                }
            }
        }
    }
    
    func stopTransmission() {
        isTransmitting = false
        tickTimer?.invalidate()
        tickTimer = nil
        currentAlpha = 1.0
    }
}

// MARK: - Receiver View
struct ReceiverView: View {
    @ObservedObject var coordinator: CommunicationCoordinator
    @StateObject private var cameraManager = CameraManager()
    @State private var isReceiving = false
    
    var body: some View {
        ZStack {
            // Camera preview
            CameraPreview(cameraManager: cameraManager)
                .edgesIgnoringSafeArea(.all)
            
            VStack {
                Spacer()
                
                VStack(spacing: 12) {
                    Text("Avg Brightness:")
                        .font(.headline)
                        .foregroundColor(.white)
                    Text(String(format: "%.1f", cameraManager.averageBrightness))
                        .font(.system(size: 40, weight: .bold, design: .monospaced))
                        .foregroundColor(.yellow)
                    
                    if isReceiving {
                        Text("Receiving...")
                            .font(.headline)
                            .foregroundColor(.green)
                    } else {
                        Text("Ready")
                            .font(.headline)
                            .foregroundColor(.orange)
                    }
                    
                    HStack(spacing: 12) {
                        Button(action: {
                            if isReceiving { stopReceiving() } else { startReceiving() }
                        }) {
                            Text(isReceiving ? "Stop" : "Start Receiving")
                                .fontWeight(.semibold)
                                .foregroundColor(.white)
                                .frame(width: 180)
                                .padding()
                                .background(isReceiving ? Color.red : Color.green)
                                .cornerRadius(10)
                        }
                        
                        Button("Auto-decode once") {
                            // quick single-run decode using current coordinator settings
                            startReceiving(singleRun: true)
                        }
                        .foregroundColor(.white)
                        .padding(8)
                        .background(Color.gray.opacity(0.4))
                        .cornerRadius(8)
                    }
                }
                .padding()
                .background(Color.black.opacity(0.7))
                .cornerRadius(15)
                .padding()
            }
        }
        .navigationTitle("Receiver")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            cameraManager.startSession()
        }
        .onDisappear {
            cameraManager.stopSession()
        }
    }
    
    func startReceiving(singleRun: Bool = false) {
        guard !isReceiving else { return }
        isReceiving = true
        cameraManager.startDetecting(
            dataRate: coordinator.dataRate,
            messageLength: coordinator.testMessage.count,
            deltaAlpha: coordinator.deltaAlpha,
            completion: { receivedBits in
                DispatchQueue.main.async {
                    self.coordinator.calculateResults(transmitted: self.coordinator.testMessage, received: receivedBits)
                    self.isReceiving = false
                }
            }
        )
    }
    
    func stopReceiving() {
        isReceiving = false
        cameraManager.stopDetecting()
    }
}

// MARK: - Camera Preview
struct CameraPreview: UIViewRepresentable {
    @ObservedObject var cameraManager: CameraManager
    
    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        
        let previewLayer = AVCaptureVideoPreviewLayer(session: cameraManager.session)
        previewLayer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(previewLayer)
        
        // ensure layer resizes
        previewLayer.frame = view.bounds
        previewLayer.needsDisplayOnBoundsChange = true
        
        DispatchQueue.main.async {
            previewLayer.frame = view.bounds
        }
        
        return view
    }
    
    func updateUIView(_ uiView: UIView, context: Context) {
        if let previewLayer = uiView.layer.sublayers?.compactMap({ $0 as? AVCaptureVideoPreviewLayer }).first {
            DispatchQueue.main.async {
                previewLayer.frame = uiView.bounds
            }
        }
    }
}

// MARK: - Camera Manager (Receiver)
class CameraManager: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published var averageBrightness: Double = 0.0
    
    let session = AVCaptureSession()
    private let videoOutput = AVCaptureVideoDataOutput()
    
    // For decoding
    private var brightnessHistory: [Double] = []
    private var timeHistory: [Double] = []
    private var isDetecting = false
    private var detectionCompletion: ((String) -> Void)?
    private var messageLength = 0
    private var dataRate: Double = 10
    private var deltaAlpha: Double = 0.5
    private var receivedBits: [Character] = []
    
    // frame rate estimate
    private var lastTimestamp: CMTime?
    private var fpsEstimate: Double = 30.0
    private var fpsSamples: [Double] = []
    
    override init() {
        super.init()
        setupCamera()
    }
    
    func setupCamera() {
        session.sessionPreset = .high
        
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: camera) else {
            return
        }
        
        if session.canAddInput(input) {
            session.addInput(input)
        }
        
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: DispatchQueue(label: "videoQueue"))
        
        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
        }
    }
    
    func startSession() {
        if !session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async {
                self.session.startRunning()
            }
        }
    }
    
    func stopSession() {
        if session.isRunning {
            session.stopRunning()
        }
    }
    
    func startDetecting(dataRate: Double, messageLength: Int, deltaAlpha: Double = 0.5, completion: @escaping (String) -> Void) {
        self.isDetecting = true
        self.dataRate = dataRate
        self.messageLength = messageLength
        self.deltaAlpha = deltaAlpha
        self.detectionCompletion = completion
        self.receivedBits = []
        self.brightnessHistory = []
        self.timeHistory = []
        self.fpsEstimate = 30.0
        self.fpsSamples = []
    }
    
    func stopDetecting() {
        isDetecting = false
        detectionCompletion = nil
    }
    
    // Efficient brightness measurement: sample a subset of pixels, compute luminance
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let imageBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        
        CVPixelBufferLockBaseAddress(imageBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(imageBuffer, .readOnly) }
        
        let width = CVPixelBufferGetWidth(imageBuffer)
        let height = CVPixelBufferGetHeight(imageBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRowOfPlane(imageBuffer, 0)
        
        guard let baseAddress = CVPixelBufferGetBaseAddress(imageBuffer) else { return }
        let buffer = baseAddress.assumingMemoryBound(to: UInt8.self)
        
        // Sample up to maxSamples pixels randomly to reduce CPU load
        let maxSamples = 2000
        let totalPixels = width * height
        let samples = min(maxSamples, totalPixels)
        var totalLum: Double = 0
        
        // stride to sample evenly
        let step = max(1, Int(Double(totalPixels) / Double(samples)))
        var count = 0
        var idx = 0
        while count < samples && idx < totalPixels {
            let x = idx % width
            let y = idx / width
            let pixelOffset = y * bytesPerRow + x * 4
            // BGRA layout for many pixel buffers — careful
            let b = Double(buffer[pixelOffset])
            let g = Double(buffer[pixelOffset + 1])
            let r = Double(buffer[pixelOffset + 2])
            // luminance (rec. 709)
            let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
            totalLum += lum
            count += 1
            idx += step
        }
        
        guard count > 0 else { return }
        let avgLum = totalLum / Double(count)
        
        // update fps estimate
        if let last = lastTimestamp {
            let delta = CMTimeSubtract(pts, last)
            let dt = max(1.0/120.0, CMTimeGetSeconds(delta))
            let instFps = 1.0 / dt
            fpsSamples.append(instFps)
            if fpsSamples.count > 10 { fpsSamples.removeFirst() }
            fpsEstimate = fpsSamples.reduce(0, +) / Double(fpsSamples.count)
        }
        lastTimestamp = pts
        
        DispatchQueue.main.async {
            self.averageBrightness = avgLum
            if self.isDetecting {
                // store sample + time
                let t = CACurrentMediaTime()
                self.brightnessHistory.append(avgLum)
                self.timeHistory.append(t)
                self.processIfReady()
            }
        }
    }
    
    // Called on main queue
    private func processIfReady() {
        // symbol duration
        let symbolDuration = max(0.02, 1.0 / max(1.0, dataRate))
        
        // Determine how many samples per symbol we expect (use fpsEstimate)
        let samplesPerSymbol = max(3, Int(round(fpsEstimate * symbolDuration)))
        
        if brightnessHistory.count >= samplesPerSymbol {
            // take last N samples corresponding to ~symbolDuration
            let startIndex = max(0, brightnessHistory.count - samplesPerSymbol)
            let sampleSlice = Array(brightnessHistory[startIndex..<brightnessHistory.count])
            let timeSlice = Array(timeHistory[startIndex..<timeHistory.count])
            
            if let bitChar = detectBit(from: sampleSlice, times: timeSlice, symbolDuration: symbolDuration) {
                receivedBits.append(bitChar)
                print("Received bit: \(bitChar) (\(receivedBits.count)/\(messageLength))")
                
                if receivedBits.count >= messageLength {
                    // finished
                    isDetecting = false
                    let result = String(receivedBits)
                    if let completion = detectionCompletion {
                        DispatchQueue.main.async {
                            completion(result)
                        }
                    }
                }
            }
            
            // keep only recent history (two symbols worth)
            let keep = samplesPerSymbol * 2
            if brightnessHistory.count > keep {
                brightnessHistory.removeFirst(brightnessHistory.count - keep)
                timeHistory.removeFirst(timeHistory.count - keep)
            }
        }
    }
    
    // Detect cycles/peaks in brightness slice
    // returns '0' or '1' or nil (if undecided)
    private func detectBit(from samples: [Double], times: [Double], symbolDuration: Double) -> Character? {
        guard samples.count >= 3, samples.count == times.count else { return nil }
        
        // smooth small noise: simple moving average window 3
        var smooth = [Double](repeating: 0.0, count: samples.count)
        for i in 0..<samples.count {
            let prev = samples[max(0, i-1)]
            let curr = samples[i]
            let next = samples[min(samples.count-1, i+1)]
            smooth[i] = (prev + curr + next) / 3.0
        }
        
        // count peaks (local maxima)
        var peaks = 0
        for i in 1..<(smooth.count - 1) {
            if smooth[i] > smooth[i-1] && smooth[i] > smooth[i+1] {
                peaks += 1
            }
        }
        
        // Estimate cycles: each cycle produces roughly one peak per half-cycle depending on sampling,
        // but for our modulation (sinusoid) we expect peaks ≈ cycles (1 peak per cycle).
        // Convert peaks to cycles estimate:
        let cyclesEstimate = Double(peaks)
        
        // Choose threshold (tunable): if cyclesEstimate < threshold -> 0 else 1
        // We expect cyclesLow ~= 1 cycle per symbol, cyclesHigh ~= 3 cycles per symbol (as transmitter uses)
        // Use midpoint threshold of 2 cycles.
        let thresholdCycles = 2.0
        
        if cyclesEstimate >= thresholdCycles {
            return "1"
        } else if cyclesEstimate >= 0.0 {
            return "0"
        } else {
            return nil
        }
    }
}

// MARK: - Results View
struct ResultsView: View {
    @ObservedObject var coordinator: CommunicationCoordinator
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Test Results")
                    .font(.headline)
                Spacer()
                Button("Clear") {
                    coordinator.clearResults()
                }
                .foregroundColor(.red)
            }
            .padding(.horizontal)
            
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(coordinator.testResults) { result in
                        ResultRow(result: result)
                    }
                }
            }
            .frame(maxHeight: 200)
        }
        .padding()
        .background(Color.gray.opacity(0.1))
        .cornerRadius(12)
        .padding()
    }
}

struct ResultRow: View {
    let result: TestResult
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Δα:\(String(format: "%.1f", result.deltaAlpha)) | \(result.distance)cm | \(Int(result.dataRate))bps")
                    .font(.caption)
                Text(String(format: "BER: %.1f%%", result.bitErrorRate))
                    .font(.caption2)
                    .foregroundColor(result.bitErrorRate == 0 ? .green : .red)
            }
            Spacer()
            Text("\(result.correctBits)/\(result.totalBits)")
                .font(.caption)
                .fontWeight(.bold)
        }
        .padding(8)
        .background(Color.white)
        .cornerRadius(8)
    }
}

// MARK: - Coordinator
class CommunicationCoordinator: ObservableObject {
    @Published var deltaAlpha: Double = 0.5
    @Published var distance: Int = 20
    @Published var dataRate: Double = 5
    @Published var testMessage: String = "10101100" // work with '0'/'1' characters
    @Published var testResults: [TestResult] = []
    
    private var lastTransmitted: String = ""
    
    func recordTransmission(bits: String) {
        lastTransmitted = bits
        print("Transmitted: \(bits)")
    }
    
    func calculateResults(transmitted: String, received: String) {
        let transmittedArray = Array(transmitted)
        let receivedArray = Array(received.prefix(transmitted.count))
        
        var correctBits = 0
        for i in 0..<min(transmittedArray.count, receivedArray.count) {
            if transmittedArray[i] == receivedArray[i] {
                correctBits += 1
            }
        }
        
        let totalBits = transmittedArray.count
        let bitErrorRate = (1.0 - Double(correctBits) / Double(totalBits)) * 100.0
        // Data-rate = correct bits per second (we don't have timing here; approximate by configured dataRate)
        let dataRateAchieved = Double(correctBits) / max(1.0, Double(totalBits) / dataRate)
        
        let result = TestResult(
            deltaAlpha: deltaAlpha,
            distance: distance,
            dataRate: dataRateAchieved,
            bitErrorRate: bitErrorRate,
            correctBits: correctBits,
            totalBits: totalBits,
            transmitted: transmitted,
            received: received
        )
        
        DispatchQueue.main.async {
            self.testResults.append(result)
        }
    }
    
    func clearResults() {
        testResults.removeAll()
    }
}

// MARK: - Test Result Model
struct TestResult: Identifiable {
    let id = UUID()
    let deltaAlpha: Double
    let distance: Int
    let dataRate: Double
    let bitErrorRate: Double
    let correctBits: Int
    let totalBits: Int
    let transmitted: String
    let received: String
}

// MARK: - Preview
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
