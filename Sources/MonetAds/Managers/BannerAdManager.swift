//
//  BannerAdManager.swift
//  MonetKit
//

import UIKit
import MonetKit
import SwiftUI
import GoogleMobileAds

/// Cầu nối delegate của `BannerView` sang closure.
/// `BannerViewDelegate` được SDK khai `NS_SWIFT_UI_ACTOR` nên `@MainActor` là khớp.
@MainActor
final class BannerAdDelegateProxy: NSObject, BannerViewDelegate {

    var onReceive: (() -> Void)?
    var onFail: ((Error) -> Void)?
    var onImpression: (() -> Void)?
    var onClick: (() -> Void)?

    func bannerViewDidReceiveAd(_ bannerView: BannerView) {
        onReceive?()
    }

    func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: any Error) {
        onFail?(error)
    }

    func bannerViewDidRecordImpression(_ bannerView: BannerView) {
        onImpression?()
    }

    func bannerViewDidRecordClick(_ bannerView: BannerView) {
        onClick?()
    }
}

/// Quản lý banner cho **một** vị trí, có thể gồm nhiều ad unit id.
///
/// Banner không "present" như ad toàn màn hình — nó là một `UIView` sống cùng màn hình.
/// Nên manager này giữ sẵn `BannerView` và app gắn vào layout qua ``MonetBannerAd``:
///
///     MonetBannerAd(manager: bannerManager)
///
/// **Fallback là miễn phí ở đây.** Khác native, banner không cần kho nhiều ad: một
/// `BannerView` chỉ giữ đúng một ad, và khi lần nạp sau thất bại thì SDK **giữ nguyên ad
/// cũ đang vẽ**. Nên "ad đã hiện được giữ lại làm fallback" chính là hành vi sẵn có —
/// kit chỉ cần không tự tay xoá nó đi. Dựng một `BannerView` cho mỗi id sẽ tốn bộ nhớ
/// gấp số id mà không mua thêm được gì.
///
/// Đồng hồ nạp lại chạy từ lúc chỗ đặt ad **hiện lên** (``markDisplayed()``), không phải
/// từ lúc nạp xong — ad chưa ai xem thì không bị thay bằng ad khác. Rời màn hình thì
/// đồng hồ dừng (``pauseRefresh()``).
///
/// Kích thước dùng anchored adaptive banner theo bề ngang chỗ đặt — đúng khuyến nghị
/// hiện tại của AdMob, thay cho banner 320×50 cố định.
@MainActor
@Observable
public final class BannerAdManager {

    public let placement: String
    public let adUnitIDs: [String]

    /// Chu kỳ tự nạp lại, tính từ lúc chỗ đặt ad hiện lên. `nil` là không tự nạp lại.
    ///
    /// Lưu ý: banner của AdMob có auto-refresh cấu hình được ở console. Đã bật bên đó
    /// thì để `nil`, không thì hai cơ chế cùng làm một việc.
    public let refreshSeconds: TimeInterval?

    public private(set) var state: AdLoadState = .idle

    /// Đang giữ một ad đã nạp thành công — kể cả ad cũ còn lại sau một lần nạp hỏng.
    /// View dựng lại mà cờ này còn `true` thì dùng luôn ad cũ, không nạp mới.
    public private(set) var hasLoadedAd: Bool = false

    /// Ad đang giữ đã từng hiện trên màn hình.
    public private(set) var hasBeenShown: Bool = false

    /// Chỗ đặt ad đang nằm trên màn hình.
    public private(set) var isDisplayed: Bool = false

    /// Chiều cao chỗ đặt banner, để layout chừa sẵn đúng khoảng trống.
    public private(set) var height: CGFloat = 50

    @ObservationIgnored private let proxy = BannerAdDelegateProxy()
    @ObservationIgnored private var bannerView: BannerView?
    @ObservationIgnored private var loadedWidth: CGFloat?
    @ObservationIgnored private var waterfallIndex = 0
    @ObservationIgnored private var refreshTask: Task<Void, Never>?

    public init(unit: AdUnit) {
        self.placement = unit.placement
        self.adUnitIDs = unit.usableAdUnitIDs
        self.refreshSeconds = unit.resolvedRefresh

        proxy.onReceive = { [weak self] in
            guard let self else { return }
            self.hasLoadedAd = true
            self.hasBeenShown = false
            self.state = .ready
            // KHÔNG hẹn giờ ở đây: đồng hồ chạy từ lúc ad được nhìn thấy, không phải
            // lúc ad về. Ad nạp xong mà chỗ đặt còn khuất thì cứ nằm đó đợi.
        }
        proxy.onFail = { [weak self] error in
            self?.advanceWaterfall(after: error)
        }
        proxy.onImpression = { [weak self] in
            self?.hasBeenShown = true
        }
    }

    deinit {
        refreshTask?.cancel()
    }

    public var isReady: Bool { hasLoadedAd }

    public var isLoading: Bool { state.isLoading }

    /// Id đang gắn trên view.
    public var currentAdUnitID: String? {
        guard adUnitIDs.indices.contains(waterfallIndex) else { return nil }
        return adUnitIDs[waterfallIndex]
    }

