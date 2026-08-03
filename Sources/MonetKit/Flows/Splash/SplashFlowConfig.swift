//
//  SplashFlowConfig.swift
//  MonetKit
//

import Foundation

/// Splash luôn chạy đủ chuỗi: Remote Config → StoreKit + preload App Open Ad,
/// rồi hiển thị ad nếu kịp sẵn sàng. Chỉ còn thời gian chờ tối đa là chỉnh được.
///
/// App Open Ad không khai ở đây: splash lấy placement `.appOpen` đầu tiên đã đăng ký
/// trong `AdEngine` — tức cấu hình từ Remote Config.
public struct SplashFlowConfig: Sendable {
    /// Thời gian tối đa (mili giây) cho phép màn Splash load trước khi tự động vào App.
    public var timeoutMilliseconds: Int

    /// Placement paywall mở ngay sau splash (sau khi App Open Ad đóng, nếu có).
    /// `nil` = splash không mở paywall — mặc định, để không app nào bỗng dưng
    /// mọc thêm paywall lúc khởi động.
    public var paywallPlacement: String?

    public init(
        timeoutMilliseconds: Int = 6000,
        paywallPlacement: String? = nil
    ) {
        self.timeoutMilliseconds = timeoutMilliseconds
        self.paywallPlacement = paywallPlacement
    }
}
