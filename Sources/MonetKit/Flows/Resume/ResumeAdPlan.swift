//
//  ResumeAdPlan.swift
//  MonetKit
//

import Foundation

/// Kịch bản quảng cáo cho lần app quay lại từ nền, đối xứng với ``SplashAdPlan``.
///
/// Khai trên Remote Config trong `ad_chain_config`:
///
///     {
///       "resume": {
///         "order": ["resume_open", "resume_inter", "resume_na"]
///       }
///     }
///
/// `noAdDelaySeconds` không dùng ở đây: splash phải nán lại chờ vì nó đang che màn hình,
/// còn resume thì app đã hiện sẵn — không hiện được ad thì thôi, không giữ ai lại.
@MainActor
public enum ResumeAdPlan {

    public static let chainKey = "resume"

    /// Thứ tự thử, lấy từ Remote Config; chưa khai thì dùng ``defaultOrder``.
    public static var order: [String] {
        guard let chain = MonetAds.shared.chain(for: chainKey), !chain.usableOrder.isEmpty else {
            return defaultOrder
        }
        return chain.usableOrder
    }

    public static let defaultOrder = [
        "resume_open",   // app open — loại đúng nghĩa cho lần quay lại app
        "resume_inter",  // interstitial, lót cho app open
        "resume_na"      // native toàn màn hình, mắt xích cuối
    ]

    /// Kịch bản mặc định dạng ``AdChain``, để app đăng ký làm default cho Remote Config.
    public static var defaultChain: AdChain {
        AdChain(order: defaultOrder)
    }
}
