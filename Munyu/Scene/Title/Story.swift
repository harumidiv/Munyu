import SceneKit

/// One picture of the story: where the camera looks, and who says what.
struct Beat {
  enum Speaker: String { case none = "", king = "カチコチ王", munyu = "むにゅ" }
  enum Shot {
    /// The castle garden.
    case castle, spire, throne, garden, hero, duo
    case painting(Stage.ID)
    /// Places every course has.
    case finish, target, chief
  }
  enum Cue { case none, kingLands, theft, hop, squeeze, homecoming }

  let shot: Shot
  var speaker = Speaker.none
  let text: String
  var cue = Cue.none
  /// How much colour is left in the world, from 0 to 1.
  var colour: CGFloat = 1
}

struct Tale {
  let id: String
  let beats: [Beat]
}

/// Why the rider sets out. Each tale is told once, at the moment it explains.
enum Story {
  static let opening = Tale(
    id: "opening",
    beats: [
      .init(shot: .castle, text: "ここは むにゅ王国。\n地面も お城も、みんな やわらか。"),
      .init(shot: .spire, text: "やわらかさの ひみつは、\nお城に実る \(BerryBook.limit)個の「むにゅの実」。"),
      .init(
        shot: .throne, speaker: .king, text: "ふにゃふにゃなんて 大きらいだ！\n世界じゅう カチコチにしてやる！",
        cue: .kingLands),
      .init(shot: .garden, text: "王は むにゅの実を ぜんぶ うばい、\n5つの絵の世界に かくしてしまった。", cue: .theft, colour: 0.75),
      .init(shot: .castle, text: "やわらかさを なくした 王国は、\n色まで うすれて かたまりはじめた…。", colour: 0.12),
      .init(
        shot: .hero, speaker: .munyu, text: "だいじょうぶ！\nむにゅの実は、わたしが とりもどす！", cue: .hop, colour: 0.4),
      .init(
        shot: .painting(.island), text: "まずは「しずくの島」へ。\n額縁に 飛び込もう！", colour: 0.55),
    ])

  static let ending = Tale(
    id: "ending",
    beats: [
      .init(shot: .duo, speaker: .king, text: "…ほんとうは、うらやましかったんだ。\nおれは 生まれたときから カチコチで…。"),
      .init(shot: .duo, speaker: .munyu, text: "じゃあ、いっしょに\nむにゅって してみよう！", cue: .hop),
      .init(shot: .duo, speaker: .king, text: "む……むにゅ……？\n……わるくない、な。", cue: .squeeze),
      .init(shot: .castle, text: "こうして カチコチ王は、\nむにゅ王国の なかまに なりました。"),
    ])

  static let homecoming = Tale(
    // Players who brought home all 15 berries before the chiefs came hear it again at 20.
    id: "homecoming\(BerryBook.limit)",
    beats: [
      .init(shot: .spire, text: "\(BerryBook.limit)個の むにゅの実が、\nぜんぶ お城に かえってきた！", cue: .homecoming),
      .init(shot: .castle, text: "王国は もとどおり、\nどこまでも やわらか。"),
      .init(shot: .hero, speaker: .munyu, text: "ありがとう！\nまた いっしょに あそぼうね。", cue: .hop),
    ])

  /// What went wrong in each course, and what will put it right.
  static func arrival(_ id: Stage.ID) -> Tale? {
    var beats: [Beat]
    let warning: String
    switch id {
    case .hub: return nil
    case .island:
      warning = "花畑の 赤い印に 急降下するよ！"
      beats = [
        .init(shot: .finish, text: "やわらかい風を おくる 風車。\nカチコチ王が 鍵をかけて、止めてしまった。"),
        .init(shot: .target, text: "金のしずくを 5つ集めると、\n風車の前に 王が あらわれる！"),
      ]
    case .jelly:
      warning = "ハサミを上げたら 着地の波に注意！"
      beats = [
        .init(shot: .finish, text: "滝のゼリーが かたまりかけて、\nむにゅの実が てっぺんに とじこめられた。"),
        .init(shot: .target, text: "ピンクの輪に 5回着地して、\n滝の ぷるぷるを 目ざめさせよう！"),
      ]
    case .ice:
      warning = "雪原をすべって 一直線に体当たり！"
      beats = [
        .init(shot: .finish, text: "ふわふわの 雪山は、\n王のせいで カチコチの 氷の坂に。"),
        .init(shot: .target, text: "旗の間を 5か所 すべりぬけて、\nふもとの むにゅの実を とかしだそう！"),
      ]
    case .chocolate:
      warning = "頭の炎が 消えたら チャンス！"
      beats = [
        .init(shot: .finish, text: "王は 火口に ふたをして、\nむにゅの実を とじこめた。"),
        .init(shot: .target, text: "外まわりの 5つの封印を 踏み割れば、\n火口の ふたが ひらく！"),
      ]
    case .night:
      warning = "真ん中の星に 舞い降りてくるよ！"
      beats = [
        .init(shot: .finish, text: "星空に うかぶ 天空城。\nカチコチ王の、さいごの かくれ家。"),
        .init(
          shot: .finish, speaker: .king, text: "よく来たな、ふにゃふにゃウサギ！\n月のしずく 5つが あつまるものか！"),
      ]
    }
    if let chief = Stage.named(id).chief {
      beats.append(.init(shot: .chief, text: "むにゅの実を守る「\(chief.name)」。\n\(warning)"))
    }
    return Tale(id: "arrival.\(id.rawValue)", beats: beats)
  }

