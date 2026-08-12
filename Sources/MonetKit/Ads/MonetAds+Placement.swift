//
//  MonetAds+Placement.swift
//  MonetKit
//

import SwiftUI

/// Thao tác trên **một vị trí** mà không cần biết vị trí đó khai format nào.
///
/// Phần còn lại của kit — splash, onboarding, màn của app — chỉ cầm tên placement, không
/// cầm manager. Chọn manager theo `format` khai trong `ad_config` là việc của mấy method
/// dưới đây.
///
/// **Không có kịch bản nào ở đây.** Thứ tự fallback, ngân sách thời gian, nán lại bao lâu
/// đều nằm bên flow gọi; với splash là ``SplashAdPlan`` và ``SplashViewModel``.
public extension MonetAds {

    /// Bắt đầu nạp một vị trí. Gọi nhiều lần vô hại — chống nạp trùng nằm ở tầng dưới.
    func preload(placement: String) {
        guard let unit = unit(for: placement) else { return }

        switch unit.format {
        case .appOpen:
            if let m = appOpen(placement) { Task { await m.load() } }
        case .interstitial:
            if let m = interstitial(placement) { Task { await m.load() } }
        case .rewarded:
            if let m = rewarded(placement) { Task { await m.load() } }
        case .native:
            if let m = native(placement) { Task { await m.load() } }
        case .banner:
            // Banner chỉ nạp được khi đã biết bề ngang chỗ đặt, tức là khi view dựng lên.
            break
        }
    }

    /// Ép nạp **lứa mới** cho một vị trí, kể cả khi trong kho đang có ad dùng được.
    ///
    /// Khác ``preload(placement:)`` ở chỗ đó: `preload` thấy còn ad là thôi, còn hàm này
    /// luôn chạy lại thác nước từ id đầu. Dùng khi có một mốc trong màn hình đáng đổi
    /// quảng cáo — người dùng vừa thao tác xong một việc chẳng hạn.
    ///
    /// Nạp hỏng thì **giữ nguyên ad đang hiện**, không để chỗ đặt trống.
    ///
    /// Ba loại toàn màn hình không có khái niệm "đổi ad đang hiện" — với chúng đây chỉ là
    /// ``preload(placement:)``.
    func reload(placement: String) {
        guard let unit = unit(for: placement) else { return }

        switch unit.format {
        case .native:
            if let m = native(placement) { Task { await m.refreshNow() } }
        case .banner:
            banner(placement)?.reload()
        case .appOpen, .interstitial, .rewarded:
            preload(placement: placement)
        }
    }

    /// Nạp lứa mới cho nhiều vị trí một lượt.
    func reload(placements: [String]) {
        placements.forEach { reload(placement: $0) }
    }

    /// Vị trí đã có ad sẵn, hiện được ngay.
    func isReady(placement: String) -> Bool {
        guard let unit = unit(for: placement) else { return false }

        switch unit.format {
        case .appOpen:      return appOpen(placement)?.isReady ?? false
        case .interstitial: return interstitial(placement)?.isReady ?? false
        case .rewarded:     return rewarded(placement)?.isReady ?? false
        case .native:       return native(placement)?.isReady ?? false
        case .banner:       return banner(placement)?.isReady ?? false
        }
    }

    /// Vị trí đang nạp dở.
    func isLoading(placement: String) -> Bool {
        guard let unit = unit(for: placement) else { return false }

        switch unit.format {
        case .appOpen:      return appOpen(placement)?.isLoading ?? false
        case .interstitial: return interstitial(placement)?.isLoading ?? false
        case .rewarded:     return rewarded(placement)?.isLoading ?? false
        case .native:       return native(placement)?.isLoading ?? false
        case .banner:       return banner(placement)?.isLoading ?? false
        }
    }

