//
//  AdProvider.swift
//  MonetKit
//

import UIKit

/// Protocol đại diện cho một Ad Network Provider (Google AdMob, AppLovin MAX, Pangle, ...).
/// Các SDK quảng cáo cụ thể sẽ implement protocol này và đăng ký với `AdEngine`.
public protocol AdProvider: AnyObject, Sendable {
    /// Mạng quảng cáo mà provider này chịu trách nhiệm (VD: .google, .appLovin, .pangle)
    var network: AdNetwork { get }

    /// Khởi tạo SDK mạng quảng cáo
    func initialize() async -> Bool

    /// Load quảng cáo cho một placement cụ thể với adUnitID cho trước
    func loadAd(placement: AdPlacement, adUnitID: String) async -> Bool

    /// Kiểm tra quảng cáo của placement này đã sẵn sàng để hiển thị chưa
    func isAdReady(placement: AdPlacement) -> Bool

    /// Hiển thị quảng cáo trên UIViewController chỉ định
    @MainActor
    func showAd(placement: AdPlacement, from viewController: UIViewController) async -> Bool
}
