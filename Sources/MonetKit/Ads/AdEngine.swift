//
//  AdEngine.swift
//  MonetKit
//

import UIKit
import Combine

/// Quản lý trung tâm cho tất cả các Ad Provider và Placements trong MonetKit.
/// Hỗ trợ đăng ký nhiều Ad Network (Google, AppLovin, Pangle...) và tự động chạy Waterfall theo thứ tự ưu tiên.
@MainActor
public final class AdEngine: ObservableObject {
    public static let shared = AdEngine()

    /// Danh sách các Provider đã được ứng dụng đăng ký
    private var providers: [AdNetwork: AdProvider] = [:]

    /// Danh sách các Placement cấu hình trong app (có thể cập nhật từ Remote Config)
    @Published public private(set) var placements: [String: AdPlacement] = [:]

    private init() {}

    // MARK: - Registration & Configuration

    /// Đăng ký 1 Ad Provider vào Engine
    public func register(provider: AdProvider) {
        providers[provider.network] = provider
    }

    /// Khởi tạo đồng loạt tất cả các Provider đã đăng ký
    public func initializeAllProviders() async {
        await withTaskGroup(of: Void.self) { group in
            for provider in providers.values {
                group.addTask {
                    _ = await provider.initialize()
                }
            }
        }
    }

    /// Cập nhật hoặc thêm mới cấu hình Placements (VD: nạp từ Remote Config hoặc Local Default)
    public func configure(placements: [AdPlacement]) {
        for placement in placements {
            self.placements[placement.id] = placement
        }
    }

    /// Lấy cấu hình placement theo ID
    public func placement(for id: String) -> AdPlacement? {
        return placements[id]
    }

    /// Placement đầu tiên thuộc một format, dùng khi nơi gọi chỉ biết loại quảng cáo
    /// mình cần chứ không biết ID — ví dụ màn Splash cần "một cái App Open Ad nào đó".
    /// Sắp theo ID để kết quả ổn định giữa các lần chạy.
    public func firstPlacement(format: AdFormat) -> AdPlacement? {
        placements.values
            .filter { $0.format == format }
            .min { $0.id < $1.id }
    }

    // MARK: - Ad Loading & Presentation (Waterfall Logic)

    /// Load quảng cáo cho 1 placement theo thứ tự ưu tiên `networkPriority`
    /// - Parameter placementID: ID vị trí quảng cáo
    /// - Returns: `true` nếu có ít nhất 1 mạng load thành công, `false` nếu tất cả thất bại.
    @discardableResult
    public func loadAd(for placementID: String) async -> Bool {
        guard let placement = placements[placementID] else {
            print("[AdEngine] Placement ID '\(placementID)' chưa được cấu hình.")
            return false
        }

        // Lấy danh sách thứ tự ưu tiên của placement
        let priorityList = placement.networkPriority

        if priorityList.isEmpty {
            print("[AdEngine] Placement '\(placementID)' không có mạng quảng cáo nào trong networkPriority.")
            return false
        }

        // Chạy qua từng mạng theo thứ tự ưu tiên (Waterfall)
        for network in priorityList {
            guard let provider = providers[network] else {
                print("[AdEngine] Provider cho mạng '\(network.rawValue)' chưa được đăng ký. Bỏ qua...")
                continue
            }

            guard let adUnitID = placement.adUnitID(for: network), !adUnitID.isEmpty else {
                print("[AdEngine] Không tìm thấy AdUnitID cho mạng '\(network.rawValue)' ở placement '\(placementID)'. Bỏ qua...")
                continue
            }

            print("[AdEngine] Thử load ad từ mạng '\(network.rawValue)' cho placement '\(placementID)'...")
            let success = await provider.loadAd(placement: placement, adUnitID: adUnitID)
            if success {
                print("[AdEngine] Load ad THÀNH CÔNG từ mạng '\(network.rawValue)' cho placement '\(placementID)'.")
                return true
            } else {
                print("[AdEngine] Load ad THẤT BẠI từ mạng '\(network.rawValue)'. Đang thử mạng tiếp theo...")
            }
        }

        print("[AdEngine] Tất cả các mạng trong waterfall cho placement '\(placementID)' đều thất bại.")
        return false
    }

    /// Kiểm tra xem placement có quảng cáo đã sẵn sàng chưa
    public func isAdReady(for placementID: String) -> Bool {
        guard let placement = placements[placementID] else { return false }
        for network in placement.networkPriority {
            if let provider = providers[network], provider.isAdReady(placement: placement) {
                return true
            }
        }
        return false
    }

    /// Hiển thị quảng cáo cho placement, tự tìm `UIViewController` đang ở trên cùng.
    /// Dùng cho app SwiftUI thuần — nơi gọi không cần biết tới UIKit.
    @discardableResult
    public func showAd(for placementID: String) async -> Bool {
        guard let presenter = MonetPresenter.topViewController() else {
            print("[AdEngine] Không tìm thấy view controller để hiển thị ad cho placement '\(placementID)'.")
            return false
        }
        return await showAd(for: placementID, from: presenter)
    }

    /// Hiển thị quảng cáo cho placement theo thứ tự ưu tiên khả dụng
    @discardableResult
    public func showAd(for placementID: String, from viewController: UIViewController) async -> Bool {
        guard let placement = placements[placementID] else {
            print("[AdEngine] Placement ID '\(placementID)' chưa được cấu hình.")
            return false
        }

        for network in placement.networkPriority {
            guard let provider = providers[network] else { continue }
            if provider.isAdReady(placement: placement) {
                print("[AdEngine] Hiển thị ad từ mạng '\(network.rawValue)' cho placement '\(placementID)'...")
                return await provider.showAd(placement: placement, from: viewController)
            }
        }

        print("[AdEngine] Không có ad nào sẵn sàng để hiển thị cho placement '\(placementID)'.")
        return false
    }
}