  /// Told when the rider first meets the king of a course.
  static func duel(_ id: Stage.ID) -> Tale? {
    switch id {
    case .island:
      return Tale(
        id: "duel.island",
        beats: [.init(shot: .throne, speaker: .king, text: "この風車は もう回らん！\nおまえも カチコチに なれ！", cue: .kingLands)])
    case .night:
      return Tale(
        id: "duel.night",
        beats: [
          .init(
            shot: .throne, speaker: .king, text: "なぜだ…踏まれても 落ちても、\nなぜ やわらかく 立ちあがる！", cue: .kingLands),
          .init(shot: .hero, speaker: .munyu, text: "やわらかいから、\n何度でも はねかえれるんだよ！"),
        ])
    default: return nil
    }
  }

  /// Shown with the result of a course.
  static func aftermath(_ id: Stage.ID) -> String {
    switch id {
    case .hub: return ""
    case .island: return "風車がまわり、やわらかい風がもどった！ でも王は星空へ逃げていった…"
    case .jelly: return "滝がぷるぷる流れはじめた！"
    case .ice: return "雪山に、ふわふわの雪がもどってきた！"
    case .chocolate: return "火口がひらいて、チョコがとろとろに！"
    case .night: return "カチコチ王をこらしめた！ お城の広場へもどろう"
    }
  }

  /// The next thing to do, for anyone who has lost the thread.
  static func errand(in store: UserDefaults = SaveFile.current.store) -> String {
    let total = BerryBook.total(in: store)
    if total == BerryBook.limit { return "むにゅの実がぜんぶそろった！ 好きなコースで遊ぼう" }
    if let next = Stage.courses.sorted(by: { $0.price < $1.price }).first(where: { $0.price > total }) {
      return "むにゅの実をとりもどそう！ あと\(next.price - total)つで「\(next.name)」が開くよ"
    }
    if !BerryBook.has(.goal, .night, in: store) { return "「\(Stage.night.name)」で、カチコチ王と決着をつけよう！" }
    return "のこりのむにゅの実は、あと\(BerryBook.limit - total)つ！"
  }

  /// The colour that has returned to the castle garden.
  static func colour(in store: UserDefaults = SaveFile.current.store) -> CGFloat {
    0.55 + 0.45 * CGFloat(BerryBook.total(in: store)) / CGFloat(BerryBook.limit)
  }

  // MARK: What has been told

  static func heard(_ tale: Tale, in store: UserDefaults = SaveFile.current.store) -> Bool {
    store.bool(forKey: "story.\(tale.id)")
  }
  static func finish(_ tale: Tale, in store: UserDefaults = SaveFile.current.store) {
    store.set(true, forKey: "story.\(tale.id)")
  }

  /// The tale to tell on entering a place, if any is due.
  static func due(at id: Stage.ID, in store: UserDefaults = SaveFile.current.store) -> Tale? {
    if id == .hub {
      if !heard(opening, in: store) { return opening }
      if BerryBook.has(.goal, .night, in: store), !heard(ending, in: store) { return ending }
      if BerryBook.total(in: store) == BerryBook.limit, !heard(homecoming, in: store) {
        return homecoming
      }
      return nil
    }
    // A run from before the story begins with the opening, back at the castle.
    guard heard(opening, in: store), let tale = arrival(id), !heard(tale, in: store) else {
      return nil
    }
    return tale
  }
}

/// The caption under a picture of the story. A tap anywhere turns the page.
final class StoryPanel: UIView {
  var advance: (() -> Void)?
  var skip: (() -> Void)?
  private let card = UIView(), name = UILabel(), words = UILabel(), mark = UILabel()
  private let leave = UIButton(type: .system)
  private let bars = [UIView(), UIView()]
  private var line: Babble?
  private var reading: Task<Void, Never>?
  private var text = ""
  private(set) var shown = 0
  private var began = 0.0
  /// The card slides in before anyone speaks.
  private static let pause = 0.3
  var finished: Bool { shown >= text.count }

