import AVFoundation
import CoreHaptics
import SceneKit
import SwiftUI

private let worlds = ["パステル", "おかし", "ゼリー", "あわのおふろ", "スライム", "雲と虹", "宇宙"]

struct JumpPlan {
  let step: Int
  static let minimum: Float = 1.42
  static let range: Float = 3.58
  static func distance(_ seconds: Double) -> Float {
    minimum + range * Float(min(1, max(0, seconds)))
  }
  var gap: Float {
    // Alternate near and far targets so a full charge cannot reach the following platform.
    let n = step / 2
    let far: [Float] = [4.32, 3.94, 4.58, 4.1, 4.46]
    let near: [Float] = [2.82, 3.56, 3.14, 2.7, 3.28, 3.74]
    return step.isMultiple(of: 2) ? far[n % far.count] : near[n % near.count]
  }
  var radius: Float { max(0.4, 0.66 - Float(step) * 0.005) }
  func hits(_ distance: Float) -> Bool { abs(distance - gap) <= radius }
  func offset(_ k: Int) -> Float {
    (min(0, k)..<max(0, k)).reduce(Float(0)) {
      $0 + (k < 0 ? -1 : 1) * JumpPlan(step: step + $1).gap
    }
  }
}

struct ContentView: View {
  @AppStorage("quiet") private var quiet = false
  @State private var stairs = false
  /// Nothing is chosen yet when the app opens.
  @State private var file: SaveFile?
  @State private var stage = Stage.ID.hub
  @ObservedObject private var launchAd = AppOpenAdManager.shared

  var body: some View {
    Group {
      if !launchAd.finished {
        // The launch picture stays until the ad is closed or given up.
        LaunchPicture().overlay(alignment: .bottom) {
          ProgressView().tint(.white).padding(12)
            .background(Color(white: 0.2).opacity(0.6), in: Circle()).padding(16)
        }
      } else if stairs {
        StairGame { stairs = false }
      } else if let file {
        Adventure(stage: stage, quiet: $quiet) {
          file.enter($0)
          stage = $0
        } stairs: {
          stairs = true
        } exit: {
          self.file = nil
        }
        // Every course builds its own world.
        .id(stage)
        .ignoresSafeArea()
      } else {
        SaveSelect { chosen in
          SaveFile.current = chosen
          stage = BerryBook.opening()
          file = chosen
        } stairs: {
          stairs = true
        }
      }
    }
    .statusBarHidden()
    .task {
      // Prepare the players during launch, before either game can be selected.
      Feedback.shared.quiet = quiet
      // The consent dialogs need a window that is already on screen.
      try? await Task.sleep(for: .seconds(1))
      AppOpenAdManager.shared.start()
      RewardedAdManager.shared.start()
    }
  }
}

private struct StairGame: View {
  var explore: () -> Void
  @AppStorage("stairs") private var count = 0
  @AppStorage("bestStairs") private var best = 0
  @AppStorage("quiet") private var quiet = false
  var body: some View {
    ZStack {
      LinearGradient(
        colors: count / 30 % 7 == 6
          ? [.indigo, .purple, .pink]
          : [
            Color(red: 0.56, green: 0.83, blue: 1), Color(red: 0.98, green: 0.89, blue: 1),
            Color(red: 1, green: 0.81, blue: 0.78),
          ], startPoint: .top, endPoint: .bottom)
      StairView(count: $count, quiet: quiet)
    }
    .ignoresSafeArea()
    .onChange(of: count, initial: true) { _, value in best = max(best, value) }
    .overlay {
      GeometryReader { geo in
        let wide = geo.size.width > geo.size.height
        VStack(spacing: 6) {
          HStack(alignment: .top) {
            VStack(alignment: .leading) {
              Text("WORLD \(count / 30 % 7 + 1)   \(worlds[count / 30 % 7])").font(.caption.bold())
              Text("\(count) 段").font(
                .system(size: wide ? 24 : 30, weight: .heavy, design: .rounded))
              Text("BEST  \(max(best,count))").font(.caption.bold())
            }.padding(.horizontal, 18).padding(.vertical, 10).background(
              .white.opacity(0.8), in: RoundedRectangle(cornerRadius: 23))
            Spacer()
            if wide && count < 3 {
              instruction
              Spacer()
            }
            Button(action: explore) {
              Label("冒険", systemImage: "map.fill").font(.subheadline.bold())
                .padding(12).background(.white.opacity(0.85), in: Capsule())
            }
            Button {
              quiet.toggle()
            } label: {
              Image(systemName: quiet ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(
                width: 48, height: 48
              ).background(.white.opacity(0.85), in: Circle())
            }.accessibilityLabel(quiet ? "音をオン" : "音をオフ")
          }
          Spacer()
          if !wide && count < 3 { instruction }
        }.foregroundStyle(Color(red: 0.24, green: 0.22, blue: 0.43)).padding(14)
      }
    }
  }

  private var instruction: some View {
    Text("長押しして、緑のゾーンで離そう").font(.subheadline.bold())
      .lineLimit(1).minimumScaleFactor(0.72).padding(12)
      .background(.white.opacity(0.85), in: Capsule()).allowsHitTesting(false)
  }
}

private struct StairView: UIViewRepresentable {
  @Binding var count: Int
  let quiet: Bool
  func makeUIView(context: Context) -> Staircase {
    let v = Staircase(frame: .zero, options: nil)
    v.setup(count)
    v.arrived = { count = $0 }
    return v
  }
  func updateUIView(_ v: Staircase, context: Context) {
    v.fx.quiet = quiet
  }
}

// Starting a player or the haptic engine activates the audio session, which can
// block for a while. Everything below `queue` is only touched on that queue.
final class Feedback: @unchecked Sendable {
  static let shared = Feedback()

