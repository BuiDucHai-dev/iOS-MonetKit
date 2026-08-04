//
//  BannerAdManager.swift
//  MonetKit
//

import UIKit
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

/// Quản lý banner cho **một** ad unit.
///
/// Banner không "present" như ad toàn màn hình — nó là một `UIView` sống cùng màn hình.
/// Nên manager này giữ sẵn `BannerView` và app gắn vào layout qua ``MonetBannerAd``:
///
///     MonetBannerAd(manager: bannerManager)
///
/// Kích thước dùng anchored adaptive banner theo bề ngang chỗ đặt — đúng khuyến nghị
/// hiện tại của AdMob, thay cho banner 320×50 cố định.
@MainActor
@Observable
public final class BannerAdManager {

    public let adUnitID: String

    public private(set) var state: AdLoadState = .idle

    @ObservationIgnored private let proxy = BannerAdDelegateProxy()
    @ObservationIgnored private var bannerView: BannerView?
    @ObservationIgnored private var loadedWidth: CGFloat?

    /// Chiều cao chỗ đặt banner, để layout chừa sẵn đúng khoảng trống.
    public private(set) var height: CGFloat = 50

    public init(adUnitID: String) {
        self.adUnitID = adUnitID

        proxy.onReceive = { [weak self] in
            self?.state = .ready
        }
        proxy.onFail = { [weak self] error in
            self?.state = .failed(error.localizedDescription)
        }
    }

    /// `BannerView` dùng cho bề ngang cho trước. Đổi bề ngang (xoay máy, split view)
    /// thì dựng lại view với ad size mới, vì AdMob tính adaptive size theo chiều ngang.
    func bannerView(width: CGFloat, rootViewController: UIViewController?) -> BannerView {
        if let bannerView, loadedWidth == width {
            return bannerView
        }

        // `largeAnchoredAdaptiveBanner` là bản thay thế cho
        // `currentOrientationAnchoredAdaptiveBanner`, đã deprecated từ SDK 13.
        let adSize = largeAnchoredAdaptiveBanner(width: width)
        let view = BannerView(adSize: adSize)
        view.adUnitID = adUnitID
        view.delegate = proxy
        view.rootViewController = rootViewController ?? MonetPresenter.topViewController()

        bannerView = view
        loadedWidth = width
        height = cgSize(for: adSize).height

        state = .loading
        view.load(Request())

        return view
    }

    /// Nạp lại banner đang giữ. Chưa dựng view lần nào thì không có gì để nạp —
    /// lúc đó cứ gắn ``MonetBannerAd`` vào layout, view dựng xong sẽ tự nạp.
    public func reload() {
        guard let bannerView else { return }
        state = .loading
        bannerView.load(Request())
    }

    public func discard() {
        bannerView = nil
        loadedWidth = nil
        state = .idle
    }
}

/// Chỗ đặt banner trong SwiftUI. Tự đo bề ngang và chừa đúng chiều cao của ad size.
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
