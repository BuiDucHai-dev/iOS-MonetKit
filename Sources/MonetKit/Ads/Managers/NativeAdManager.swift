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

/// Cầu nối `NativeAdDelegate` cho analytics impression/click.
///
/// `NativeAdDelegate` được SDK khai `NS_SWIFT_UI_ACTOR` (delegate hiển thị, cùng nhóm
/// với `FullScreenContentDelegate`), nên đứng trên `@MainActor` là khớp.
@MainActor
final class NativeAdEventProxy: NSObject, NativeAdDelegate {

    weak var manager: NativeAdManager?

    func nativeAdDidRecordImpression(_ nativeAd: NativeAd) {
        guard let manager else { return }
        MonetAnalytics.logAdImpression(
            format: .native,
            placement: manager.placement,
            source: nativeAd.responseInfo.loadedAdNetworkResponseInfo?.adSourceName
        )
    }

    func nativeAdDidRecordClick(_ nativeAd: NativeAd) {
        guard let manager else { return }
        MonetAnalytics.logAdClick(
            format: .native,
            placement: manager.placement,
            source: nativeAd.responseInfo.loadedAdNetworkResponseInfo?.adSourceName
        )
    }
}

/// Một native ad đã nạp, nằm trong kho của ``NativeAdManager``.
///
/// Native ad **dùng lại được**, nên kho không vứt ad đi sau khi hiển thị. Hai cờ phân
/// biệt ba trạng thái:
///
/// - `!hasBeenShown` — ad mới, chưa ai xem. Được ưu tiên phát ra.
/// - `hasBeenShown && !isInUse` — đã từng hiện, đang rảnh. Giữ lại làm **fallback**
///   cho lúc nạp lứa mới thất bại, để chỗ đặt ad không bị trống.
/// - `isInUse` — đang nằm trên một màn hình. Không phát cho chỗ khác, vì một `NativeAd`
///   bind vào hai `NativeAdView` cùng lúc là hỏng.
@MainActor
public final class CachedNativeAd: Identifiable {

    public let id = UUID()
    public let ad: NativeAd
    public let adUnitID: String
    public let loadedAt: Date

    /// Đang được một màn hình hiển thị. Đặt lại `false` bằng ``NativeAdManager/release(_:)``.
    public fileprivate(set) var isInUse: Bool = false

    /// Đã từng được phát ra để hiển thị ít nhất một lần.
    public fileprivate(set) var hasBeenShown: Bool = false

    fileprivate init(ad: NativeAd, adUnitID: String) {
        self.ad = ad
        self.adUnitID = adUnitID
        self.loadedAt = Date()
    }
}

/// Quản lý native ad cho **một** vị trí, có thể gồm nhiều ad unit id.
///
/// Native khác bốn loại còn lại ở chỗ kit không vẽ hộ được: bố cục native là của app.
/// Nên manager chỉ lo phần nạp và giữ kho ad, còn app lấy ad ra và tự dựng
/// `NativeAdView` với các asset (headline, icon, callToAction, mediaContent...):
///
///     await native.load(count: 2)
///     if let cached = native.take() {
///         render(cached.ad)
///         // khi màn hình gỡ ad đi:
///         native.release(cached)
///     }
///
/// ``take()`` là mốc "đã hiển thị": nó chọn ad theo đúng thứ tự thác nước, đánh dấu ad,
/// và **bắt đầu đếm ngược nạp lại từ lúc đó** — không phải từ lúc nạp xong. Nhờ vậy ad
/// nạp về mà chưa ai xem sẽ không bị thay bằng ad khác.
@MainActor
@Observable
public final class NativeAdManager {

    public let placement: String
    public let adUnitIDs: [String]

    /// Chu kỳ tự nạp lại, tính từ lúc ad được phát ra để hiển thị. `nil` là không tự nạp lại.
    ///
    /// Lưu ý: nếu ad unit đã bật auto-refresh ở phía AdMob console thì để `nil`,
    /// không thì hai cơ chế cùng làm một việc.
    public let refreshSeconds: TimeInterval?

    public private(set) var state: AdLoadState = .idle