    /// Nạp nếu cần rồi hiện, chờ người dùng đóng. Trả `true` khi ad thật sự hiện lên.
    ///
    /// Trần thời gian chờ nạp là `timeoutSeconds` **của chính vị trí đó**, khai trong
    /// `ad_config`. Mỗi vị trí một ngân sách riêng, không có ngân sách chung nào — chuỗi
    /// nhiều bước thì trần bằng tổng timeout của các bước đã thử.
    ///
    /// Hết giờ mà chưa có ad thì trả `false` ngay, nhưng lần nạp **vẫn chạy tiếp**: ad về
    /// muộn nằm sẵn trong cache cho lần sau.
    func show(placement: String) async -> Bool {
        guard let unit = unit(for: placement) else { return false }

        switch unit.format {
        case .appOpen:
            return await appOpen(placement)?.show().didShow ?? false
        case .interstitial:
            return await interstitial(placement)?.show().didShow ?? false
        case .rewarded:
            return await rewarded(placement)?.show().didShow ?? false
        case .native:
            return await showNative(placement, timeout: unit.resolvedTimeout)
        case .banner:
            // Banner không "hiện" kiểu chen ngang — nó nằm sẵn trong layout.
            return false
        }
    }

    /// Hiện ad **đang có sẵn** của vị trí. Không tự nạp, không chờ — chưa có thì `false`.
    /// Dùng khi nơi gọi không cho phép đợi một giây nào.
    func showIfReady(placement: String) async -> Bool {
        guard let unit = unit(for: placement) else { return false }

        switch unit.format {
        case .appOpen:      return await appOpen(placement)?.showIfReady().didShow ?? false
        case .interstitial: return await interstitial(placement)?.showIfReady().didShow ?? false
        case .rewarded:     return await rewarded(placement)?.showIfReady().didShow ?? false
        case .native:       return await presentNative(placement)
        case .banner:       return false
        }
    }

    /// Native không có sẵn đường "nạp rồi hiện" như ba loại toàn màn hình, vì
    /// `NativeAdManager.load` không tự đếm giờ. Ghép hai việc đó ở đây.
    private func showNative(_ placement: String, timeout: TimeInterval) async -> Bool {
        guard let manager = native(placement) else { return false }

        if !manager.isReady {
            let loaded = await withAdTimeout(seconds: timeout, fallback: false) {
                await manager.load()
            }
            guard loaded else { return false }
        }

        return await presentNative(placement)
    }

    /// Lấy một ad khỏi kho, phủ toàn màn hình, trả lại kho khi đóng.
    ///
    /// Dáng ở đây luôn là ``NativeAdStyle/fullScreen`` bất kể `nativeStyle` khai gì: vị trí
    /// đang được gọi như một bước chen ngang, không phải như một ô trong layout.
    private func presentNative(_ placement: String) async -> Bool {
        guard let manager = native(placement), let cached = manager.take() else { return false }
        let result = await MonetNativeFullScreen.shared.present(cached, placement: placement)
        manager.release(cached)
        return result.didShow
    }

    /// Banner view của một vị trí, `nil` khi vị trí chưa khai, đang tắt, hoặc user premium.
    func bannerView(placement: String) -> AnyView? {
        guard let manager = banner(placement) else { return nil }
        return AnyView(MonetBannerAd(manager: manager))
    }

    /// Native view nhúng trong layout, `nil` khi vị trí chưa khai, đang tắt, hoặc user
    /// premium.
    ///
    /// Gắn thẳng ``MonetNativeAd`` cũng được và thường gọn hơn — nó tự thu về 0 chiều cao
    /// trong đúng mấy trường hợp trả `nil` ở đây. Dùng hàm này khi chỗ gọi cần *biết* có
    /// quảng cáo hay không để đổi layout xung quanh.
    func nativeView(placement: String, style: NativeAdStyle? = nil) -> AnyView? {
        guard native(placement) != nil else { return nil }
        return AnyView(MonetNativeAd(placement: placement, style: style))
    }
}