    /// `BannerView` dùng cho bề ngang cho trước.
    ///
    /// Bề ngang không đổi thì trả lại đúng view cũ kèm ad cũ — không nạp lại gì. Đổi bề
    /// ngang (xoay máy, split view) thì phải dựng lại view với ad size mới, vì AdMob tính
    /// adaptive size theo chiều ngang.
    func bannerView(width: CGFloat, rootViewController: UIViewController?) -> BannerView {
        if let bannerView, loadedWidth == width {
            return bannerView
        }

        // `largeAnchoredAdaptiveBanner` là bản thay thế cho
        // `currentOrientationAnchoredAdaptiveBanner`, đã deprecated từ SDK 13.
        let adSize = largeAnchoredAdaptiveBanner(width: width)
        let view = BannerView(adSize: adSize)
        view.delegate = proxy
        view.rootViewController = rootViewController ?? MonetPresenter.topViewController()

        bannerView = view
        loadedWidth = width
        height = cgSize(for: adSize).height

        // View mới thì ad cũ không còn, phải nạp lại từ đầu thác nước.
        //
        // Trả `state` về `.idle` trước: lần nạp của view cũ có thể còn dở, mà cờ
        // `.loading` của nó sẽ bị `startLoad` hiểu nhầm là "view này đang nạp rồi"
        // và chặn luôn — view mới sẽ nằm trống vĩnh viễn.
        hasLoadedAd = false
        hasBeenShown = false
        state = .idle
        startLoad(fromTop: true)

        return view
    }

    /// Chỗ đặt ad vừa hiện lên màn hình: bắt đầu đếm ngược nạp lại.
    ///
    /// ``MonetBannerAd`` gọi hộ qua `onAppear`. Tự dựng view thì phải gọi tay, không thì
    /// banner sẽ không bao giờ tự nạp lại.
    public func markDisplayed() {
        isDisplayed = true
        scheduleRefresh()
    }

    /// Chỗ đặt ad rời màn hình: dừng đồng hồ. Nạp lại lúc không ai xem chỉ tốn request
    /// mà không có impression, về lâu dài làm tụt match rate của ad unit.
    public func markHidden() {
        isDisplayed = false
        pauseRefresh()
    }

    /// Nạp lại banner đang giữ, bắt đầu lại từ id đầu thác nước.
    ///
    /// Chưa dựng view lần nào thì không có gì để nạp — lúc đó cứ gắn ``MonetBannerAd``
    /// vào layout, view dựng xong sẽ tự nạp.
    public func reload() {
        startLoad(fromTop: true)
    }

    public func pauseRefresh() {
        refreshTask?.cancel()
        refreshTask = nil
    }

    public func resumeRefresh() {
        guard refreshTask == nil, isDisplayed else { return }
        scheduleRefresh()
    }

    public func discard() {
        pauseRefresh()
        bannerView = nil
        loadedWidth = nil
        waterfallIndex = 0
        hasLoadedAd = false
        hasBeenShown = false
        isDisplayed = false
        state = .idle
    }

    // MARK: - Thác nước

    private func startLoad(fromTop: Bool) {
        guard let bannerView, !adUnitIDs.isEmpty else { return }
        // Đang nạp dở thì để yên, không bắn thêm request cho cùng một view.
        guard !state.isLoading else { return }

        if fromTop { waterfallIndex = 0 }
        bannerView.adUnitID = adUnitIDs[waterfallIndex]
        state = .loading
        bannerView.load(Request())
    }

    /// Id hiện tại hỏng thì thử id kế tiếp; hết id mới chốt.
    ///
    /// Không đụng tới `hasLoadedAd`: ad cũ vẫn đang được `BannerView` vẽ, và nó chính là
    /// fallback. Chỉ báo `.failed` khi chưa từng có ad nào để hiện.
    private func advanceWaterfall(after error: Error) {
        guard waterfallIndex + 1 < adUnitIDs.count else {
            waterfallIndex = 0
            state = hasLoadedAd ? .ready : .failed(error.localizedDescription)
            // Hẹn lại lượt sau kể cả khi lượt này hỏng, nhưng chỉ khi còn ai đang xem.
            if isDisplayed { scheduleRefresh() }
            return
        }

        waterfallIndex += 1
        bannerView?.adUnitID = adUnitIDs[waterfallIndex]
        state = .loading
        bannerView?.load(Request())
    }

    // MARK: - Nạp lại theo chu kỳ

    private func scheduleRefresh() {
        refreshTask?.cancel()
        guard let refreshSeconds, isDisplayed else { return }

        refreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(refreshSeconds * 1_000_000_000))
            guard !Task.isCancelled, let self, self.isDisplayed else { return }
            self.startLoad(fromTop: true)
            self.scheduleRefresh()
        }
    }
}

/// Chỗ đặt banner trong SwiftUI. Tự đo bề ngang, chừa đúng chiều cao của ad size, và
/// bật/tắt đồng hồ nạp lại theo vòng đời của chính nó.
public struct MonetBannerAd: View {

    private let manager: BannerAdManager

    public init(manager: BannerAdManager) {
        self.manager = manager
    }

    public var body: some View {
        GeometryReader { geometry in
            BannerRepresentable(manager: manager, width: geometry.size.width)
        }
        .frame(height: manager.height)
        .onAppear { manager.markDisplayed() }
        .onDisappear { manager.markHidden() }
    }
}

private struct BannerRepresentable: UIViewRepresentable {

    let manager: BannerAdManager
    let width: CGFloat

    func makeUIView(context: Context) -> BannerView {
        manager.bannerView(width: width, rootViewController: nil)
    }

    func updateUIView(_ uiView: BannerView, context: Context) {
        // Bề ngang đổi thì lấy view mới; SwiftUI sẽ thay thế qua makeUIView ở lần dựng sau.
    }
}
