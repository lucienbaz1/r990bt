import Accelerate

/// Niveaux par tiers d'octave (63 Hz et au-dessus, 23 bandes), moyennés sur tout l'enregistrement.
enum Meter {
    static let size = 32768
    static let centers = (0..<23).map { 63 * pow(2, Double($0) / 3) }

    static func levels(_ x: [Float], rate: Double) -> [Double] {
        let n = size, half = n / 2, log2n = vDSP_Length(15)
        guard x.count >= n, let fft = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else { return centers.map { _ in -200 } }
        defer { vDSP_destroy_fftsetup(fft) }
        var window = [Float](repeating: 0, count: n); vDSP_hann_window(&window, vDSP_Length(n), Int32(vDSP_HANN_NORM))
        var power = [Double](repeating: 0, count: half), count = 0, at = 0
        var frame = window, re = [Float](repeating: 0, count: half), im = re, mag = re
        while at + n <= x.count {
            x.withUnsafeBufferPointer { vDSP_vmul($0.baseAddress! + at, 1, window, 1, &frame, 1, vDSP_Length(n)) }
            re.withUnsafeMutableBufferPointer { r in im.withUnsafeMutableBufferPointer { i in
                var z = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                frame.withUnsafeBytes { vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &z, 1, vDSP_Length(half)) }
                vDSP_fft_zrip(fft, &z, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&z, 1, &mag, 1, vDSP_Length(half))
            } }
            for k in 1..<half { power[k] += Double(mag[k]) }
            count += 1; at += half
        }
        let bin = rate / Double(n), scale = 1 / (Double(count) * Double(n) * Double(n))
        return centers.map { f in
            let lo = Int((f * pow(2, -1.0 / 6) / bin).rounded(.up)), hi = min(half - 1, Int((f * pow(2, 1.0 / 6) / bin).rounded(.up)) - 1)
            return 10 * log10((lo <= hi ? power[lo...hi].reduce(0, +) : 0) * scale + 1e-20)
        }
    }

    /// Bruit rose, environ -20 dBFS.
    static func pink(_ count: Int) -> [Float] {
        var p = [Double](repeating: 0, count: 7), out = [Double](repeating: 0, count: count), energy = 0.0
        for i in 0..<count {
            let w = Double.random(in: -1...1)
            p[0] = 0.99886 * p[0] + w * 0.0555179; p[1] = 0.99332 * p[1] + w * 0.0750759; p[2] = 0.969 * p[2] + w * 0.153852
            p[3] = 0.8665 * p[3] + w * 0.3104856; p[4] = 0.55 * p[4] + w * 0.5329522; p[5] = -0.7616 * p[5] - w * 0.016898
            var v = w * 0.5362; for q in p { v += q }
            out[i] = v; p[6] = w * 0.115926; energy += v * v
        }
        let k = 0.1 / (energy / Double(max(count, 1))).squareRoot()
        return out.map { Float($0 * k) }
    }
}
