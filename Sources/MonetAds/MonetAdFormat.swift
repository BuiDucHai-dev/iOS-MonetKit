//
//  MonetAdFormat.swift
//  MonetKit
//

import Foundation

/// Loại quảng cáo mà kit hỗ trợ. Mỗi loại có đúng một manager phụ trách.
///
/// Tên có tiền tố `Monet` vì Google Mobile Ads cũng export một type tên `AdFormat`
/// (từ `GADAdFormat`) — app nào import cả hai module sẽ dính ambiguous nếu trùng tên.
public enum MonetAdFormat: String, Codable, Sendable, CaseIterable {
    case appOpen
    case banner
    case interstitial
    case rewarded
    case native
}
