//
//  NativeAdViewContext.swift
//  MonetKit
//

import Foundation
import GoogleMobileAds

/// Thứ layout native nhận được để dựng ra một ad.
///
/// Cùng một context dùng cho cả ba dáng — khác nhau ở ``style`` và ở chỗ chỉ
/// ``NativeAdStyle/fullScreen`` mới thật sự đóng được.
@MainActor
public struct NativeAdViewContext {

    /// Ad để bind vào ``MonetNativeAdContainer``.
    public let ad: NativeAd

    /// Vị trí đã phát ra ad này, lấy từ `ad_config`.
    public let placement: String

    /// Dáng cần vẽ, lấy từ Remote Config.
    public let style: NativeAdStyle

    /// Đã hết thời gian bắt buộc xem chưa. Dáng nhúng trong layout luôn là `true` vì
    /// không có gì để đóng.
    ///
    /// Layout **không vẽ nút đóng** — nút nằm ngoài `NativeAdView` do host vẽ, vì SDK
    /// nhận click trên toàn bộ view đó và sẽ nuốt cú chạm của bất cứ nút nào bên trong.
    /// Cờ này để layout nhường chỗ hoặc đổi cách bày, không phải để dựng nút.
    public let canClose: Bool

    /// Đóng native toàn màn hình. Dáng nhúng trong layout thì đây là no-op.
    ///
    /// Gọi được từ ngoài `NativeAdView` — ví dụ một lớp phủ do app dựng. Gắn vào một nút
    /// nằm trong layout ad thì nút đó không bao giờ chạy, xem ``canClose``.
    public let close: () -> Void

    public var isFullScreen: Bool { style.isFullScreen }

    init(
        ad: NativeAd,
        placement: String,
        style: NativeAdStyle,
        canClose: Bool = true,
        close: @escaping () -> Void = {}
    ) {
        self.ad = ad
        self.placement = placement
        self.style = style
        self.canClose = canClose
        self.close = close
    }
}
