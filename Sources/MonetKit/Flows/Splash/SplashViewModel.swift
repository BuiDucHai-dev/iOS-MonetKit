//
//  SplashViewModel.swift
//  MonetKit
//

import Foundation
import Combine

/// Main ViewModel chịu trách nhiệm quản lý toàn bộ vòng đời và logic khởi chạy màn Splash.
/// Đã được đóng gói hoàn toàn tách biệt khỏi giao diện (UI Decoupled).
@MainActor
public final class SplashViewModel: ObservableObject {
    @Published public private(set) var state: SplashState = .idle

    /// Bật lên khi `RemoteConfigService.configure` chạy xong — kể cả khi fetch thất bại
    /// và chỉ còn giá trị mặc định. Từ lúc này app đọc Remote Config là có dữ liệu.
    /// Bật trước khi StoreKit bắt đầu nạp catalog, vì catalog lấy id từ chính Remote Config.
    @Published public private(set) var didLoadRemoteConfig = false

    public let config: SplashFlowConfig

    private var didFinishLoading = false

    public init(config: SplashFlowConfig = SplashFlowConfig()) {
        self.config = config
    }

    /// Khởi chạy chuỗi tác vụ Splash: Remote Config trước, rồi StoreKit và preload
    /// App Open Ad chạy song song — cả hai đều lấy cấu hình từ Remote Config.
    /// Splash kết thúc ngay khi mọi tác vụ xong, hoặc khi chạm `config.timeoutMilliseconds`
    /// — tuỳ cái nào đến trước.
    /// - Parameter defaultsRemoteConfig: Cấu hình mặc định cho Remote Config (nếu có)
    public func startSplashSequence(defaultsRemoteConfig: [String: NSObject]? = nil) {
        guard state == .idle else { return }

        state = .loading

        // Timeout guard: chạy song song, hết giờ là đóng splash dù task còn dở.
        let timeoutTask = Task { [config] in
            let nanoseconds = UInt64(max(0, config.timeoutMilliseconds)) * 1_000_000
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard !Task.isCancelled else { return }
            await self.finishLoadingSequence()
        }

        Task {
            await runLoadingTasks(defaultsRemoteConfig: defaultsRemoteConfig)
            timeoutTask.cancel()
            await finishLoadingSequence()
        }
    }

    private func runLoadingTasks(defaultsRemoteConfig: [String: NSObject]?) async {
        // Remote Config đi trước một mình: cả danh sách product id lẫn cấu hình
        // ad placement đều nằm trong đó, chạy song song là dùng nhầm giá trị cũ.
        await RemoteConfigService.configure(defaults: defaultsRemoteConfig ?? [:])
        markRemoteConfigLoaded()

        await withTaskGroup(of: Void.self) { group in
            // `allIDs` = id compiled-in + id từ Remote Config, đã khử trùng lặp.
            // Fetch hỏng thì `IAPRemoteConfig.current` rơi về `.fallback`, vẫn có id để nạp.
            group.addTask {
                await StoreKitManager.shared.configure(ids: IAPRemoteConfig.current.allIDs)
            }

            // Preload App Open Ad — chỉ khi có placement đăng ký và user chưa mua VIP.
            if let placementID = appOpenPlacementID, !StoreKitManager.shared.isPremium {
                group.addTask {
                    await AdEngine.shared.loadAd(for: placementID)
                }
            }
        }
    }

    /// Placement App Open Ad cho màn splash: lấy cái đầu tiên có format `.appOpen`
    /// đang đăng ký trong `AdEngine`. Không có cái nào thì splash bỏ qua quảng cáo.
    private var appOpenPlacementID: String? {
        AdEngine.shared.firstPlacement(format: .appOpen)?.id
    }

    private func markRemoteConfigLoaded() {
        didLoadRemoteConfig = true
    }

    /// Chốt kết quả loading. Chỉ chạy đúng một lần — ai đến trước (task xong / timeout) thì thắng.
    private func finishLoadingSequence() async {
        guard !didFinishLoading else { return }
        didFinishLoading = true

        // Có ad sẵn sàng và user chưa mua VIP thì hiển thị trước khi vào app
        if let placementID = appOpenPlacementID,
           !StoreKitManager.shared.isPremium,
           AdEngine.shared.isAdReady(for: placementID) {
            state = .adReady
        } else {
            await completeAfterPaywall()
        }
    }

    /// Trình diễn App Open Ad rồi mới tới paywall, rồi mới `.completed`.
    /// `AdEngine` tự lo phần presenter UIKit nên ViewModel không dính gì tới UI.
    public func presentAppOpenAd() async {
        guard let placementID = appOpenPlacementID else {
            await completeAfterPaywall()
            return
        }

        let success = await AdEngine.shared.showAd(for: placementID)
        print("[SplashViewModel] App Open Ad show outcome: \(success)")
        await completeAfterPaywall()
    }

    /// Mở paywall của splash (nếu có khai) rồi mới đóng splash.
    /// Paywall không mở được vì bất cứ lý do gì thì `show` vẫn trả về ngay,
    /// splash không bao giờ kẹt.
    private func completeAfterPaywall() async {
        if let placement = config.paywallPlacement {
            await PaywallManager.shared.show(placement)
        }
        state = .completed
    }

    /// Đánh dấu hoàn tất màn Splash để chuyển vào Main Screen
    public func completeSplash() {
        state = .completed
    }
}
