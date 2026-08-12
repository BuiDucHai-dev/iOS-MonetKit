//
//  MonetResumeAds.swift
//  MonetKit
//

import UIKit

/// Quảng cáo cho lần người dùng quay lại app sau khi rời đi.
///
/// Gắn một lần lúc launch, sau khi đã khai danh mục quảng cáo:
///
///     MonetResumeAds.shared.start()
///
/// Chạy chuỗi khai trong ``ResumeAdPlan`` và **chỉ hiện ad đã nằm sẵn trong kho** — không
/// nạp rồi bắt chờ. App đã hiện ra trước mắt người dùng rồi; chèn một khoảng chờ vào đó
/// là đổi một impression lấy một lần khó chịu.
///
/// Bốn trường hợp bị bỏ qua, xem ``shouldShowOnActivation``.
@MainActor
@Observable
public final class MonetResumeAds {

    public static let shared = MonetResumeAds()

    private init() {}

    /// Khoảng cách tối thiểu giữa hai lần hiện. Mặc định là 0 để hiện mỗi khi quay lại app.
    public var minimumInterval: TimeInterval = 0

    /// Đang chạy — đã gọi ``start()`` và chưa ``stop()``.
    public private(set) var isRunning = false

    /// Đang hiện ad resume. App đọc cờ này để hoãn việc của mình (tự động mở paywall,
    /// điều hướng) cho tới lúc ad đóng.
    public private(set) var isShowing = false

    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var lastShownAt: Date?

    /// Vị trí của lần hiện gần nhất. Ad toàn màn hình chỉ dùng được một lần nên vị trí
    /// này vừa bị nhả khỏi kho — phải nạp lại thì lần sau nó mới còn là một mắt xích.
    @ObservationIgnored private var lastShownPlacement: String?

    /// App đã thật sự xuống nền kể từ lượt active gần nhất chưa.
    ///
    /// `didBecomeActive` một mình không đủ để nhận ra "người dùng quay lại app": nó nổ
    /// cả sau những lượt app **chưa từng rời màn hình** — alert hệ thống (ATT, quyền
    /// thông báo), hộp mua của StoreKit trong paywall, kéo Control Center. Chèn ad vào
    /// những lượt đó là chèn giữa chừng một thao tác — lần đầu từ onboarding vào màn
    /// chính mà dính alert quyền là bị một app open vô cớ. Nên chỉ lượt active có
    /// `didEnterBackground` đứng trước mới được tính.
    @ObservationIgnored private var didEnterBackground = false

    /// Lúc rời app có đang hiện quảng cáo không.
    ///
    /// Đây là cách nhận ra người dùng vừa **bấm vào một quảng cáo** rồi từ App Store hay
    /// Safari quay về: với họ đó là một thao tác liền mạch, chèn thêm ad vào giữa vừa
    /// phiền vừa dễ bị AdMob tính là click không hợp lệ.
    @ObservationIgnored private var wasPresentingAdWhenLeaving = false

    // MARK: - Vòng đời

    /// Bắt đầu theo dõi. Gọi lại nhiều lần là no-op.
    public func start() {
        guard !isRunning else { return }
        isRunning = true

        let center = NotificationCenter.default

        observers.append(
            center.addObserver(
                forName: UIApplication.willResignActiveNotification,
                object: nil,
                queue: .main
            ) { _ in
                MainActor.assumeIsolated { MonetResumeAds.shared.handleWillResignActive() }
            }
        )

        observers.append(
            center.addObserver(
                forName: UIApplication.didEnterBackgroundNotification,
                object: nil,
                queue: .main
            ) { _ in
                MainActor.assumeIsolated { MonetResumeAds.shared.didEnterBackground = true }
            }
        )

        observers.append(
            center.addObserver(
                forName: UIApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { _ in
                MainActor.assumeIsolated { MonetResumeAds.shared.handleDidBecomeActive() }
            }
        )

        preload()
    }

    /// Ngừng theo dõi và gỡ observer.
    public func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        isRunning = false
    }