  /// Set and read on the main thread.
  var quiet = false {
    didSet { if quiet && !oldValue { queue.async { self.silence(); self.hush() } } }
  }
  private let queue = DispatchQueue(label: "munyu.feedback", qos: .userInitiated)
  private var engine: CHHapticEngine?
  private var player: CHHapticPatternPlayer?
  private var audio: AVAudioPlayer?
  private var stepAudio: AVAudioPlayer?
  /// Landings have their own voice, so they never cut off a pickup or a cry.
  private var landAudio: AVAudioPlayer?
  private var landPlayer: CHHapticPatternPlayer?
  private var landings = [Landing: AVAudioPlayer]()
  private var clips = [Int: AVAudioPlayer]()
  /// Speech is not cut short by the other sounds.
  private var speech: AVAudioPlayer?

  /// Sounds that stand apart from the three materials, by their waveform.
  private enum Cue: Int { case shell = 4, metal, charge, footstep, squish, stomp }

  init() {
    queue.async {
      if CHHapticEngine.capabilitiesForHardware().supportsHaptics {
        self.engine = try? CHHapticEngine()
        self.engine?.playsHapticsOnly = true
        self.engine?.isAutoShutdownEnabled = true
        try? self.engine?.start()
      }
      self.warm(0, 0)
    }
  }

  // MARK: Landings

  /// What the rider lands on, each with a sound and a touch of its own.
  enum Landing: Int, CaseIterable {
    case ground, macaron, pudding, foam, jelly, slime

    init(_ footing: Footing?) {
      switch footing {
      case .macaron?: self = .macaron
      case .pudding?: self = .pudding
      case .foam?: self = .foam
      case .jelly?: self = .jelly
      case .slime?: self = .slime
      // Wax cracks with its own sound; once broken it is firm like a macaron.
      case .wax?: self = .macaron
      case nil: self = .ground
      }
    }
  }

  /// Plays the landing on the given footing; `strength` from 0 to 1 follows the fall.
  func land(_ kind: Landing, strength: Float = 1) {
    let audible = !quiet
    let strength = min(1, max(0.3, strength))
    queue.async {
      if audible, let clip = self.landing(kind) {
        self.landAudio?.stop()
        self.landAudio = clip
        clip.currentTime = 0
        clip.volume = 0.45 + 0.45 * strength
        clip.play()
      }
      guard let engine = self.engine, let pattern = try? Self.landingPattern(kind, strength: strength)
      else { return }
      do {
        try engine.start()
        try self.landPlayer?.stop(atTime: 0)
        self.landPlayer = try engine.makePlayer(with: pattern)
        try self.landPlayer?.start(atTime: 0)
      } catch { self.landPlayer = nil }
    }
  }

  private func landing(_ kind: Landing) -> AVAudioPlayer? {
    if let cached = landings[kind] { return cached }
    let player = try? AVAudioPlayer(data: Self.wav(Self.landingSamples(kind)))
    player?.prepareToPlay()
    landings[kind] = player
    return player
  }

  static func landingPattern(_ kind: Landing, strength: Float) throws -> CHHapticPattern {
    // (time, intensity, sharpness) of each tap.
    let taps: [(Double, Float, Float)]
    switch kind {
    case .ground: taps = [(0, 0.7, 0.5)]
    case .macaron: taps = [(0, 0.55, 0.15), (0.05, 0.3, 0.1)]
    case .pudding: taps = [(0, 0.6, 0.25), (0.07, 0.42, 0.2), (0.14, 0.28, 0.2), (0.21, 0.16, 0.2)]
    case .foam: taps = (0..<6).map { (Double($0) * 0.035, 0.42 - Float($0) * 0.055, 0.85) }
    case .jelly: taps = [(0, 0.65, 0.3), (0.12, 0.45, 0.45)]
    case .slime: taps = [(0, 0.5, 0.05), (0.04, 0.4, 0.05), (0.09, 0.25, 0.05)]
    }
    return try CHHapticPattern(
      events: taps.map { time, intensity, sharpness in
        CHHapticEvent(
          eventType: .hapticTransient,
          parameters: [
            .init(parameterID: .hapticIntensity, value: intensity * (0.5 + 0.5 * strength)),
            .init(parameterID: .hapticSharpness, value: sharpness),
          ], relativeTime: time)
      }, parameters: [])
  }

