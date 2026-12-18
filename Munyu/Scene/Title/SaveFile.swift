import SwiftUI

/// One of three separate adventures. Settings such as the sound are shared.
struct SaveFile: Identifiable, Equatable {
  let id: Int
  let store: UserDefaults

  // The first file keeps the place it had when it was the only one.
  static let all = [
    SaveFile(id: 1, store: .standard),
    SaveFile(id: 2, store: UserDefaults(suiteName: "harumidiv.Munyu.save2")!),
    SaveFile(id: 3, store: UserDefaults(suiteName: "harumidiv.Munyu.save3")!),
  ]
  /// The file being played. It only changes while no course is on screen.
  static var current = all[0]

  static func == (a: SaveFile, b: SaveFile) -> Bool { a.id == b.id }

  private static func belongs(_ key: String) -> Bool {
    key == "stage" || key == "savedAt" || key.hasPrefix("stars.") || key.hasPrefix("story.")
      || Stage.ID.allCases.contains { id in
        ["Dew", "Lives", "Guards", "King", "Chief", "Carried"].contains { key == id.rawValue + $0 }
      }
  }
  private var keys: [String] { store.dictionaryRepresentation().keys.filter(Self.belongs) }

  var isEmpty: Bool { keys.isEmpty }
  var savedAt: Date? { store.object(forKey: "savedAt") as? Date }

  func stamp() { store.set(Date(), forKey: "savedAt") }
  func enter(_ stage: Stage.ID) { store.set(stage.rawValue, forKey: "stage") }
  /// Forgets the adventure but leaves the settings alone.
  func erase() { keys.forEach(store.removeObject) }
}

/// A view has a `tint` method of its own, which hides the global one.
private func paint(_ rgb: Int) -> UIColor { tint(rgb) }

/// The same picture as the launch screen, so one turns into the other unnoticed.
struct LaunchPicture: View {
  var body: some View {
    GeometryReader { geo in
      Image("LaunchArt").resizable().scaledToFill()
        .frame(width: geo.size.width, height: geo.size.height).clipped()
    }
    .ignoresSafeArea().accessibilityHidden(true)
  }
}

/// The first screen: pick up an adventure or begin a new one.
struct SaveSelect: View {
  let play: (SaveFile) -> Void
  let stairs: () -> Void
  @State private var doomed: SaveFile?
  /// Redraws the cards after a file is erased.
  @State private var edits = 0
  private let ink = Color(paint(0x413551))

  var body: some View {
    GeometryReader { geo in
      VStack(spacing: 0) {
        HStack {
          Text("どのデータで遊ぶ？").font(.system(size: 20, weight: .heavy, design: .rounded))
            .padding(.horizontal, 20).padding(.vertical, 10)
            .background(.white.opacity(0.9), in: Capsule())
            .accessibilityAddTraits(.isHeader)
          Spacer()
          Button(action: stairs) {
            Label("階段で遊ぶ", systemImage: "stairs").font(.system(size: 15, weight: .bold))
              .padding(.horizontal, 16).frame(minHeight: 44)
              .background(.white.opacity(0.9), in: Capsule())
          }
        }
        Spacer(minLength: 8)
        HStack(spacing: 14) {
          ForEach(SaveFile.all) { card($0) }
        }
        .id(edits)
        .frame(maxWidth: 900)
        .frame(height: min(250, geo.size.height * 0.46))
        .padding(.bottom, geo.size.height > 600 ? 100 : 0)
      }
      .padding(14)
      .frame(width: geo.size.width, height: geo.size.height)
    }
    .foregroundStyle(ink)
    .background {
      // Raised a little, so the rider looks out over the cards.
      LaunchPicture().visualEffect { picture, geo in
        picture.scaleEffect(1.2).offset(y: -0.1 * geo.size.height)
      }
    }
    .alert(
      "データ\(doomed?.id ?? 0)を消しますか？", isPresented: .init(get: { doomed != nil }, set: { if !$0 { doomed = nil } }),
      presenting: doomed
    ) { file in
      Button("消す", role: .destructive) {
        file.erase()
        edits += 1
      }
      Button("やめる", role: .cancel) {}
    } message: { _ in
      Text("集めたむにゅの実とおはなしの記録が消えます。元には戻せません。")
    }
  }

  private func card(_ file: SaveFile) -> some View {
    let empty = file.isEmpty
    return Button {
      play(file)
    } label: {
      VStack(spacing: 6) {
        Text("データ\(file.id)").font(.system(size: 14, weight: .heavy)).foregroundStyle(.white)
          .padding(.horizontal, 14).padding(.vertical, 4)
          .background(Color(paint(empty ? 0x8d82a0 : 0xd93f6e)), in: Capsule())
        Spacer(minLength: 0)
        if empty {
          Image(systemName: "plus.circle.fill").font(.system(size: 36))
            .foregroundStyle(Color(paint(0xf56d95)))
          Text("はじめから").font(.system(size: 18, weight: .heavy))
        } else {
          // Opening an old run may count its windmill, so it comes before the total.
          let place = Stage.named(BerryBook.opening(in: file.store)).name
          Text("🍓 \(BerryBook.total(in: file.store)) / \(BerryBook.limit)")
            .font(.system(size: 26, weight: .heavy, design: .rounded))
          Text(place).font(.system(size: 15, weight: .bold))
          if let date = file.savedAt {
            Text(date.formatted(.dateTime.month().day().hour().minute().locale(Locale(identifier: "ja_JP"))))
              .font(.system(size: 12, weight: .semibold)).opacity(0.8)
          }
        }
        Spacer(minLength: 0)
      }
      .lineLimit(1).minimumScaleFactor(0.6)
      .padding(12)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(.white.opacity(0.93), in: RoundedRectangle(cornerRadius: 26))
      .contentShape(RoundedRectangle(cornerRadius: 26))
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("save\(file.id)")
    .overlay(alignment: .topTrailing) {
      if !empty {
        Button {
          doomed = file
        } label: {
          Image(systemName: "trash").font(.system(size: 15, weight: .semibold))
            .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("データ\(file.id)を消す")
      }
    }
  }
}
