//
//  AdSettings.swift
//  MonetKit
//

import Foundation

/// Cấu hình chung của tầng quảng cáo, không thuộc về một vị trí nào.
///
/// Payload, khai thẳng được trên Firebase Remote Config (key `ad_settings`) hoặc trong
/// file cấu hình, cạnh `ad_config` và `ad_chain_config`:
///
///     {
///       "ad_settings": {
///         "interAppOpenIntervalSeconds": 30
///       }
///     }
///
/// Khoá lạ bị bỏ qua; thiếu khoá nào thì khoá đó về mặc định — một entry gõ sai không
/// làm hỏng các cấu hình còn lại.
public struct AdSettings: Codable, Sendable, Equatable {

    /// Giây tối thiểu giữa hai quảng cáo thuộc loại interstitial / app open — tính từ
    /// lúc cái trước **đóng** tới lúc cái sau xin hiện. `0` (mặc định) là không giới hạn.
    ///
    /// Chỉ hai loại đó gác lẫn nhau: rewarded do người dùng chủ động bấm xem nên không
    /// bị chặn và cũng không làm mới đồng hồ; native toàn màn hình đi theo kịch bản
    /// riêng của từng màn.
    public var interAppOpenIntervalSeconds: TimeInterval

    public init(interAppOpenIntervalSeconds: TimeInterval = 0) {
        self.interAppOpenIntervalSeconds = interAppOpenIntervalSeconds
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.interAppOpenIntervalSeconds =
            try container.decodeIfPresent(TimeInterval.self, forKey: .interAppOpenIntervalSeconds) ?? 0
    }
}