  /// Phone speakers barely play below 300 Hz, so every landing lives mostly above it.
  static func landingSamples(_ kind: Landing) -> [Float] {
    let rate: Float = 24000
    let duration: Float = [0.13, 0.17, 0.34, 0.32, 0.3, 0.26][kind.rawValue]
    let n = Int(duration * rate)
    var seed: UInt32 = 0x9E37_79B9 &+ UInt32(kind.rawValue)
    func noise() -> Float {
      seed = seed &* 1_664_525 &+ 1_013_904_223
      return Float(seed >> 8) / Float(1 << 23) - 1
    }
    var out = [Float](repeating: 0, count: n)
    var phase: Float = 0, low: Float = 0, last: Float = 0
    // Bubbles for the foam: start time and pitch.
    let bubbles: [(Float, Float)] = (0..<9).map { i -> (Float, Float) in
      let k = Float(i)
      let start: Float = 0.01 + k * 0.028 + 0.012 * sin(k * 2.3)
      let pitch: Float = 1500 + 260 * Float((i * 7) % 6)
      return (start, pitch)
    }
    for i in 0..<n {
      let t = Float(i) / rate
      let attack = min(1, t / 0.004)
      var v: Float
      switch kind {
      case .ground:
        // A soft "tosu": a short body and a dusty click.
        phase += 2 * .pi * (430 - 900 * t) / rate
        low += 0.25 * (noise() - low)
        v = 0.7 * sin(phase) * exp(-t * 38) + 0.5 * low * exp(-t * 70)
      case .macaron:
        // A squeezy "funi": a gliding squeak over a muffled puff.
        phase += 2 * .pi * (760 - 1900 * t) / rate
        low += 0.12 * (noise() - low)
        v = (0.75 * sin(phase) + 0.25 * sin(2 * phase)) * exp(-t * 20) + 0.6 * low * exp(-t * 45)
      case .pudding:
        // A wobbling "purun" that keeps quivering after the touch.
        let wobble = sin(2 * .pi * 13 * t)
        phase += 2 * .pi * 540 * (1 + 0.16 * wobble * exp(-t * 5)) / rate
        v = (sin(phase) + 0.3 * sin(2 * phase)) * exp(-t * 8.5) * (0.72 + 0.28 * wobble)
      case .foam:
        // A fizzy "shuwa": bright hiss and popping bubbles.
        let white = noise()
        let hiss = white - last
        last = white
        v = 0.32 * hiss * exp(-t * 9) * min(1, t / 0.02)
        for (start, pitch) in bubbles where t >= start && t < start + 0.04 {
          let a = t - start
          v += 0.45 * sin(2 * .pi * pitch * (1 + 3 * a) * a) * exp(-a * 110)
        }
      case .jelly:
        // A springy "poyon" that bounces up in pitch.
        let rise = min(1, t / 0.11)
        phase += 2 * .pi * (380 + 420 * rise * rise * (3 - 2 * rise) + 30 * sin(2 * .pi * 9 * t)) / rate
        v = (sin(phase) + 0.35 * sin(2 * phase) + 0.12 * sin(3 * phase)) * exp(-t * 7.5)
      case .slime:
        // A wet "nucha": a sinking gurgle with a sticky smack.
        phase += 2 * .pi * (950 * exp(-t * 6) + 260) / rate
        low += 0.3 * (noise() - low)
        let gurgle = 0.6 + 0.4 * sin(2 * .pi * 38 * t)
        v = 0.8 * sin(phase) * gurgle * exp(-t * 11) + 0.55 * low * exp(-t * 60)
      }
      out[i] = v * attack
    }
    let peak = out.map(abs).max() ?? 1
    return out.map { $0 / max(peak, 0.0001) * 0.85 }
  }

  /// 16-bit mono WAV data at 24 kHz.
  static func wav(_ samples: [Float]) -> Data {
    var data = Data()
    func word(_ x: Int, _ bytes: Int = 4) {
      for i in 0..<bytes { data.append(UInt8(truncatingIfNeeded: x >> (8 * i))) }
    }
    data.append(contentsOf: "RIFF".utf8)
    word(36 + samples.count * 2)
    data.append(contentsOf: "WAVEfmt ".utf8)
    [16, 65537, 24000, 48000, 1_048_578].forEach { word($0) }
    data.append(contentsOf: "data".utf8)
    word(samples.count * 2)
    for sample in samples { word(Int(max(-1, min(1, sample)) * 32000), 2) }
    return data
  }

  // Yield between clips so the first action can jump ahead of the rest of the bank.
  private func warm(_ material: Int, _ phase: Int) {
    guard phase <= Cue.stomp.rawValue else { return warmLandings(0) }
    queue.async {
      _ = self.clip(material, phase)
      let varies = phase < 4 || phase == Cue.footstep.rawValue
      if varies && material < 2 { self.warm(material + 1, phase) }
      else { self.warm(0, phase + 1) }
    }
  }

  private func warmLandings(_ next: Int) {
    guard let kind = Landing(rawValue: next) else { return }
    queue.async {
      _ = self.landing(kind)
      self.warmLandings(next + 1)
    }
  }

  private func clip(_ material: Int, _ phase: Int) -> AVAudioPlayer? {
    let key = phase * 3 + material
    if let cached = clips[key] { return cached }
    let player: AVAudioPlayer?
    let cue = Cue(rawValue: phase)
    if (cue == .metal || cue == .stomp),
      let url = Bundle.main.url(forResource: cue == .metal ? "kan" : "monyu", withExtension: "mp3"),
      let recording = try? AVAudioPlayer(contentsOf: url)
    {
      recording.volume = cue == .metal ? 0.5 : 0.6
      player = recording
    } else if phase <= Cue.squish.rawValue {
      player = try? AVAudioPlayer(data: Self.wave(material, phase))
    } else {
      return nil
    }
    player?.prepareToPlay()
    clips[key] = player
    return player
  }

  func rush() { play(2, 0, cue: .charge) }
  func munyu() { play(2, 3, cue: .squish) }
  func stomp() { play(2, 3, cue: .stomp) }
  func crack() { play(0, 2, cue: .shell) }
  func clang() { play(1, 2, cue: .metal) }

