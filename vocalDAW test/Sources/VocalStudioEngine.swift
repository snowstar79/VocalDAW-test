import AVFoundation
import SwiftUI

enum VocalPreset: String, CaseIterable, Identifiable {
    case clean = "Чистый"
    case rapPunch = "Рэп / Читка"
    case popWide = "Поп / Объем"
    
    var id: String { self.rawValue }
}

class VocalStudioEngine: ObservableObject {
    private let engine = AVAudioEngine()
    private let beatPlayer = AVAudioPlayerNode()
    private let vocalPlayer = AVAudioPlayerNode()
    
    private let vocalEQ = AVAudioUnitEQ(numberOfBands: 3)
    private var vocalCompressor: AVAudioUnitEffect!
    private let vocalReverb = AVAudioUnitReverb()
    private let vocalDelay = AVAudioUnitDelay()
    private let vocalMonitorMixer = AVAudioMixerNode()
    
    private var beatFile: AVAudioFile?
    private var recordedVocalFile: AVAudioFile?
    private var recordingFileForWrite: AVAudioFile?
    
    @Published var isRecording = false
    @Published var isPlaying = false
    @Published var beatName = "Бит не выбран"
    @Published var hasRecording = false
    @Published var selectedPreset: VocalPreset = .rapPunch {
        didSet { applyPreset(selectedPreset) }
    }
    @Published var monitoringEnabled = false
    @Published var beatVolume: Float = 0.8 {
        didSet { beatPlayer.volume = beatVolume }
    }
    