    /// Kho ad, gồm cả ad đang hiển thị và ad đã hiện giữ lại làm fallback.
    public private(set) var cache: [CachedNativeAd] = []

    @ObservationIgnored private let proxy = NativeAdLoaderProxy()
    @ObservationIgnored private let eventProxy = NativeAdEventProxy()
    @ObservationIgnored private var adLoader: AdLoader?
    @ObservationIgnored private var loadTask: Task<Bool, Never>?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var loadContinuation: CheckedContinuation<[NativeAd], Never>?
    @ObservationIgnored private var receivedInCurrentLoad: [NativeAd] = []
    @ObservationIgnored private var failureInCurrentLoad: String?

    /// Số ad của lần nạp gần nhất, để lần nạp lại xin đúng bấy nhiêu.
    @ObservationIgnored private var lastRequestedCount = 1

    public init(unit: AdUnit) {
        self.placement = unit.placement
        self.adUnitIDs = unit.usableAdUnitIDs
        self.refreshSeconds = unit.resolvedRefresh
        proxy.manager = self
        eventProxy.manager = self
    }

    deinit {
        refreshTask?.cancel()
        loadTask?.cancel()
    }

    // MARK: - Trạng thái

    /// Có ad để phát ra ngay, kể cả ad fallback đã từng hiện.
    public var isReady: Bool { pickForDisplay() != nil }

    /// Còn ad mới chưa ai xem.
    public var hasFreshAd: Bool {
        cache.contains { !$0.isInUse && !$0.hasBeenShown }
    }

    /// Đang nạp dở.
    public var isLoading: Bool { loadTask != nil }

    /// Ad rảnh trong kho, chưa nằm trên màn hình nào.
    public var availableAds: [CachedNativeAd] { cache.filter { !$0.isInUse } }

    // MARK: - Load

    /// Nạp `count` native ad vào kho.
    ///
    /// Không gọi lại SDK khi kho còn ad **mới** chưa ai xem, cũng không bắn thêm request
    /// khi đang nạp dở — lúc đó mọi lời gọi cùng chờ chung một lần nạp. Ad fallback (đã
    /// hiện rồi) **không** chặn lần nạp mới, vì mục đích của nạp lại chính là thay nó.
    ///
    /// - Returns: `true` nếu sau lời gọi này có ad mới dùng được.
    @discardableResult
    public func load(count: Int = 1, rootViewController: UIViewController? = nil) async -> Bool {
        if hasFreshAd { return true }

        if let loadTask { return await loadTask.value }

        let requested = max(1, count)
        lastRequestedCount = requested

        let task = Task { @MainActor [weak self] () -> Bool in
            guard let self else { return false }
            return await self.runWaterfall(count: requested, rootViewController: rootViewController)
        }
        loadTask = task
        return await task.value
    }

    /// Thử từng ad unit id theo đúng thứ tự khai, dừng ở id đầu tiên trả về được ad.
    private func runWaterfall(count: Int, rootViewController: UIViewController?) async -> Bool {
        defer { loadTask = nil }

        state = .loading

        for adUnitID in adUnitIDs {
            let ads = await loadOnce(adUnitID: adUnitID, count: count, rootViewController: rootViewController)
            guard ads.isEmpty else {
                // Gắn delegate analytics trước khi ad có cơ hội lên màn.
                ads.forEach { $0.delegate = eventProxy }
                cache.append(contentsOf: ads.map { CachedNativeAd(ad: $0, adUnitID: adUnitID) })
                state = .ready
                return true
            }
        }

        // Hỏng hết, nhưng ad fallback trong kho vẫn dùng được — đừng báo `.failed`
        // nếu chỗ đặt ad vẫn có cái để hiện.
        state = isReady ? .ready : .failed(failureInCurrentLoad ?? "AdLoader không trả về native ad nào.")
        return false
    }

