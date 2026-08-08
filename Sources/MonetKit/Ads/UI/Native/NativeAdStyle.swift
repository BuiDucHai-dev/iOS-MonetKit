//
//  NativeAdStyle.swift
//  MonetKit
//

import CoreGraphics
import Foundation

/// Bố cục của một native ad — biến duy nhất quyết định ad được vẽ ra hình gì.
///
/// Native khác bốn loại còn lại ở chỗ cùng một bộ asset (headline, icon, media, CTA) vẽ
/// ra được nhiều hình dạng. Mỗi dáng ở đây là một thiết kế riêng, không phải một tham số
/// co giãn:
///
/// - ``size190`` — thẻ 320×190 nhúng trong layout. Đáy màn, giữa list.
/// - ``size250`` — thẻ 320×250 nhúng trong layout, media chiếm phần lớn diện tích.
///   Onboarding, màn kết quả — chỗ có nhiều đất trống.
/// - ``fullScreen`` — phủ kín màn hình, có nút đóng. Dùng thay interstitial.
///
/// Tên case lấy theo chiều cao vì bề rộng luôn là 320: thêm một thiết kế mới thì thêm
/// `case size300 = "320x300"`, không phải nghĩ xem nó "vừa" hay "lớn" hơn cái nào.
///
/// Chọn dáng nào là việc của Remote Config (`nativeStyle` trong `ad_config`), không phải
/// của code màn hình — đổi dáng để A/B test thì không phải build lại app.
public enum NativeAdStyle: String, Codable, Sendable, CaseIterable {

    case size190 = "320x190"
    case size250 = "320x250"
    case fullScreen

    /// Hiện dưới dạng phủ kín màn hình, không nhúng vào layout.
    public var isFullScreen: Bool { self == .fullScreen }

    /// Chiều cao thật của thẻ, dùng lúc chưa có ad để layout không nhảy.
    ///
    /// Không khớp con số trong tên case: tên lấy theo khổ ad unit khai trên AdMob, còn số
    /// này là chiều cao thiết kế đo được — ``size190`` là 8+40+8+120+8+40+8, ``size250``
    /// là 8+142+8+40+8+40+8. ``fullScreen`` không có số này vì không nằm trong layout.
    public var placeholderHeight: CGFloat {
        switch self {
        case .size190:    return 232
        case .size250:    return 254
        case .fullScreen: return 0
        }
    }

    /// Đọc dáng từ chuỗi Remote Config, nhận cả mấy cách viết hay gặp.
    /// Chuỗi lạ thì trả `nil` để nơi gọi tự quyết định mặc định.
    public init?(remote: String?) {
        guard let remote else { return nil }

        let key = remote
            .lowercased()
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")

        switch key {
        case "320x190", "190":                 self = .size190
        case "320x250", "250":                 self = .size250
        case "fullscreen", "full", "fullsize": self = .fullScreen
        default:                               return nil
        }
    }

    /// Decode rộng tay như ``init(remote:)`` — payload trên console viết `"full_screen"`
    /// hay `"FullScreen"` đều chạy. Chuỗi lạ rơi về ``size190`` thay vì ném, để một entry
    /// gõ sai không làm hỏng cả danh mục quảng cáo. Chọn dáng thấp nhất vì đoán sai theo
    /// hướng chiếm ít đất thì layout quanh nó còn dùng được.
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = NativeAdStyle(remote: raw) ?? .size190
    }
}
