//
//  AdManager.swift
//  Munyu
//
//  AdMob の広告をまとめて受け持つ。
//  - アプリ起動広告：起動した時に1回、セーブデータの選択画面の前に出す
//  - リワード広告：やられた時の「復活」
//  起動時に EU 向けの同意確認（UMP）→ トラッキング許可（ATT）→ SDK の初期化 → 広告の読み込み の順で準備する。
//

import AppTrackingTransparency
import Combine
import GoogleMobileAds
import SwiftUI
import UIKit
import UserMessagingPlatform

/// 広告ユニットID。開発中は Google のテスト用広告を使う（自分の広告を表示・タップすると規約違反になるため）
enum AdUnit {
    #if DEBUG
    static let appOpen = "ca-app-pub-3940256099942544/5575463023"
    static let rewarded = "ca-app-pub-3940256099942544/1712485313"
    #else
    static let appOpen = "ca-app-pub-8522231452310619/6600694520"
    static let rewarded = "ca-app-pub-8522231452310619/8331109011"
    #endif
}

// MARK: - 起動時の準備

final class AdsBootstrap {
    static let shared = AdsBootstrap()

    /// 同意確認から SDK 起動までの途中
    private var isStarting = false
    private(set) var isReady = false
    private var readyHandlers: [() -> Void] = []

    /// 起動後、画面が出てから呼ぶ。通信できずに失敗していたら、次に呼んだときにやり直す
    func start() {
        guard !isReady, !isStarting else { return }
        isStarting = true
        // EU などで必要な同意確認。AdMob の管理画面でメッセージを作っていなければ何も表示されない
        ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters()) { [weak self] error in
            if let error { print("Consent info error: \(error.localizedDescription)") }
            DispatchQueue.main.async {
                ConsentForm.loadAndPresentIfRequired(from: topViewController()) { formError in
                    if let formError { print("Consent form error: \(formError.localizedDescription)") }
                    self?.requestTracking()
                }
            }
        }
    }

    /// SDK の準備ができたら呼ぶ（もうできていればすぐ呼ぶ）
    func whenReady(_ handler: @escaping () -> Void) {
        if isReady { handler() } else { readyHandlers.append(handler) }
    }

    private func requestTracking() {
        ATTrackingManager.requestTrackingAuthorization { [weak self] _ in
            DispatchQueue.main.async { self?.startSDK() }
        }
    }

    private func startSDK() {
        guard ConsentInformation.shared.canRequestAds else {
            print("Ads: consent not obtained")
            isStarting = false
            return
        }
        MobileAds.shared.start { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isStarting = false
                self.isReady = true
                self.readyHandlers.forEach { $0() }
                self.readyHandlers.removeAll()
            }
        }
    }
}

// MARK: - アプリ起動広告

/// 起動画面の絵を出したまま広告を待ち、閉じたら finished になる。
/// 操作の途中に割り込まないよう、間に合わなかった広告は出さない
final class AppOpenAdManager: NSObject, ObservableObject, FullScreenContentDelegate {
    static let shared = AppOpenAdManager()

    @Published private(set) var finished = false
    private var isStarted = false
    private var ad: AppOpenAd?

    /// 画面が出てから一度だけ呼ぶ。limit 秒待っても出せなければあきらめる
    func start(limit: TimeInterval = 5) {
        guard !isStarted else { return }
        isStarted = true
        #if DEBUG
        // UIテストでは広告を出さない
        if UserDefaults.standard.bool(forKey: "noLaunchAd") { return finish() }
        #endif
        AdsBootstrap.shared.whenReady { [weak self] in self?.load() }
        AdsBootstrap.shared.start()
        DispatchQueue.main.asyncAfter(deadline: .now() + limit) { [weak self] in
            guard let self, self.ad == nil else { return }
            self.finish()
        }
    }

    private func load() {
        guard !finished else { return }
        AppOpenAd.load(with: AdUnit.appOpen, request: Request()) { [weak self] ad, error in
            DispatchQueue.main.async {
                guard let self, !self.finished else { return }
                if let error { print("App open ad load error: \(error.localizedDescription)") }
                guard let ad, let vc = topViewController(),
                      UIApplication.shared.applicationState == .active else { return self.finish() }
                ad.fullScreenContentDelegate = self
                self.ad = ad
                ad.present(from: vc)
            }
        }
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) { finish() }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        print("App open ad present error: \(error.localizedDescription)")
        finish()
    }

    private func finish() {
        ad = nil
        finished = true
    }
}

// MARK: - リワード広告（復活）

final class RewardedAdManager: NSObject, FullScreenContentDelegate {
    static let shared = RewardedAdManager()

    private var ad: RewardedAd?
    private var isLoading = false
    private var earned = false
    private var onClose: ((Bool) -> Void)?

    /// 今すぐ見せられる広告があるか
    var isReady: Bool { ad != nil }

    /// 画面が出てから呼ぶ（何度呼んでもよい）。今のゲームで使うリワード広告だけを準備する
    func start() {
        AdsBootstrap.shared.whenReady { [weak self] in
            self?.load()
        }
        AdsBootstrap.shared.start()
    }

    func load() {
        guard AdsBootstrap.shared.isReady, !isLoading, ad == nil else { return }
        isLoading = true
        RewardedAd.load(with: AdUnit.rewarded, request: Request()) { [weak self] ad, error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isLoading = false
                if let error {
                    print("Rewarded ad load error: \(error.localizedDescription)")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 30) { self.load() }
                    return
                }
                ad?.fullScreenContentDelegate = self
                self.ad = ad
            }
        }
    }

    /// 広告を見せる。閉じた時に「最後まで見て報酬を得たか」を返す。見せられなければ false を返す
    @discardableResult
    func show(onClose: @escaping (_ earned: Bool) -> Void) -> Bool {
        guard let ad, let vc = topViewController() else { return false }
        earned = false
        self.onClose = onClose
        ad.present(from: vc) { [weak self] in
            self?.earned = true
        }
        return true
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) { finish() }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        print("Rewarded ad present error: \(error.localizedDescription)")
        finish()
    }

    private func finish() {
        let callback = onClose
        onClose = nil
        ad = nil
        callback?(earned)
        load()
    }
}

// MARK: - Helpers

/// 広告を出す元になる、いちばん手前の画面
func topViewController() -> UIViewController? {
    let scene = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .first { $0.activationState == .foregroundActive } ?? UIApplication.shared.connectedScenes.first as? UIWindowScene
    var vc = scene?.windows.first { $0.isKeyWindow }?.rootViewController ?? scene?.windows.first?.rootViewController
    while let presented = vc?.presentedViewController { vc = presented }
    return vc
}
