import Foundation
// Bruit rose : plat par tiers d'octave ; sinus à 1 kHz : seule sa bande monte.
let x = Meter.pink(48000 * 12), l = Meter.levels(x, rate: 48000), m = l.reduce(0, +) / 23
let spread = l.map { abs($0 - m) }.max()!
let rms = (x.reduce(0) { $0 + Double($1 * $1) } / Double(x.count)).squareRoot()
let s = (0..<96000).map { Float(0.1 * sin(2 * .pi * 1000 * Double($0) / 48000)) }, t = Meter.levels(s, rate: 48000)
let top = t.firstIndex(of: t.max()!)!
print("ecart max \(spread) dB, rms \(rms), sinus dans \(Meter.centers[top]) Hz")
precondition(spread < 1.5 && abs(rms - 0.1) < 0.001 && Int(Meter.centers[top]) == 1008 && t[top] - t[top - 3] > 40)
print("MESURE OK")
