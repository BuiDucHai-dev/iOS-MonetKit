//
//  AdChain.swift
//  MonetKit
//

import Foundation

/// Kịch bản quảng cáo của một màn hình: thử những vị trí nào, theo thứ tự nào.
///
/// Tách khỏi ``AdUnit`` vì hai thứ này đổi vì lý do khác nhau. `AdUnit` là "vị trí đó
/// dùng ad unit id nào, chờ bao lâu"; `AdChain` là "màn đó thử gì trước, gì sau". Đổi
/// thứ tự ưu tiên không phải đụng tới id, và ngược lại.
///
/// Payload, khai thẳng được trên Firebase Remote Config (key `ad_chain_config`):
///
///     {
///       "splash": {
///         "order": ["ads_splash", "ads_splash_inter", "ads_splash_na"],
///         "noAdDelaySeconds": 1.5
///       }
///     }
///
/// Trần thời gian chờ nạp không nằm ở đây — nó ở `timeoutSeconds` của từng vị trí trong
/// `ad_config`. Vị trí banner cũng không: banner là hằng số của màn, xem ``SplashAdPlan``.
public struct AdChain: Codable, Sendable, Hashable {

    /// Chuỗi fallback, xếp theo **thứ tự ưu tiên**: thử từ đầu danh sách, bước nào nạp
    /// được ad thì hiện bước đó và dừng. Rỗng là màn đó không chạy chuỗi nào.
    public var order: [String]

    /// Nán lại thêm bấy nhiêu giây khi **không** bước nào hiện được.
    /// `nil` là dùng mặc định của màn gọi tới.
    public var noAdDelaySeconds: TimeInterval?

    public init(order: [String] = [], noAdDelaySeconds: TimeInterval? = nil) {
        self.order = order
        self.noAdDelaySeconds = noAdDelaySeconds
    }

    /// Decode rộng tay: thiếu field nào cũng không ném. Một chuỗi khai sai chính tả không
    /// được phép làm hỏng cả `ad_chain_config` của các màn khác.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.order = try container.decodeIfPresent([String].self, forKey: .order) ?? []
        self.noAdDelaySeconds = try container.decodeIfPresent(TimeInterval.self, forKey: .noAdDelaySeconds)
    }

    /// Các vị trí thật sự dùng được, đã bỏ khoảng trắng thừa và entry rỗng.
    public var usableOrder: [String] {
        order
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}