    /// Chuẩn bị ad cho lần quay lại kế tiếp.
    ///
    /// Gọi ở bốn mốc: lúc ``start()``, sau mỗi lần ``show()``, lúc app sắp xuống nền, và
    /// lúc quay lại mà không hiện gì. Gọi thừa vô hại — `load()` ở tầng dưới thấy còn ad
    /// dùng được là trả về ngay, không bắn request.
    ///
    /// **Ad hết hạn cũng được xử lý ở đây**: `load()` tự bỏ ad quá hạn rồi xin ad mới, nên
    /// một app open nằm quá 4 giờ trong kho sẽ được thay ngay ở mốc gần nhất — không phải
    /// đợi tới lúc người dùng quay lại mới phát hiện là nó đã hỏng.
    ///
    /// Chỉ đụng tới bước đầu và bước vừa hiện, không nạp cả chuỗi: nạp sẵn ba vị trí cho
    /// một lần hiện duy nhất là ba request mà hai trong số đó gần như chắc chắn thừa.
    public func preload() {
        let order = ResumeAdPlan.order

        // Bước đầu là vị trí gần như luôn được dùng — giữ nó luôn sẵn sàng.
        if let first = order.first {
            MonetAds.shared.preload(placement: first)
        }

        // Bước vừa hiện xong: nạp lại để lần sau nó vẫn là một mắt xích dùng được.
        if let lastShownPlacement, lastShownPlacement != order.first {
            MonetAds.shared.preload(placement: lastShownPlacement)
        }
    }

    // MARK: - Sự kiện vòng đời app

    private func handleWillResignActive() {
        wasPresentingAdWhenLeaving = MonetAds.shared.isPresentingFullScreenAd

        // Mốc chuẩn bị tốt nhất trong cả vòng đời: app sắp rời màn hình, và lần quay lại
        // cần ad có sẵn ngay. Cũng là chỗ ad hết hạn được thay trước khi ai kịp thấy.
        preload()
    }

    private func handleDidBecomeActive() {
        // Đọc rồi trả cờ về ngay, kể cả khi lượt này bị bỏ qua vì lý do khác — giữ lại
        // sẽ chặn nhầm cả lần quay lại kế tiếp.
        let cameBackFromAd = wasPresentingAdWhenLeaving
        wasPresentingAdWhenLeaving = false

        // Chưa từng xuống nền thì đây không phải "quay lại app": chỉ là app active lại
        // sau một alert hệ thống, hộp StoreKit, hay chính lần khởi động — xem
        // ``didEnterBackground``. Lần khởi động cũng rơi vào đây nên không cần cờ riêng
        // cho lượt đầu.
        guard didEnterBackground else { return }
        didEnterBackground = false

        guard shouldShowOnActivation(cameBackFromAd: cameBackFromAd) else {
            // Lượt này bỏ qua, nhưng vẫn là dịp để bù ad thiếu hoặc thay ad đã hết hạn.
            preload()
            return
        }

        Task { await show() }
    }

    /// Lượt quay lại này có được chèn quảng cáo không.
    ///
    /// - Quay về từ chính một quảng cáo: không.
    /// - Màn hình đang có ad hoặc paywall che: không, chèn nữa là chồng lớp.
    /// - Chưa qua ``minimumInterval`` từ lần trước: không.
    private func shouldShowOnActivation(cameBackFromAd: Bool) -> Bool {
        guard !cameBackFromAd else { return false }
        guard !isShowing else { return false }
        guard !MonetAds.shared.isPresentingFullScreenAd else { return false }
        guard !PaywallManager.shared.isPaywallShowing else { return false }

        if let lastShownAt, Date().timeIntervalSince(lastShownAt) < minimumInterval {
            return false
        }

        return true
    }

    // MARK: - Hiển thị

    /// Chạy chuỗi resume: thử từng vị trí, dừng ở vị trí đầu tiên hiện được.
    ///
    /// Dùng `showIfReady` chứ không phải `show`: vị trí nào chưa có ad thì bỏ qua ngay,
    /// không nạp và không chờ.
    @discardableResult
    public func show() async -> Bool {
        guard !isShowing else { return false }

        isShowing = true
        defer {
            isShowing = false
            preload()
        }

        for placement in ResumeAdPlan.order {
            if await MonetAds.shared.showIfReady(placement: placement) {
                lastShownAt = Date()
                lastShownPlacement = placement
                return true
            }
        }

        return false
    }
}