  override init(frame: CGRect) {
    super.init(frame: frame)
    let ink = tint(0x413551)
    for bar in bars {
      bar.backgroundColor = tint(0x221c38)
      bar.isUserInteractionEnabled = false
      addSubview(bar)
    }
    card.backgroundColor = UIColor(white: 1, alpha: 0.95)
    card.layer.cornerRadius = 24
    card.isUserInteractionEnabled = false
    addSubview(card)
    words.numberOfLines = 2
    words.textAlignment = .center
    words.textColor = ink
    words.font = .systemFont(ofSize: 19, weight: .bold)
    words.adjustsFontSizeToFitWidth = true
    words.minimumScaleFactor = 0.6
    card.addSubview(words)
    name.textAlignment = .center
    name.textColor = .white
    name.font = .systemFont(ofSize: 14, weight: .heavy)
    name.layer.cornerRadius = 14
    name.layer.masksToBounds = true
    card.addSubview(name)
    mark.text = "▼"
    mark.textColor = tint(0xf56d95)
    mark.font = .systemFont(ofSize: 13)
    card.addSubview(mark)
    leave.setTitle("スキップ", for: .normal)
    leave.titleLabel?.font = .boldSystemFont(ofSize: 14)
    leave.tintColor = ink
    leave.backgroundColor = UIColor(white: 1, alpha: 0.88)
    leave.layer.cornerRadius = 17
    leave.addAction(UIAction { [weak self] _ in self?.skip?() }, for: .touchUpInside)
    addSubview(leave)
    addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    card.isAccessibilityElement = true
    card.accessibilityTraits = .button
    card.accessibilityHint = "タップで次へ"
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  @objc private func tapped() { advance?() }
  override func accessibilityActivate() -> Bool {
    advance?()
    return true
  }

  func show(_ beat: Beat, prepared: Task<Feedback.Reading, Never>, feedback: Feedback) {
    stopReading()
    feedback.endSpeech()
    text = beat.text
    write(UIAccessibility.isVoiceOverRunning ? text.count : 0)
    if !finished {
      let earliest = CACurrentMediaTime() + Self.pause
      reading = Task { [weak self] in
        let voice = await prepared.value
        guard let self, !Task.isCancelled else { return }
        // A cold audio device can take longer than the card animation.
        // Start both clocks together, even in that case.
        self.line = voice.line
        self.began = max(earliest, CACurrentMediaTime())
        if self.window != nil, UIApplication.shared.applicationState == .active {
          feedback.speak(voice, at: self.began)
        }
      }
    }
    name.text = beat.speaker.rawValue
    name.isHidden = beat.speaker == .none
    name.backgroundColor = tint(beat.speaker == .king ? 0x604484 : 0xee5f86)
    card.accessibilityLabel =
      [beat.speaker.rawValue, beat.text].filter { !$0.isEmpty }.joined(separator: "、")
    card.alpha = 0
    card.transform = CGAffineTransform(translationX: 0, y: 12)
    UIView.animate(withDuration: 0.28, delay: 0.12, options: .allowUserInteraction) {
      self.card.alpha = 1
      self.card.transform = .identity
    }
    mark.layer.removeAllAnimations()
    mark.transform = .identity
    UIView.animate(
      withDuration: 0.5, delay: 0.6, options: [.repeat, .autoreverse, .allowUserInteraction]
    ) { self.mark.transform = CGAffineTransform(translationX: 0, y: 4) }
    setNeedsLayout()
    UIAccessibility.post(notification: .screenChanged, argument: card)
  }

  /// Writes the caption in step with the voice, by the clock rather than by
  /// frames, as a slow frame does not slow the sound.
  func follow() {
    guard !finished, let line else { return }
    let time = CACurrentMediaTime() - began
    let count = line.spoken(at: time)
    if count > shown { write(count) }
  }

  func stopReading() {
    reading?.cancel()
    reading = nil
    line = nil
  }

  func finish() {
    stopReading()
    write(text.count)
  }

  private func write(_ count: Int) {
    shown = count
    mark.isHidden = !finished
    // Letters still to come take up their place, so the lines never shift.
    let caption = NSMutableAttributedString(string: text)
    let rest = String(text.dropFirst(count)).utf16.count
    caption.addAttribute(
      .foregroundColor, value: UIColor.clear,
      range: NSRange(location: caption.length - rest, length: rest))
    words.attributedText = caption
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    let area = bounds.inset(by: safeAreaInsets)
    let bar = min(26, bounds.height * 0.06)
    bars[0].frame = CGRect(x: 0, y: 0, width: bounds.width, height: bar)
    bars[1].frame = CGRect(x: 0, y: bounds.height - bar, width: bounds.width, height: bar)
    let width = min(560, area.width - 32)
    let place = CGRect(
      x: area.midX - width / 2, y: min(area.maxY, bounds.height - bar) - 98, width: width, height: 86)
    card.bounds.size = place.size
    card.center = CGPoint(x: place.midX, y: place.midY)
    words.frame = CGRect(x: 26, y: 10, width: width - 52, height: 66)
    name.frame = CGRect(x: 24, y: -15, width: 104, height: 28)
    let resting = mark.transform
    mark.transform = .identity
    mark.frame = CGRect(x: width - 32, y: 62, width: 16, height: 16)
    mark.transform = resting
    leave.frame = CGRect(x: area.maxX - 104, y: max(area.minY, bar) + 8, width: 92, height: 34)
  }
}