    /// Một lượt nạp với đúng một ad unit id.
    private func loadOnce(
        adUnitID: String,
        count: Int,
        rootViewController: UIViewController?
    ) async -> [NativeAd] {
        receivedInCurrentLoad = []
        failureInCurrentLoad = nil

        // Lớp cha `GADAdLoaderOptions` không được SDK khai `NS_SWIFT_NAME`, nên vẫn
        // giữ nguyên tên ObjC — khác với subclass `MultipleAdsAdLoaderOptions`.
        var options: [GADAdLoaderOptions] = []
        if count > 1 {
            let multiple = MultipleAdsAdLoaderOptions()
            multiple.numberOfAds = count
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

    // MARK: - Lấy ad ra dùng

    /// Lấy ad ra hiển thị và bắt đầu đếm ngược nạp lại.
    ///
    /// Chọn theo đúng thứ tự thác nước: quét từng id từ đầu danh sách, ưu tiên ad chưa ai
    /// xem; không còn cái nào thì lấy lại ad đã từng hiện làm fallback. Kho rỗng thì `nil`.
    public func take() -> CachedNativeAd? {
        guard let picked = pickForDisplay() else { return nil }

        picked.isInUse = true
        picked.hasBeenShown = true

        // Đếm ngược tính từ lúc ad thật sự được đem đi hiển thị.
        scheduleRefresh()

        return picked
    }

    /// Trả ad về kho để lần sau dùng lại.
    public func release(_ cached: CachedNativeAd) {
        cached.isInUse = false
    }

    /// Xem ad sẽ được phát ra tiếp theo mà không đánh dấu gì.
    public func peek() -> CachedNativeAd? {
        pickForDisplay()
    }

    /// Ad tốt nhất còn rảnh, theo thứ tự thác nước.
    ///
    /// Hai vòng quét chứ không phải một: vòng đầu tìm ad mới ở id ưu tiên cao nhất, hết
    /// mới tới vòng fallback. Nếu gộp một vòng thì ad cũ ở id đầu sẽ được chọn trước ad
    /// mới ở id sau — ngược với ý nghĩa của thác nước.
    private func pickForDisplay() -> CachedNativeAd? {
        for adUnitID in adUnitIDs {
            if let fresh = cache.first(where: {
                $0.adUnitID == adUnitID && !$0.isInUse && !$0.hasBeenShown
            }) {
                return fresh
            }
        }

        for adUnitID in adUnitIDs {
            if let fallback = cache.first(where: { $0.adUnitID == adUnitID && !$0.isInUse }) {
                return fallback
            }
        }

        return nil
    }

    // MARK: - Nạp lại

    /// Hẹn giờ nạp lại theo `refreshSeconds`.
    private func scheduleRefresh() {
        refreshTask?.cancel()
        guard let refreshSeconds else { return }

        refreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(refreshSeconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await self?.refreshNow()
        }
    }

    /// Nạp lứa mới, chạy lại thác nước từ id đầu.
    ///
    /// Nạp được thì bỏ ad cũ đã hiện và không ai đang dùng. Nạp hỏng thì **giữ nguyên
    /// kho** — ad cũ ở lại làm fallback, chỗ đặt ad không bị trống. Đằng nào cũng hẹn
    /// lại lượt sau, kể cả lượt này hỏng.
    public func refreshNow() async {
        let loaded = await load(count: lastRequestedCount)

        if loaded {
            cache.removeAll { $0.hasBeenShown && !$0.isInUse }
        }

        scheduleRefresh()
    }

    /// Hoãn nạp lại. Gọi khi chỗ đặt ad rời màn hình hoặc app xuống background —
    /// nạp lại lúc không ai xem chỉ tốn request mà không có impression.
    public func pauseRefresh() {
        refreshTask?.cancel()
        refreshTask = nil
    }

    /// Chạy lại đồng hồ nạp lại sau khi ``pauseRefresh()``.
    public func resumeRefresh() {
        guard refreshTask == nil else { return }
        scheduleRefresh()
    }

    /// Bỏ toàn bộ kho, kể cả ad đang hiển thị, và huỷ hẹn giờ nạp lại.
    public func discard() {
        pauseRefresh()
        cache = []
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
    /// nên mỗi lượt nạp luôn kết thúc đúng một lần dù nhận được bao nhiêu callback.
    fileprivate func handleFinishLoading() {
        guard let continuation = loadContinuation else { return }
        loadContinuation = nil

        let received = receivedInCurrentLoad
        receivedInCurrentLoad = []
        continuation.resume(returning: received)
    }
}
