import AVFoundation

/// Micro de l'iPhone + souffle vers l'enceinte en A2DP, ce qu'une page web ne peut pas faire sur iOS.
final class RoomAudio {
    typealias Done = (Result<Any, Failure>) -> Void
    private var engine: AVAudioEngine?, player: AVAudioPlayerNode?, rate = 48000.0, run = 0
    private let lock = NSLock()
    private var samples: [Float] = [], wanted = 0, waiting: Done?, serial = 0

    func start(_ done: @escaping Done) {
        stop(); run += 1; let id = run
        AVAudioApplication.requestRecordPermission { ok in
            DispatchQueue.main.async {
                guard id == self.run else { return done(.failure(Failure("AbortError", "annulé"))) }
                guard ok else { return done(.failure(Failure("NotAllowedError", "Le micro est refusé. Autorise-le dans Réglages > R990BT."))) }
                self.route(modes: [.measurement, .default], id: id, done)
            }
        }
    }
    // Certaines versions d'iOS perdent la sortie A2DP selon le mode : on essaie les deux.
    private func route(modes: [AVAudioSession.Mode], id: Int, _ done: @escaping Done) {
        let s = AVAudioSession.sharedInstance()
        do {
            try s.setCategory(.playAndRecord, mode: modes[0], options: [.allowBluetoothA2DP])
            try s.setActive(true)
            if let mic = s.availableInputs?.first(where: { $0.portType == .builtInMic }) { try? s.setPreferredInput(mic) }
        } catch { return done(.failure(Failure("OperationError", "Le micro n'a pas démarré : " + error.localizedDescription))) }
        waitRoute(tries: 8, id: id) { a2dp in
            guard id == self.run else { return done(.failure(Failure("AbortError", "annulé"))) }
            if !a2dp, modes.count > 1 { return self.route(modes: Array(modes.dropFirst()), id: id, done) }
            do { try self.open(); done(.success(["a2dp": a2dp, "route": s.currentRoute.outputs.map(\.portName).joined(separator: ", ")])) }
            catch { self.stop(); done(.failure(Failure("OperationError", "Le micro n'a pas démarré : " + error.localizedDescription))) }
        }
    }
    private func waitRoute(tries: Int, id: Int, _ done: @escaping (Bool) -> Void) {
        if AVAudioSession.sharedInstance().currentRoute.outputs.contains(where: { $0.portType == .bluetoothA2DP }) { return done(true) }
        guard tries > 0, id == run else { return done(false) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.waitRoute(tries: tries - 1, id: id, done) }
    }
    private func open() throws {
        let e = AVAudioEngine(), p = AVAudioPlayerNode(), input = e.inputNode, format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw Failure("OperationError", "aucun micro") }
        rate = format.sampleRate
        let out = e.outputNode.outputFormat(forBus: 0).sampleRate
        guard let stereo = AVAudioFormat(standardFormatWithSampleRate: out > 0 ? out : 48000, channels: 2) else { throw Failure("OperationError", "format audio") }
        e.attach(p); e.connect(p, to: e.mainMixerNode, format: stereo)
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] b, _ in self?.take(b) }
        e.prepare(); try e.start()
        engine = e; player = p
    }
    private func take(_ b: AVAudioPCMBuffer) {
        guard let c = b.floatChannelData?[0] else { return }
        lock.lock(); defer { lock.unlock() }
        guard waiting != nil else { return }
        let step = b.format.isInterleaved ? Int(b.format.channelCount) : 1
        for i in 0..<Int(b.frameLength) { samples.append(c[i * step]) }
        guard samples.count >= wanted, let done = waiting else { return }
        let x = samples, r = rate; waiting = nil; samples = []
        DispatchQueue.global(qos: .userInitiated).async { done(.success(["levels": Meter.levels(x, rate: r), "loud": x.contains { abs($0) > 0.985 }])) }
    }
    func listen(_ sec: Double, _ done: @escaping Done) {
        guard engine != nil else { return done(.failure(Failure("OperationError", "micro arrêté"))) }
        lock.lock(); serial += 1; let id = serial; samples = []; wanted = max(Meter.size, Int(min(max(sec, 0), 30) * rate)); waiting = done; lock.unlock()
        DispatchQueue.main.asyncAfter(deadline: .now() + sec + 5) { [weak self] in
            guard let self else { return }
            self.lock.lock(); let d = id == self.serial ? self.waiting : nil; if d != nil { self.waiting = nil; self.samples = [] }; self.lock.unlock()
            d?(.failure(Failure("OperationError", "Le micro s'est interrompu pendant la mesure.")))
        }
    }
    func noise() {
        guard let p = player, p.engine?.isRunning == true else { return }
        let f = p.outputFormat(forBus: 0), n = Int(f.sampleRate * 8), ramp = Int(f.sampleRate * 1.5)
        func buffer(_ count: Int, fade: Bool) -> AVAudioPCMBuffer? {
            guard let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(count)) else { return nil }
            b.frameLength = AVAudioFrameCount(count)
            for ch in 0..<Int(f.channelCount) { let x = Meter.pink(count); for i in 0..<count { b.floatChannelData![ch][i] = fade ? x[i] * Float(i) / Float(count) : x[i] } }
            return b
        }
        guard let a = buffer(ramp, fade: true), let l = buffer(n, fade: false) else { return }
        p.scheduleBuffer(a); p.scheduleBuffer(l, at: nil, options: .loops); p.play()
    }
    func stop() {
        run += 1
        lock.lock(); let d = waiting; waiting = nil; samples = []; lock.unlock()
        d?(.failure(Failure("AbortError", "annulé")))
        guard let e = engine else { return }
        player?.stop(); e.inputNode.removeTap(onBus: 0); e.stop(); engine = nil; player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
    }
}
