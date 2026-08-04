//
//  NativeAdManager.swift
//  MonetKit
//

import UIKit
import GoogleMobileAds

/// Cầu nối delegate của `AdLoader` sang manager.
///
/// Khác `FullScreenContentDelegate` và `BannerViewDelegate`, `AdLoaderDelegate`
/// **không** được khai `NS_SWIFT_UI_ACTOR`, nên callback về ở context nonisolated
/// và phải nhảy sang `@MainActor` — xem ``UncheckedSendableBox``.
final class NativeAdLoaderProxy: NSObject, NativeAdLoaderDelegate, @unchecked Sendable {

    weak var manager: NativeAdManager?

    func adLoader(_ adLoader: AdLoader, didReceive nativeAd: NativeAd) {
        let box = UncheckedSendableBox((manager, nativeAd))
        Task { @MainActor in
            box.value.0?.handleReceive(box.value.1)
        }
    }

    func adLoader(_ adLoader: AdLoader, didFailToReceiveAdWithError error: any Error) {
        let box = UncheckedSendableBox(manager)
        let message = error.localizedDescription
        Task { @MainActor in
            box.value?.handleFailure(message)
        }
    }

    func adLoaderDidFinishLoading(_ adLoader: AdLoader) {
        let box = UncheckedSendableBox(manager)
        Task { @MainActor in
            box.value?.handleFinishLoading()
        }
    }
}

/// Quản lý native ad cho **một** ad unit.
///
/// Native khác bốn loại còn lại ở chỗ kit không vẽ hộ được: bố cục native là của app.
/// Nên manager chỉ lo phần nạp và giữ kho ad, còn app lấy ad ra và tự dựng
/// `NativeAdView` với các asset (headline, icon, callToAction, mediaContent...):
///
///     await native.load(count: 2)
///     if let ad = native.take() { render(ad) }
@MainActor
@Observable
public final class NativeAdManager {

    public let adUnitID: String

    public private(set) var state: AdLoadState = .idle

    /// Kho ad đã nạp, chưa ai lấy.
    public private(set) var ads: [NativeAd] = []

    @ObservationIgnored private let proxy = NativeAdLoaderProxy()
    @ObservationIgnored private var adLoader: AdLoader?
    @ObservationIgnored private var loadContinuation: CheckedContinuation<Bool, Never>?
    @ObservationIgnored private var receivedInCurrentLoad: [NativeAd] = []
    @ObservationIgnored private var failureInCurrentLoad: String?

    public init(adUnitID: String) {
        self.adUnitID = adUnitID
        proxy.manager = self
    }

    public var isReady: Bool { !ads.isEmpty }

    /// Nạp `count` native ad vào kho. Chờ tới lúc AdLoader báo xong.
    /// - Returns: `true` nếu nhận được ít nhất một ad.
    @discardableResult
    public func load(count: Int = 1, rootViewController: UIViewController? = nil) async -> Bool {
        guard loadContinuation == nil else { return false }

        let requested = max(1, count)
        receivedInCurrentLoad = []
        failureInCurrentLoad = nil
        state = .loading

        // Lớp cha `GADAdLoaderOptions` không được SDK khai `NS_SWIFT_NAME`, nên vẫn
        // giữ nguyên tên ObjC — khác với subclass `MultipleAdsAdLoaderOptions`.
        var options: [GADAdLoaderOptions] = []
        if requested > 1 {
            let multiple = MultipleAdsAdLoaderOptions()
            multiple.numberOfAds = requested
            options.append(multiple)
        }

        let loader = AdLoader(
            adUnitID: adUnitID,
            rootViewController: rootViewController ?? MonetPresenter.topViewController(),
            adTypes: [.native],
            options: options
        )
        loader.delegate = proxy
        adLoader = loader

        return await withCheckedContinuation { continuation in
            loadContinuation = continuation
            loader.load(Request())
        }
    }

    /// Lấy một ad ra khỏi kho để hiển thị. Kho rỗng thì trả `nil`.
    public func take() -> NativeAd? {
        guard !ads.isEmpty else { return nil }
        let ad = ads.removeFirst()
        if ads.isEmpty, state == .ready {
            state = .idle
        }
        return ad
    }

    /// Xem ad đầu kho mà không lấy ra.
    public func peek() -> NativeAd? {
        ads.first
    }

    public func discard() {
        ads = []
        adLoader = nil
        state = .idle
    }

    // MARK: - Callback từ AdLoader

    fileprivate func handleReceive(_ nativeAd: NativeAd) {
        receivedInCurrentLoad.append(nativeAd)
    }

    fileprivate func handleFailure(_ message: String) {
        failureInCurrentLoad = message
    }

    /// AdLoader báo đã xong — kể cả khi xong vì lỗi. Đây là chỗ duy nhất chốt kết quả,
    /// nên `load()` luôn kết thúc đúng một lần dù nhận được bao nhiêu callback.
    fileprivate func handleFinishLoading() {
        guard let continuation = loadContinuation else { return }
        loadContinuation = nil

        ads.append(contentsOf: receivedInCurrentLoad)
        let success = !receivedInCurrentLoad.isEmpty
        receivedInCurrentLoad = []

        if success {
            state = .ready
        } else {
            state = .failed(failureInCurrentLoad ?? "AdLoader không trả về native ad nào.")
        }

        continuation.resume(returning: success)
    }
}