  /// Taking damage: the hurt sound with a hard knock and a short, fading rumble,
  /// stronger than any gesture so a hit is felt even with the sound off.
  func hurt() {
    let audible = !quiet
    queue.async {
      self.halt()
      if audible { self.sound(self.clip(2, 2), pan: -0.14) }
      guard let pattern = try? Self.hurtPattern() else { return }
      self.vibrate(pattern)
    }
  }

  static func hurtPattern() throws -> CHHapticPattern {
    func event(
      _ type: CHHapticEvent.EventType, _ intensity: Float, _ sharpness: Float, at time: Double,
      for duration: Double = 0
    ) -> CHHapticEvent {
      CHHapticEvent(
        eventType: type,
        parameters: [
          .init(parameterID: .hapticIntensity, value: intensity),
          .init(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: time, duration: duration)
    }
    let rumble = 0.42
    let fade = CHHapticParameterCurve(
      parameterID: .hapticIntensityControl,
      controlPoints: [
        .init(relativeTime: 0, value: 1), .init(relativeTime: 0.12, value: 0.75),
        .init(relativeTime: rumble, value: 0),
      ], relativeTime: 0.02)
    return try CHHapticPattern(
      events: [
        event(.hapticTransient, 1, 0.75, at: 0),
        event(.hapticContinuous, 1, 0.2, at: 0.02, for: rumble),
        event(.hapticTransient, 0.75, 0.45, at: 0.17),
      ], parameterCurves: [fade])
  }

  // A separate voice keeps the quiet taps from interrupting pickups and boss cues.
  func footstep(_ material: Int, strength: Float, pan: Float) {
    guard !quiet else { return }
    queue.async {
      guard let clip = self.clip(material, Cue.footstep.rawValue) else { return }
      self.stepAudio = clip
      clip.currentTime = 0
      clip.volume = 0.32 + 0.2 * strength
      clip.pan = pan
      clip.play()
    }
  }

  // A sliding fundamental, wet overtones and a decaying pop.
  static func wave(_ m: Int, _ phase: Int) -> Data {
    let duration = [0.11, 0.72, 0.17, 0.37, 0.24, 0.31, 0.43, 0.095, 0.36][phase]
    let n = Int(duration * 24000)
    var data = Data()
    func word(_ x: Int, _ bytes: Int = 4) {
      for i in 0..<bytes { data.append(UInt8(truncatingIfNeeded: x >> (8 * i))) }
    }
    data.append(contentsOf: "RIFF".utf8)
    word(36 + n * 2)
    data.append(contentsOf: "WAVEfmt ".utf8)
    [16, 65537, 24000, 48000, 1_048_578].forEach { word($0) }
    data.append(contentsOf: "data".utf8)
    word(n * 2)
    var angle = 0.0
    for i in 0..<n {
      let t = Double(i) / Double(n)
      if phase == 8 {
        // "Mu-nyu": a closed hum opens up, dips at the consonant and slides away.
        let pitch = 235 + 215 * sin(.pi * pow(t, 0.8)) - 70 * exp(-pow((t - 0.36) * 13, 2))
        angle += pitch * .pi / 12000
        let open = 0.12 + 0.75 * max(0, sin(.pi * min(1, t * 1.15)))
        let voice = sin(angle) + open * (0.5 * sin(2 * angle) + 0.26 * sin(3 * angle))
        let dip = 1 - 0.5 * exp(-pow((t - 0.36) * 16, 2))
        word(Int(13500 * voice * dip * min(1, t * 18) * pow(1 - t, 1.3)), 2)
        continue
      }
      if phase == 7 {
        let base = [320.0, 440, 238][m]
        angle += base * (0.63 + 0.85 * exp(-5 * t)) * .pi / 12000
        let tap = sin(angle) + 0.32 * sin(2.03 * angle) + 0.12 * sin(3.1 * angle)
        let envelope = min(1, t * 32) * pow(1 - t, 2.4)
        word(Int(12000 * tap * envelope), 2)
        continue
      }
      if phase == 6 {
        let time = t * duration
        let sweep = sin(2 * Double.pi * time * (192 - 103 * t))
        let air = Double.random(in: -1...1) * 0.24
        word(Int(9800 * (sweep + air) * sin(Double.pi * t) * (1 - t)), 2)
        continue
      }
      if phase == 5 {
        let time = t * duration
        let a = 2 * Double.pi * time
        let bell = 12000 * sin(720 * a) * exp(-18 * time)
        let ring = 7900 * sin(1720 * a) * exp(-25 * time)
        let click = 6400 * sin(2860 * a) * exp(-88 * time)
        word(Int(bell + ring + click), 2)
        continue
      }
      if phase == 4 {
        // Several short, high-frequency fractures, followed by a softer thud.
        let time = t * duration
        var amplitude = 0.0
        for hit in [0.0, 0.012, 0.037, 0.054, 0.096, 0.134] where time >= hit {
          amplitude += exp(-(time - hit) * 155) * (1 - 4 * hit)
        }
        let noise = Double.random(in: -1...1)
        word(Int(14500 * amplitude * noise + 6400 * sin(time * 730) * exp(-time * 29)), 2)
        continue
      }
      let base = [210.0, 325, 146][m]
      let pitch = [1.6 - t, 1.2 - 0.7 * t, 0.6 + t, 0.65 + 1.3 * sin(t * 3.14)][phase]
      angle += base * (pitch + 0.09 * sin(t * Double(22 + m * 21))) * .pi / 12000
      let envelope = min(1, t * 45) * pow(1 - t, phase == 1 ? 0.35 : 2)
      let sample = sin(angle) + 0.31 * sin(angle * 2.01) + Double(m) * 0.1 * sin(angle * 3.1)
      word(Int(12500 * sample * envelope), 2)
    }
    return data
  }

  func stop() { queue.async { self.halt(); self.hush() } }

  struct Reading {
    let line: Babble
    fileprivate let clip: AVAudioPlayer?
  }

  /// Converting kana and synthesizing a whole line must not hold up drawing
  /// or the queue that plays and stops effects. Only playback uses the player after this.
  @MainActor
  static func prepareSpeech(_ beat: Beat, muted: Bool) -> Task<Reading, Never> {
    let audible = !muted && !UIAccessibility.isVoiceOverRunning
    return Task.detached(priority: .userInitiated) {
      let line = Babble(beat.text, by: beat.speaker)
      let clip = audible && !Task.isCancelled ? try? AVAudioPlayer(data: line.wave()) : nil
      clip?.prepareToPlay()
      return Reading(line: line, clip: clip)
    }
  }

  func speak(_ reading: Reading, at due: Double) {
    guard !quiet, let clip = reading.clip else { return }
    queue.async {
      self.hush()
      self.speech = clip
      let delay = due - CACurrentMediaTime()
      if delay > 0 {
        clip.play(atTime: clip.deviceCurrentTime + delay)
      } else if -delay < clip.duration {
        clip.currentTime = -delay
        clip.play()
      }
    }
  }

  func endSpeech() { queue.async { self.hush() } }

  func play(_ m: Int, _ phase: Int) { play(m, phase, cue: nil) }

  private func play(_ m: Int, _ phase: Int, cue: Cue?) {
    let audible = !quiet
    queue.async { self.perform(m, phase, cue: cue, audible: audible) }
  }

  // MARK: On the queue

  private func silence() {
    // Keep the prepared players ready for the next gesture.
    audio?.pause()
    stepAudio?.pause()
  }

  private func hush() {
    speech?.stop()
    speech = nil
  }

  private func halt() {
    silence()
    try? player?.stop(atTime: 0)
  }

  private func perform(_ m: Int, _ phase: Int, cue: Cue?, audible: Bool) {
    halt()
    if audible { sound(clip(cue == nil ? m : 0, cue?.rawValue ?? phase), pan: phase == 3 ? 0.23 : -0.14) }
    guard engine != nil else { return }
    let events = (0..<[1, 12, 4, 3][phase]).map { i -> CHHapticEvent in
      let strength = [0.36, 0.12 + Double(i) * 0.05, 0.8, 0.85 - Double(i) * 0.28][phase]
      let delay = [0.0, 0.056, 0.024, 0.085][phase]
      return CHHapticEvent(
        eventType: .hapticTransient,
        parameters: [
          .init(parameterID: .hapticIntensity, value: Float(strength)),
          .init(parameterID: .hapticSharpness, value: [0.16, 0.55, 0.29][m]),
        ], relativeTime: Double(i) * delay)
    }
    guard let pattern = try? CHHapticPattern(events: events, parameters: []) else { return }
    vibrate(pattern)
  }

  private func sound(_ clip: AVAudioPlayer?, pan: Float) {
    audio = clip
    audio?.currentTime = 0
    audio?.pan = pan
    audio?.play()
  }

  private func vibrate(_ pattern: CHHapticPattern) {
    guard let engine else { return }
    do {
      try engine.start()
      player = try engine.makePlayer(with: pattern)
      try player?.start(atTime: 0)
    } catch { player = nil }
  }
}

func tint(_ rgb: Int) -> UIColor {
  UIColor(
    red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
    blue: CGFloat(rgb & 255) / 255, alpha: 1)
}

private final class Staircase: SCNView {
  private let models = FootingLibrary()
  let fx = Feedback.shared
  var arrived: ((Int) -> Void)?
  private let cameraNode = SCNNode(), pet = SCNNode()
  private let rider = PogoRider()
  private var plan: JumpPlan { JumpPlan(step: index) }
  private var travel: Float = 0, landingOffset: Float = 0
  private var missed = false
  private let gauge = UIView(), zone = UIView(), needle = UIView()
  private let message = UILabel()
  private let prop = SCNNode()

  private func setupGauge() {
    gauge.isUserInteractionEnabled = false
    gauge.backgroundColor = tint(0x514068).withAlphaComponent(0.77)
    gauge.layer.cornerRadius = 10
    zone.backgroundColor = tint(0x56efae)
    zone.layer.cornerRadius = 7
    needle.backgroundColor = .white
    needle.layer.cornerRadius = 4
    gauge.addSubview(zone)
    gauge.addSubview(needle)
    addSubview(gauge)
    message.textAlignment = .center
    message.font = .boldSystemFont(ofSize: 17)
    message.backgroundColor = .white.withAlphaComponent(0.94)
    message.textColor = tint(0x54416a)
    message.layer.cornerRadius = 18
    message.clipsToBounds = true
    message.isHidden = true
    addSubview(message)
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    let area = bounds.inset(by: safeAreaInsets)
    let wide = area.width > area.height
    let width = min(area.width * (wide ? 0.41 : 0.68), 310)
    gauge.frame = CGRect(
      x: wide ? area.minX + 22 : area.midX - width / 2,
      y: wide ? area.maxY - 51 : bounds.height * 0.73, width: width, height: 20)
    message.frame = CGRect(x: bounds.midX - 120, y: bounds.midY - 21, width: 240, height: 42)
    updateGauge(0)
  }

  private func updateGauge(_ seconds: Double) {
    let width = max(0, gauge.bounds.width - 8)
    func x(_ distance: Float) -> CGFloat {
      4 + width * CGFloat(min(1, max(0, (distance - JumpPlan.minimum) / JumpPlan.range)))
    }
    let low = x(plan.gap - plan.radius)
    zone.frame = CGRect(x: low, y: 3, width: x(plan.gap + plan.radius) - low, height: 14)
    needle.frame = CGRect(x: x(JumpPlan.distance(seconds)) - 4, y: -4, width: 8, height: 28)
    gauge.isHidden = jump != nil
  }
  private var steps = [Int: SCNNode]()
  private var link: CADisplayLink?
  private var index = 0, material = 0, phase = 0
  private var start: Double?, jump: Double?, landed = -10.0
  private var depth: Float = 0
  private let palettes = [
    [0xff88aa, 0xffd079, 0x72dfcf, 0xb498ff, 0x85ceff],
    [0xffab72, 0xff7892, 0xffdd95, 0xb67961],
    [0x45cdff, 0xf287ec, 0x68fadb],
    [0x9defff, 0xfafaff, 0x82bfff],
    [0x8aea70, 0x28dbbf, 0xf3eb61],
    [0xff878d, 0xffcf76, 0xfaff99, 0x73e9ae, 0x83cdff, 0xcb95ff],
    [0x8b68ff, 0xf575ce, 0x66dfff],
  ]

  @discardableResult
  private func ball(_ parent: SCNNode, _ color: Int, _ p: SCNVector3, _ size: SCNVector3) -> SCNNode
  {
    let shape = SCNSphere(radius: 1)
    shape.segmentCount = 28
    shape.firstMaterial?.diffuse.contents = tint(color)
    shape.firstMaterial?.specular.contents = UIColor(white: 0.25, alpha: 1)
    let node = SCNNode(geometry: shape)
    node.position = p
    node.scale = size
    parent.addChildNode(node)
    return node
  }

  func setup(_ initial: Int) {
    index = initial
    setupGauge()
    backgroundColor = .clear
    antialiasingMode = .multisampling4X
    scene = SCNScene()
    if let scene { Bakery.light(scene) }
    guard let root = scene?.rootNode else { return }
    cameraNode.camera = SCNCamera()
    cameraNode.camera?.fieldOfView = 54
    root.addChildNode(cameraNode)
    pointOfView = cameraNode
    for ambient in [true, false] {
      let n = SCNNode()
      n.light = SCNLight()
      n.light?.type = ambient ? .ambient : .directional
      n.light?.intensity = ambient ? 630 : 840
      n.light?.color = ambient ? tint(0xffefff) : UIColor.white
      n.position = SCNVector3(-4, 8, 5)
      n.look(at: SCNVector3Zero)
      root.addChildNode(n)
    }
    root.addChildNode(prop)
    root.addChildNode(pet)
    pet.addChildNode(rider.node)
    rider.node.simdScale = .init(repeating: 0.78)
    pet.eulerAngles.y = 0.38
    for i in 0..<22 {
      let x: Float = (i % 2 == 0 ? -1 : 1) * (2.6 + Float(i % 5) * 0.66)
      let n = ball(
        cameraNode, 0xffffff, SCNVector3(x, Float(i % 11) - 5, -11), SCNVector3(0.21, 0.21, 0.21))
      n.opacity = 0.45
      if i % 3 == 0 {
        n.scale = SCNVector3(1, 0.64, 0.72)
        for side: Float in [-1, 1] {
          ball(n, 0xffffff, SCNVector3(side * 0.94, -0.32, 0), SCNVector3(0.73, 0.67, 0.8))
        }
      }
    }
    rebuild()
    drawFrame()
    NotificationCenter.default.addObserver(
      self, selector: #selector(cancel), name: UIApplication.willResignActiveNotification,
      object: nil)
  }

  private enum Platform { case cushion, pudding, foam, wax }
  private func platform(_ i: Int) -> Platform {
    let pattern: [Platform] = [.cushion, .wax, .pudding, .foam, .cushion, .pudding, .wax, .foam]
    if i / 30 % 7 == 1 && i % 2 == 0 { return .pudding }
    if i / 30 % 7 == 3 && i % 2 == 0 { return .foam }
    return pattern[(i + i / 30) % pattern.count]
  }

  private func style(_ i: Int) -> Footing {
    let palette = palettes[i / 30 % 7]
    let color = palette[i % palette.count]
    switch platform(i) {
    case .wax: return .wax
    case .foam: return .foam
    case .pudding: return .pudding
    case .cushion:
      switch kind(i) {
      case 1: return .jelly(color)
      case 2: return .slime(color)
      default: return .macaron(color)
      }
    }
  }

  private func burst() {
    let wax = platform(index) == .wax
    guard wax || platform(index) == .foam else { return }
    for j in 0..<18 {
      let a = Float(j) * 2 * .pi / 18
      let chip: SCNNode
      if wax {
        chip = SCNNode(
          geometry: SCNBox(width: 0.23, height: 0.07, length: 0.32, chamferRadius: 0.02))
        chip.geometry?.firstMaterial?.diffuse.contents = tint(j % 2 == 0 ? 0xffeaac : 0xfffaf2)
        scene?.rootNode.addChildNode(chip)
      } else {
        guard let root = scene?.rootNode else { return }
        chip = ball(root, 0xacf4ff, SCNVector3Zero, SCNVector3(0.13, 0.13, 0.13))
        chip.opacity = 0.8
      }
      let speed = Float(2 + j % 5) * 0.44
      chip.runAction(
        .sequence([
          .customAction(duration: 0.65) { n, elapsed in
            let t = Float(elapsed)
            let r = 0.52 + speed * t
            n.position = SCNVector3(
              r * sin(a), 0.12 + (speed + 2) * t - (wax ? 9 : 1) * t * t, r * cos(a))
            n.eulerAngles = SCNVector3(t * 9, a, t * 13)
            n.opacity = CGFloat(max(0, 1 - t * t * 2.4))
          }, .removeFromParentNode(),
        ]))
    }
  }

  private func kind(_ i: Int) -> Int {
    if platform(i) == .pudding { return 1 }
    if platform(i) == .foam || platform(i) == .wax { return 0 }
    return [i % 3, 0, 1, 1, 2, i % 3, i % 3][i / 30 % 7]
  }

  private func rebuild() {
    prop.childNodes.forEach { $0.removeFromParentNode() }
    prop.isHidden = true
    if (index + 1) % 10 == 0 { makeSurprise() }
    steps.values.forEach { $0.removeFromParentNode() }
    steps.removeAll()
    material = kind(index)
    for k in -2...8 where index + k >= 0 {
      let i = index + k
      let node = models.model(style(i), occupied: k == 0, cracked: k <= 0)
      node.position = SCNVector3(0, Float(k) * 0.68 - 0.56, -plan.offset(k))
      scene?.rootNode.addChildNode(node)
      steps[k] = node
    }
  }

  private var surprise: Int { (index / 10) % 6 }

  private func makeSurprise() {
    switch surprise {
    case 0:
      let pudding = ball(prop, 0xffbf36, SCNVector3(0, -0.16, 0), SCNVector3(1.22, 0.89, 0.92))
      pudding.opacity = 0.85
      ball(prop, 0xbd5428, SCNVector3(0, 0.62, 0), SCNVector3(0.68, 0.13, 0.55))
    case 1:
      for side: Float in [-1, 1] {
        ball(prop, 0xba92ff, SCNVector3(side * 1.25, 1, -1), SCNVector3(1, 1.25, 0.41))
      }
    case 2:
      ball(prop, 0xff85a9, SCNVector3Zero, SCNVector3(1.1, 0.68, 0.79))
      for i in -1...1 {
        ball(
          prop, 0xffafc8, SCNVector3(Float(i) * 0.66, 0.68 - abs(Float(i)) * 0.13, 0.29),
          SCNVector3(0.34, 0.42, 0.4))
      }
    case 3:
      let slide = ball(prop, 0x4de7a5, SCNVector3(0, 1.15, -1), SCNVector3(1, 0.19, 1.43))
      slide.eulerAngles.x = -0.48
    case 4:
      for j in 0..<6 {
        for i in -3...3 {
          let bubble = ball(
            prop, 0xa7eaff, SCNVector3(Float(i) * 0.39, 0.14 + Float(j) * 0.13, -Float(j) * 0.38),
            SCNVector3(0.2, 0.19, 0.2))
          bubble.opacity = 0.76
        }
      }
    default:
      ball(prop, 0x42d6ff, SCNVector3Zero, SCNVector3(1.51, 0.33, 0.86)).opacity = 0.8
    }
  }

  private func animateSurprise(_ t: Float, progress p: Float) {
    let pulse = sin(t * .pi)
    prop.isHidden = false
    prop.opacity = CGFloat(max(0, min(1, pulse * 4)))
    prop.position = SCNVector3Zero
    prop.scale = SCNVector3(1, 1, 1)
    let push = max(0, 1 - abs(t - 0.26) * 4)
    switch surprise {
    case 0:
      pet.position.y -= 0.96 * push
      prop.scale.y = 1 - 0.4 * push
    case 1:
      pet.scale.x *= 1 - 0.72 * pow(pulse, 6)
      pet.scale.y *= 1 + 0.38 * pulse
    case 2:
      prop.position.y = 3.7 - 2.68 * push
      pet.scale.y *= 1 - 0.78 * push
      pet.scale.x *= 1 + 0.56 * push
    case 3:
      pet.position.y = min(1, t * 3.03) * (1.88 - 1.2 * p)
      pet.eulerAngles.x = -0.45 * pulse
    case 4:
      pet.eulerAngles.x = -2 * .pi * t
      pet.position.y += 0.59 * (1 - cos(t * 2 * .pi))
      for (i, bubble) in prop.childNodes.enumerated() where abs(i % 7 - 3) <= 1 {
        bubble.scale.y = t > Float(i / 7) / 6 ? 0.018 : 0.19
      }
      let pop = Int(t * 6)
      if pop != phase {
        fx.play(1, 0)
        phase = pop
      }
    default:
      prop.scale.y = 1 + 0.48 * sin(t * 28) * (1 - t)
    }
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    link?.invalidate()
    if window != nil {
      link = CADisplayLink(target: self, selector: #selector(drawFrame))
      link?.add(to: .main, forMode: .common)
    } else {
      cancel()
    }
  }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    guard jump == nil, start == nil else { return }
    start = CACurrentMediaTime()
    phase = 0
    fx.play(material, 0)
  }
  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    guard let began = start else { return }
    let now = CACurrentMediaTime()
    travel = JumpPlan.distance(now - began)
    missed = !plan.hits(travel)
    start = nil
    jump = now
    depth = max(depth, 0.24)
    fx.play(material, 3)
  }
  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { cancel() }
  @objc private func cancel() {
    // Settle a jump already in the air, so leaving the app mid-flight can
    // neither save a missed jump nor lose a good one.
    if jump != nil {
      if missed {
        index = 0
        landingOffset = 0
      } else {
        landingOffset = plan.gap - travel
        index += 1
      }
      landed = CACurrentMediaTime()
      self.jump = nil
      rebuild()
      arrived?(index)
    }
    start = nil
    jump = nil
    depth = 0
    missed = false
    message.isHidden = true
    fx.stop()
    drawFrame()
  }

  /// Jumps at least this long are made with a somersault.
  static let flipDistance: Float = 4.0

  @objc private func drawFrame() {
    let now = CACurrentMediaTime()
    let special = (index + 1) % 10 == 0 && !missed
    let duration = special ? 1.45 : 0.37 + Double(travel) * 0.056
    updateGauge(now - (start ?? now))
    if let jump, now - jump >= duration {
      if missed {
        let fall = Float(now - jump - duration)
        message.text = travel < plan.gap ? "届かなかった！  もう一度" : "飛びすぎた！  もう一度"
        message.isHidden = false
        pet.position = SCNVector3(0, 0.68 - 5 * fall - 15 * fall * fall, -travel)
        pet.eulerAngles.x = -fall * 5
        if fall < 0.86 { return }
        index = 0
        missed = false
        message.isHidden = true
        landingOffset = 0
      } else {
        landingOffset = plan.gap - travel
        index += 1
      }
      self.jump = nil
      landed = now
      rebuild()
      arrived?(index)
      burst()
      if platform(index) == .wax { fx.crack() } else {
        fx.land(Feedback.Landing(style(index)), strength: 0.55 + travel * 0.1)
      }
    }
    let t = Float((now - (jump ?? now)) / duration)
    let delayed = special && [0, 2, 3, 5].contains(surprise)
    let u = delayed ? max(0, (t - 0.33) / 0.67) : t
    let p = u * u * (3 - 2 * u)
    let arc = 4 * u * (1 - u)
    let age = Float(now - landed)
    var press: Float
    if let start {
      let held = Float(now - start)
      let next = held > 0.82 ? 2 : held > 0.09 ? 1 : 0
      if next != phase {
        phase = next
        fx.play(material, next)
      }
      depth = 0.16 + 0.84 * min(1, held / 0.82)
      press = depth
    } else if jump != nil {
      press = depth * exp(-t * [3, 5, 6][material])
      if material == 1 { press *= cos(t * 19) }
    } else {
      press = 0.48 * exp(-age * [5, 4, 7][material]) * cos(age * [0, 25, 9][material])
    }
    let squash = jump == nil ? press : depth * max(0, 1 - t * 8)
    let flips = !special && jump != nil && travel >= Self.flipDistance
    let rise: Float =
      special ? [1.65, 0.44, 1.3, 0, 0.18, 2.5][surprise] : 0.62 + travel * 0.15 + (flips ? 0.35 : 0)
    let flight = travel * p
    let cameraTravel = (missed ? travel : plan.gap) * p
    let height: Float = 0.68 * p + arc * rise - squash * 0.62
    rider.pose(
      compression: squash - arc * 0.15, speed: (1 - 2 * u) * arc * 10,
      time: Float(now.truncatingRemainder(dividingBy: 370)))
    let stretch = 1 - squash * 0.22 + arc * 0.08
    pet.scale = SCNVector3(
      1 / sqrt(stretch),
      stretch * (1 + 0.024 * sin(Float(now.truncatingRemainder(dividingBy: 100)) * 3)),
      1 / sqrt(stretch))
    pet.position = SCNVector3(0, height, -flight + landingOffset * exp(-age * 15))
    pet.eulerAngles = SCNVector3(0, 0.38, 0)
    if flips {
      // One forward somersault around the belly, finished just before touchdown.
      let s = min(1, u / 0.85)
      let angle = -2 * Float.pi * s * s * (3 - 2 * s)
      let turn = simd_quatf(angle: angle, axis: .init(1, 0, 0))
      pet.simdOrientation = turn * pet.simdOrientation
      let belly = SIMD3<Float>(0, 0.55, 0)
      pet.simdPosition += belly - turn.act(belly)
    }
    prop.isHidden = true
    if special && jump != nil {
      animateSurprise(t, progress: p)
      if [1, 3, 4].contains(surprise) { prop.scale.z = travel / 2.06 }
    }
    if let step = steps[0] {
      models.deform(step, pressure: press, shadow: 1 - p)
    }
    let d = max(1, Float(bounds.height / max(bounds.width, 1)) / 2.17)
    let target = SCNVector3(0, 1.05 + 0.68 * p, -0.65 - cameraTravel)
    cameraNode.position = SCNVector3(2.55 * d, target.y + 4.48 * d, target.z + 7.45 * d)
    cameraNode.look(at: target)
  }
}
