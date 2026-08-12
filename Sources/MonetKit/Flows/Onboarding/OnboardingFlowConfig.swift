//
//  OnboardingFlowConfig.swift
//  MonetKit
//

import Foundation

/// Onboarding chạy: lật trang trong phạm vi `totalPage` → paywall (nếu có khai)
/// → báo xong. Giao diện từng trang là của app.
///
/// Trang đang mở không khai ở đây — kit luôn bắt đầu từ trang 0 rồi trả số trang
/// hiện tại ngược lên cho view qua `OnboardingContext`.
///
/// Placement quảng cáo cũng không khai ở đây: tạm hardcode trong
/// ``OnboardingAdPlacement``.
public struct OnboardingFlowConfig: Sendable {
    /// Tổng số trang.
    public var totalPage: Int

    /// Placement paywall mở khi onboarding xong, trước khi gọi `onFinish`.
    /// Chuỗi rỗng = không mở paywall.
    public var paywallPlacement: String

    public init(
        totalPage: Int = 1,
        paywallPlacement: String = "onboarding"
    ) {
        self.totalPage = totalPage
        self.paywallPlacement = paywallPlacement
    }
}

/// Placement quảng cáo của onboarding — **tạm hardcode**.
///
/// Trước đó app truyền xuống qua `OnboardingFlowConfig`, giờ gom về một chỗ trong kit cho
/// nhanh. Đổi vị trí thì sửa đúng file này; muốn app tự khai lại thì trả hai bảng dưới
/// đây về `OnboardingFlowConfig` và nhận qua `init`.
///
/// Vẫn đi qua `ad_config` như mọi vị trí khác: khai `enable: false` hay đổi `nativeStyle`
/// trên Remote Config vẫn ăn, chỉ có *tên* vị trí là cứng.
public enum OnboardingAdPlacement {

    /// Native nhúng dưới nội dung, theo chỉ số trang 0-based.
    /// Trang không có trong bảng thì không hiện quảng cáo.
    public static let native: [Int: String] = [
        0: "ob1_na",
        1: "ob2_na",
        2: "ob3_na"
    ]

    /// Native toàn màn hình chèn vào **giữa** hai trang. Khoá là trang đang đứng lúc bấm
    /// sang trang sau.
    ///
    /// Chỉ hiện khi ngay lúc bấm đã có ad trong kho — chưa có thì sang trang luôn, không
    /// chờ một nhịp nào. Ad nạp sẵn từ lúc vào chính trang đó, nên thời gian người dùng
    /// đọc nội dung trang cũng là thời gian nạp.
    public static let interlude: [Int: String] = [
        0: "obfull_na"
    ]

    /// Vị trí nạp sẵn khi **vào** một trang, khoá theo chỉ số trang 0-based.
    ///
    /// Nguyên tắc xếp: mỗi trang nạp trước quảng cáo sẽ cần ở **bước kế tiếp** — thời
    /// gian người dùng đọc trang hiện tại chính là thời gian nạp:
    ///
    /// - Trang 0 nạp `obfull_na` (chèn giữa khi rời chính trang này) và `ob2_na`
    ///   (native nhúng của trang sau).
    /// - Trang 1 nạp `ob3_na` — native nhúng của trang sau.
    /// - Trang 2 nạp `ob_in` — interstitial chèn ngay sau khi paywall cuối onboarding
    ///   đóng, xem ``finishInterstitial``.
    ///
    /// Không nạp `ob1_na` ở đây: trang 0 là trang mở màn, native của chính nó do
    /// ``MonetNativeAd`` tự nạp lúc hiện lên (muốn sớm hơn thì nạp từ splash).
    public static let preload: [Int: [String]] = [
        0: ["obfull_na", "ob2_na"],
        1: ["ob3_na"],
        2: ["ob_in"]
    ]

    /// Interstitial chèn ngay sau khi paywall cuối onboarding đóng.
    ///
    /// Chỉ hiện khi ad đã nằm sẵn trong kho (nạp từ trang 2 theo ``preload``) — chưa có
    /// thì kết thúc luôn, không bắt người dùng chờ nạp. Onboarding không khai paywall thì
    /// không có mốc "đóng paywall" nào, interstitial cũng không chèn.
    public static let finishInterstitial = "ob_in"
}
