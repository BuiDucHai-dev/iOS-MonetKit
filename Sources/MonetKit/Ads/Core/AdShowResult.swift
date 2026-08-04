//
//  AdShowResult.swift
//  MonetKit
//

import Foundation

/// Phần thưởng của rewarded ad.
///
/// Tên có tiền tố `Monet` vì Google Mobile Ads đã có `AdReward` (từ `GADAdReward`).
public struct MonetAdReward: Sendable, Equatable {
    public let type: String
    public let amount: Decimal

    public init(type: String, amount: Decimal) {
        self.type = type
        self.amount = amount
    }
}

/// Kết quả của một lần show quảng cáo toàn màn hình.
///
/// Nơi gọi luôn nhận được một trong ba nhánh này, kể cả khi không có ad — nhờ vậy
/// flow gọi ad không bao giờ đứng chờ vô hạn.
public enum AdShowResult: Sendable, Equatable {
    /// Đã hiển thị và người dùng đã đóng. `reward` chỉ khác `nil` với rewarded ad
    /// mà người dùng xem đủ điều kiện nhận thưởng.
    case dismissed(reward: MonetAdReward?)

    /// Chưa có ad nào sẵn sàng — chưa load, load hỏng, hoặc ad đã hết hạn.
    case notReady

    /// Có ad nhưng SDK không present được.
    case failedToPresent(String)

    /// Tiện cho nơi gọi chỉ cần biết "quảng cáo có chạy hay không".
    public var didShow: Bool {
        if case .dismissed = self { return true }
        return false
    }

    public var reward: MonetAdReward? {
        if case .dismissed(let reward) = self { return reward }
        return nil
    }
}
