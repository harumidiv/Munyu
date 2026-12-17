import Foundation

/// Mumbled speech: one short syllable for every letter of a line, in the voice
/// of its speaker. The caption follows the same timetable as the sound.
struct Babble {
  struct Voice {
    /// Pitch in hertz, and how far it wanders from letter to letter.
    let pitch: Double, swing: Double
    /// Size of the mouth: above 1 is small and bright, below 1 large and dark.
    let mouth: Double
    let pace: Double
    let growl: Double
    let volume: Double

    static func of(_ speaker: Beat.Speaker) -> Voice {
      switch speaker {
      case .munyu: return .init(pitch: 410, swing: 0.2, mouth: 1.3, pace: 0.072, growl: 0, volume: 0.36)
      case .king: return .init(pitch: 112, swing: 0.15, mouth: 0.8, pace: 0.092, growl: 0.4, volume: 0.46)
      case .none: return .init(pitch: 235, swing: 0.1, mouth: 1.05, pace: 0.07, growl: 0, volume: 0.2)
      }
    }
  }

  struct Letter {
    let start: Double, length: Double
    /// Nil for spaces and punctuation, which are only a pause.
    let vowel: Character?
    /// A puff of breath opens the syllable.
    let breathy: Bool
    let pitch: Double
  }

  let voice: Voice
  let letters: [Letter]
  let duration: Double
  static let rate = 24000

  init(_ text: String, by speaker: Beat.Speaker) {
    let voice = Voice.of(speaker)
    let characters = Array(text)
    var letters = [Letter]()
    var time = 0.0
    var last: Character = "u"
    /// Letters since the last breath. The pitch falls gently along a phrase.
    var run = 0
    for (i, c) in characters.enumerated() {
      var length = voice.pace
      var vowel: Character?
      var breathy = false
      switch c {
      case "。", "！", "？", "!", "?": length = 0.24; run = 0
      case "、": length = 0.17; run = 0
      case "…": length = 0.15; run = 0
      case "\n": length = 0.06
      case " ", "　": length = 0.025
      case "「", "」", "『", "』": length = 0.01
      case "っ", "ッ": break
      case "ー": vowel = last
      default:
        (vowel, breathy) = Self.sound(of: c)
        last = vowel ?? last
      }
      // The same letter in another place should not sound the same.
      let seed = (c.unicodeScalars.first?.value ?? 0) &* 31 &+ UInt32(i) &* 17
      let wander = sin(Double(seed) * 1.7) * voice.swing
      var pitch = voice.pitch * (1 + wander) * (1.06 - 0.012 * Double(min(run, 12)))
      let ending = characters[(i + 1)...].first { !" 　".contains($0) }
      if ending == "？" || ending == "?" { pitch *= 1.35 }
      if ending == "！" || ending == "!" { pitch *= 1.14 }
      letters.append(
        .init(start: time, length: length, vowel: vowel, breathy: breathy, pitch: pitch))
      if vowel != nil { run += 1 }
      time += length
    }
    self.voice = voice
    self.letters = letters
    duration = time
  }

  /// How many letters have been spoken by then.
  func spoken(at time: Double) -> Int {
    letters.firstIndex { $0.start > time } ?? letters.count
  }

  private static func sound(of c: Character) -> (Character, Bool) {
    let latin = String(c).applyingTransform(.toLatin, reverse: false)?.lowercased() ?? ""
    let kana = c.unicodeScalars.allSatisfy { (0x3041...0x30ff).contains($0.value) }
    if kana {
      if let vowel = latin.last(where: { "aiueo".contains($0) }) {
        return (vowel, latin.first.map { "kstchpf".contains($0) } ?? false)
      }
      return ("n", false)
    }
    // A kanji mumbles something, and always the same thing.
    let value = Int(c.unicodeScalars.first?.value ?? 0)
    return (Array("aiueo")[value % 5], value % 3 == 0)
  }

  private static func mouth(_ vowel: Character) -> (Double, Double) {
    switch vowel {
    case "a": return (780, 1250)
    case "i": return (310, 2200)
    case "e": return (480, 1850)
    case "o": return (480, 880)
    case "n": return (260, 1000)
    default: return (350, 1150)
    }
  }

  /// The whole line, between -1 and 1.
  func samples() -> [Double] {
    let rate = Double(Self.rate)
    var out = [Double](repeating: 0, count: Int((duration + 0.06) * rate))
    var seed: UInt32 = 7
    for letter in letters {
      guard let vowel = letter.vowel else { continue }
      let (low, high) = Self.mouth(vowel)
      // Ring a little into the next letter, so the line runs together.
      let length = letter.length * 1.22
      let count = Int(length * rate), first = Int(letter.start * rate)
      var angle = 0.0, hiss = 0.0
      for i in 0..<count where first + i < out.count {
        let time = Double(i) / rate, t = Double(i) / Double(count)
        // Closed lips open into the vowel and shut again: "mo-go mo-go".
        let open = min(1, t / 0.34) * min(1, (1 - t) / 0.3)
        let a = (260 + (low - 260) * open) * voice.mouth
        let b = (900 + (high - 900) * open) * voice.mouth
        let pitch = letter.pitch * (0.93 + 0.11 * sin(.pi * t))
        angle += 2 * .pi * pitch / rate
        var tone = 0.0
        for k in 1...14 {
          let f = pitch * Double(k)
          guard f < 3800 else { break }
          let near = exp(-pow((f - a) / (170 * voice.mouth), 2))
          let far = exp(-pow((f - b) / (260 * voice.mouth), 2))
          let gain = (k == 1 ? 0.42 : 0.1 / Double(k)) + near + 0.42 * open * far
          tone += gain * sin(Double(k) * angle)
        }
        tone *= 1 - voice.growl * (0.5 + 0.5 * sin(angle / 2))
        seed = seed &* 1_664_525 &+ 1_013_904_223
        hiss += (Double(seed >> 16) / 32768 - 1 - hiss) * 0.45
        let breath = letter.breathy ? 0.5 * hiss * exp(-time * 130) : 0
        let envelope = min(1, time / 0.009) * min(1, (length - time) / 0.022) * (0.5 + 0.5 * open)
        out[first + i] += (0.62 * tone + breath) * envelope
      }
    }
    // A hand over the mouth.
    let muffle = 1 - exp(-2 * .pi * 1250 * voice.mouth * voice.mouth / rate)
    var soft = 0.0
    return out.map {
      soft += (tanh(1.3 * $0) - soft) * muffle
      return soft * voice.volume
    }
  }

  func wave() -> Data {
    let sound = samples()
    var data = Data(capacity: 44 + sound.count * 2)
    func word(_ x: Int, _ bytes: Int = 4) {
      for i in 0..<bytes { data.append(UInt8(truncatingIfNeeded: x >> (8 * i))) }
    }
    data.append(contentsOf: "RIFF".utf8)
    word(36 + sound.count * 2)
    data.append(contentsOf: "WAVEfmt ".utf8)
    [16, 65537, Self.rate, Self.rate * 2, 1_048_578].forEach { word($0) }
    data.append(contentsOf: "data".utf8)
    word(sound.count * 2)
    for sample in sound { word(Int(sample * 32000), 2) }
    return data
  }
}