    private var recordedURL: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("recorded_vocal.caf")
    }
    
    init() {
        setupAudioSession()
        setupCompressor()
        setupGraph()
        applyPreset(selectedPreset)
    }
    
    private func setupAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setPreferredIOBufferDuration(128.0 / 44100.0)
            try session.setActive(true)
        } catch {
            print("AudioSession error: \(error)")
        }
    }
    
    private func setupCompressor() {
        let desc = AudioComponentDescription(
            componentType: kAudioUnitType_Effect,
            componentSubType: kAudioUnitSubType_DynamicsProcessor,
            componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0,
            componentFlagsMask: 0
        )
        vocalCompressor = AVAudioUnitEffect(audioComponentDescription: desc)
    }
    
    private func setupGraph() {
        let inputNode = engine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)
        
        engine.attach(beatPlayer)
        engine.attach(vocalPlayer)
        engine.attach(vocalEQ)
        engine.attach(vocalCompressor)
        engine.attach(vocalReverb)
        engine.attach(vocalDelay)
        engine.attach(vocalMonitorMixer)
        
        // Бит -> MainMixer
        engine.connect(beatPlayer, to: engine.mainMixerNode, format: nil)
        
        // Микрофон и Плеер записанного вокала -> Цепочка эффектов -> MonitorMixer -> MainMixer
        engine.connect(inputNode, to: vocalMonitorMixer, format: inputFormat)
        engine.connect(vocalPlayer, to: vocalEQ, format: nil)
        
        // Эффекты вешаем на вход, чтобы слышать их в реальном времени и при воспроизведении
        engine.disconnectNodeOutput(inputNode)
        engine.connect(inputNode, to: vocalMonitorMixer, format: inputFormat)
        
        // Для простоты и стабильности на iOS 15: эффекты применяются при воспроизведении и мониторинге
        let chainInput = AVAudioMixerNode()
        engine.attach(chainInput)
        
        engine.connect(vocalMonitorMixer, to: chainInput, format: inputFormat)
        engine.connect(vocalPlayer, to: chainInput, format: inputFormat)
        
        engine.connect(chainInput, to: vocalEQ, format: inputFormat)
        engine.connect(vocalEQ, to: vocalCompressor, format: inputFormat)
        engine.connect(vocalCompressor, to: vocalReverb, format: inputFormat)
        engine.connect(vocalReverb, to: vocalDelay, format: inputFormat)
        engine.connect(vocalDelay, to: engine.mainMixerNode, format: inputFormat)
        
        vocalMonitorMixer.outputVolume = 0.0
        
        try? engine.start()
    }
    
    func applyPreset(_ preset: VocalPreset) {
        vocalEQ.bands[0].filterType = .highPass
        vocalEQ.bands[0].frequency = 85
        vocalEQ.bands[0].bypass = false
        
        vocalEQ.bands[1].filterType = .parametric
        vocalEQ.bands[1].frequency = 2500
        vocalEQ.bands[1].bandwidth = 1.0
        
        vocalEQ.bands[2].filterType = .highShelf
        vocalEQ.bands[2].frequency = 10000
        
        switch preset {
        case .clean:
            vocalEQ.bands[1].gain = 0
            vocalEQ.bands[2].gain = 0
            vocalCompressor.bypass = true
            vocalReverb.wetDryMix = 0
            vocalDelay.wetDryMix = 0
            
        case .rapPunch:
            vocalEQ.bands[0].frequency = 100
            vocalEQ.bands[1].gain = 3.5
            vocalEQ.bands[2].gain = 2.5
            vocalCompressor.bypass = false
            setCompressor(threshold: -18, headRoom: 5, attack: 0.005, release: 0.08)
            vocalReverb.loadFactoryPreset(.smallRoom)
            vocalReverb.wetDryMix = 12
            vocalDelay.wetDryMix = 0
            
        case .popWide:
            vocalEQ.bands[0].frequency = 85
            vocalEQ.bands[1].gain = 1.5
            vocalEQ.bands[2].gain = 4.5
            vocalCompressor.bypass = false
            setCompressor(threshold: -20, headRoom: 4, attack: 0.015, release: 0.15)
            vocalReverb.loadFactoryPreset(.mediumHall)
            vocalReverb.wetDryMix = 28
            vocalDelay.delayTime = 0.25
            vocalDelay.feedback = 20
            vocalDelay.wetDryMix = 15
        }
    }
    
    private func setCompressor(threshold: Float, headRoom: Float, attack: Float, release: Float) {
        let au = vocalCompressor.audioUnit
        AudioUnitSetParameter(au, kDynamicsProcessorParam_Threshold, kAudioUnitScope_Global, 0, threshold, 0)
        AudioUnitSetParameter(au, kDynamicsProcessorParam_HeadRoom, kAudioUnitScope_Global, 0, headRoom, 0)
        AudioUnitSetParameter(au, kDynamicsProcessorParam_AttackTime, kAudioUnitScope_Global, 0, attack, 0)
        AudioUnitSetParameter(au, kDynamicsProcessorParam_ReleaseTime, kAudioUnitScope_Global, 0, release, 0)
    }
    
    func importBeat(url: URL) {
        guard url.startAccessingSecurityScopedResource() else { return }
        defer { url.stopAccessingSecurityScopedResource() }
        
        // Копируем бит во временную папку приложения для надежного доступа
        let destURL = FileManager.default.temporaryDirectory.appendingPathComponent(url.lastPathComponent)
        try? FileManager.default.removeItem(at: destURL)
        do {
            try FileManager.default.copyItem(at: url, to: destURL)
            beatFile = try AVAudioFile(forReading: destURL)
            beatName = url.lastPathComponent
        } catch {
            print("Ошибка импорта бита: \(error)")
        }
    }
    
    func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }
    
    private func startRecording() {
        stopPlayback()
        if !engine.isRunning { try? engine.start() }
        
        vocalMonitorMixer.outputVolume = monitoringEnabled ? 1.0 : 0.0
        
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        
        try? FileManager.default.removeItem(at: recordedURL)
        guard let file = try? AVAudioFile(forWriting: recordedURL, settings: format.settings) else { return }
        recordingFileForWrite = file
        
        // Пишем чистый голос с микрофона, чтобы пресеты можно было менять после записи!
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            try? self?.recordingFileForWrite?.write(from: buffer)
        }
        
        if let beatFile = beatFile {
            beatPlayer.scheduleFile(beatFile, at: nil, completionHandler: nil)
            beatPlayer.play()
        }
        
        isRecording = true
        hasRecording = false
    }
    
    func stopRecording() {
        guard isRecording else { return }
        beatPlayer.stop()
        engine.inputNode.removeTap(onBus: 0)
        vocalMonitorMixer.outputVolume = 0.0
        recordingFileForWrite = nil
        isRecording = false
        
        if let file = try? AVAudioFile(forReading: recordedURL) {
            recordedVocalFile = file
            hasRecording = true
        }
    }
    
    func togglePlayback() {
        if isPlaying {
            stopPlayback()
        } else {
            startPlayback()
        }
    }
    
    private func startPlayback() {
        if isRecording { stopRecording() }
        if !engine.isRunning { try? engine.start() }
        
        if let beatFile = beatFile {
            beatPlayer.scheduleFile(beatFile, at: nil, completionHandler: nil)
            beatPlayer.play()
        }
        
        if let vocalFile = recordedVocalFile {
            vocalPlayer.scheduleFile(vocalFile, at: nil, completionHandler: nil)
            vocalPlayer.play()
        }
        
        isPlaying = true
    }
    
    func stopPlayback() {
        beatPlayer.stop()
        vocalPlayer.stop()
        isPlaying = false
    }
}
