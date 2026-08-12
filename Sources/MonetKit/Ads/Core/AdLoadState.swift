//
//  AdLoadState.swift
//  MonetKit
//

import Foundation

/// Trạng thái nạp của một manager. Đủ để UI bind vào (ẩn/hiện chỗ đặt banner,
/// bật/tắt nút xem quảng cáo nhận thưởng) mà không cần biết gì về SDK.
public enum AdLoadState: Sendable, Equatable {
    case idle
    case loading
    case ready
    /// Lần nạp gần nhất thất bại. Chuỗi kèm theo là mô tả lỗi, chỉ để log/hiển thị.
    case failed(String)

    public var isReady: Bool { self == .ready }
    public var isLoading: Bool { self == .loading }

    public var isFailed: Bool {
        if case .failed = self { return true }
        return false
    }
}
