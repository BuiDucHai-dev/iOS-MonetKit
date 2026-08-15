//
//  MonetAds.swift
//  MonetKit
//

import AppTrackingTransparency
import Foundation
import GoogleMobileAds
import UIKit

#if DEBUG
import AdSupport
import CryptoKit
#endif

/// Cửa vào của tầng quảng cáo: khởi động SDK, giữ danh mục `AdUnit`, và phát ra
/// manager tương ứng cho từng placement.
///
///     await MonetAds.shared.start()
///     AdRemoteConfig.loadAndApply()
///
///     await MonetAds.shared.interstitial("home_inter")?.load()
///     await MonetAds.shared.interstitial("home_inter")?.show()
///
/// Placement chưa khai trong cấu hình, hoặc khai sai format, thì trả `nil` — cùng quy ước
/// với paywall: chỗ nào chưa ai cấu hình thì không có quảng cáo nào tự mọc ra.
@MainActor
@Observable
public final class MonetAds {

    public static let shared = MonetAds()

    private init() {
        observePremium()
    }

    public private(set) var isStarted = false

    /// Danh mục vị trí quảng cáo, khoá theo `placement`.
    public private(set) var units: [String: AdUnit] = [:]

    /// Bảng kịch bản theo màn, khoá là tên màn (`"splash"`, `"resume"`...).
    ///
    /// Tầng quảng cáo chỉ **giữ hộ** bảng này, không đọc nó — nó chỉ biết nạp và hiện
    /// một vị trí. Màn nào chạy chuỗi thì màn đó tự tra; splash tra qua ``SplashAdPlan``.
    public private(set) var chains: [String: AdChain] = [:]

    /// Cấu hình đọc từ đâu. Mặc định là Firebase Remote Config — không đọc file offline.
    ///
    /// Đổi bằng ``configure(source:)``, đừng gán tay — gán không nạp lại cấu hình.
    public private(set) var configSource: AdConfigSource = .remoteConfig

    /// User đã mua premium thì không phát manager nào nữa — cùng quy ước với
    /// `PaywallManager`, nơi premium cũng chặn ngay từ đầu.
    ///
    /// Đặt `false` cho app nào bán premium **không** kèm gỡ quảng cáo.
    public var respectsPremium: Bool = true {
        didSet {
            guard oldValue != respectsPremium else { return }
            discardAllIfSuppressed()
        }
    }

    /// Quảng cáo đang bị chặn vì user là premium.
    public var isSuppressedByPremium: Bool {
        respectsPremium && StoreKitManager.shared.isPremium
    }

    /// Đang có một quảng cáo che kín màn hình: app open, interstitial, rewarded, hoặc
    /// native toàn màn hình.
    ///
    /// ``MonetResumeAds`` đọc cờ này để không chèn thêm ad lúc màn hình đã có một cái —
    /// và quan trọng hơn, để nhận ra lần app quay lại là do người dùng vừa bấm vào quảng
    /// cáo rồi từ App Store trở về, chứ không phải một phiên mới.
    public private(set) var isPresentingFullScreenAd: Bool = false

    /// Đếm chứ không phải cờ bật/tắt: một lượt present có thể chồng lên lượt khác đúng
    /// vào lúc chuyển tiếp, và cờ đơn sẽ tắt sớm ngay giữa lượt còn lại.
    @ObservationIgnored private var presentingCount = 0

    /// Chạy đúng một lần vào lượt present toàn màn hình kế tiếp, ngay lúc ad bắt đầu
    /// phủ màn — cho nơi nào cần log analytics theo *thời điểm hiện* trong khi đang
    /// `await show(...)` (lời gọi đó chỉ trả về khi ad đã đóng). Splash dùng cho
    /// `splash_ad_full_view`. Nổ xong tự gỡ; không ad nào hiện thì nơi đăng ký tự gỡ.
    @ObservationIgnored var onNextFullScreenPresent: (() -> Void)?

    /// Đánh dấu bắt đầu một lượt hiển thị che kín màn hình.
    func beginPresentingFullScreen() {
        presentingCount += 1
        isPresentingFullScreenAd = true
        if let hook = onNextFullScreenPresent {
            onNextFullScreenPresent = nil
            hook()
        }
    }

    /// Đánh dấu kết thúc. Ghép cặp với ``beginPresentingFullScreen()``.
    func endPresentingFullScreen() {
        presentingCount = max(0, presentingCount - 1)
        isPresentingFullScreenAd = presentingCount > 0
    }

    // MARK: - Khoảng cách giữa hai quảng cáo inter / app open

    /// Cấu hình chung của tầng quảng cáo. Đổi bằng ``configure(settings:)``.
    public private(set) var settings = AdSettings()

    public func configure(settings: AdSettings) {
        self.settings = settings
    }

    /// Thời điểm quảng cáo interstitial / app open gần nhất **đóng** — mốc tính
    /// ``AdSettings/interAppOpenIntervalSeconds``.
    @ObservationIgnored private var lastInterAppOpenDismissedAt: Date?

    /// Chưa qua khoảng cách tối thiểu kể từ lần inter / app open trước — hai loại đó
    /// đang phải nằm im. Interval bằng 0 thì không bao giờ chặn.
    public var isInInterAppOpenCooldown: Bool {
        let interval = settings.interAppOpenIntervalSeconds
        guard interval > 0, let last = lastInterAppOpenDismissedAt else { return false }
        return Date().timeIntervalSince(last) < interval
    }

    /// Một inter / app open vừa đóng — làm mới đồng hồ. `FullScreenAdCore` gọi.
    func markInterAppOpenDismissed() {
        lastInterAppOpenDismissedAt = Date()
    }

    @ObservationIgnored private var interstitials: [String: InterstitialAdManager] = [:]
    @ObservationIgnored private var appOpens: [String: AppOpenAdManager] = [:]
    @ObservationIgnored private var rewardeds: [String: RewardedAdManager] = [:]
    @ObservationIgnored private var banners: [String: BannerAdManager] = [:]
    @ObservationIgnored private var natives: [String: NativeAdManager] = [:]

    // MARK: - Khởi động

    @ObservationIgnored private var startTask: Task<Void, Never>?

    /// Khởi động Google Mobile Ads SDK. Gọi một lần lúc launch, càng sớm càng tốt.
    ///
    /// Gọi lại nhiều lần là no-op, và **gọi song song cũng an toàn**: mọi lượt gọi cùng
    /// chờ đúng một lượt khởi động. Cần vậy vì app hay bắn `start()` ở `init` rồi splash
    /// lại `await` một lượt nữa — hai lượt cùng chạy sẽ hiện hộp thoại ATT hai lần.
    public func start() async {
        if let startTask {
            await startTask.value
            return
        }

        let task = Task { await performStart() }
        startTask = task
        await task.value
    }

    private func performStart() async {
        guard !isStarted else { return }

        // Xin ATT **trước** khi khởi động SDK: quyết định của người dùng có ngay từ
        // request đầu tiên, không phải đợi lần chạy sau mới có IDFA.
        await requestTrackingAuthorizationIfNeeded()

        #if DEBUG
        // Máy thật nhận test ad với ad unit thật — simulator được SDK tự coi là test
        // device, còn máy thật phải khai ID. ID trong log "<Google> To get test ads..."
        // chỉ là MD5 của IDFA (IDFA bị chặn thì SDK rơi về IDFV), nên tự tính và tự
        // đăng ký cả hai — khỏi chép tay từ log, và không đổi ID mỗi lần cài lại app.
        MobileAds.shared.requestConfiguration.testDeviceIdentifiers = Self.debugTestDeviceIdentifiers
        #endif
        _ = await MobileAds.shared.start()
        isStarted = true
    }

    /// Bật/tắt hộp thoại App Tracking Transparency. Tắt thì kit không xin gì, app tự lo.
    public var requestsTrackingAuthorization: Bool = true

    /// Xin quyền theo dõi (IDFA). Trả về ngay nếu người dùng đã trả lời từ lần trước —
    /// iOS chỉ hiện hộp thoại đúng một lần trong đời cài đặt.
    ///
    /// Hai ràng buộc của iOS, thiếu cái nào cũng thành "gọi mà không thấy gì":
    ///
    /// - `NSUserTrackingUsageDescription` phải có trong `Info.plist` của app. Thiếu key
    ///   thì hộp thoại không hiện và App Store từ chối bản build.
    /// - App phải đang ở trạng thái `.active`. Gọi lúc còn `.inactive` (ngay lúc launch,
    ///   hoặc trong lúc splash đang chuyển màn) thì hộp thoại không lên và hệ thống trả
    ///   `.denied` **vĩnh viễn** — mất IDFA cả đời cài đặt đó. Nên chờ active trước.
    private func requestTrackingAuthorizationIfNeeded() async {
        guard requestsTrackingAuthorization else { return }
        guard ATTrackingManager.trackingAuthorizationStatus == .notDetermined else { return }

        await waitUntilApplicationIsActive()
        _ = await ATTrackingManager.requestTrackingAuthorization()
    }

    /// Chờ tới lúc app thật sự `.active`. Bỏ cuộc sau `trackingAuthorizationActiveTimeout`
    /// để không giữ luôn `start()` — quá giờ thì bỏ lượt xin này, lần chạy sau xin lại
    /// (trạng thái vẫn còn `.notDetermined` nên không mất gì).
    private func waitUntilApplicationIsActive() async {
        guard UIApplication.shared.applicationState != .active else { return }

        let deadline = Date().addingTimeInterval(Self.trackingAuthorizationActiveTimeout)
        while UIApplication.shared.applicationState != .active, Date() < deadline {
            try? await Task.sleep(nanoseconds: 100 * 1_000_000)
        }
    }

    private static let trackingAuthorizationActiveTimeout: TimeInterval = 5

    #if DEBUG
    /// MD5 của IDFA và IDFV — đúng giá trị SDK in ra ở log "<Google> To get test ads...".
    ///
    /// ATT chưa cho phép thì IDFA toàn số 0, SDK dùng IDFV thay; đăng ký cả hai nên
    /// trường hợp nào cũng khớp. IDFV đổi khi xoá app cài lại (hết app cùng vendor),
    /// nhưng vì tính lại mỗi lần chạy nên không phải cập nhật gì bằng tay.
    private static var debugTestDeviceIdentifiers: [String] {
        var raw = [ASIdentifierManager.shared().advertisingIdentifier.uuidString]
        if let vendorID = UIDevice.current.identifierForVendor?.uuidString {
            raw.append(vendorID)
        }
        return raw.map { id in
            Insecure.MD5.hash(data: Data(id.utf8))
                .map { String(format: "%02x", $0) }
                .joined()
        }
    }
    #endif

    // MARK: - Danh mục

    /// Nạp hoặc cập nhật danh mục vị trí quảng cáo.
    ///
    /// Vị trí nào có bất kỳ thay đổi nào (danh sách id, timeout, chu kỳ nạp lại, cờ bật)
    /// thì manager cũ bị bỏ, lần gọi sau dựng manager mới theo cấu hình mới.
    public func configure(units newUnits: [AdUnit]) {
        for unit in newUnits {
            if let existing = units[unit.placement], existing != unit {
                invalidateManagers(for: unit.placement)
            }
            units[unit.placement] = unit
        }
    }

    public func unit(for placement: String) -> AdUnit? {
        units[placement]
    }

    /// Nạp hoặc cập nhật bảng kịch bản. Thay từng khoá, không xoá khoá cũ không có
    /// trong payload mới — cùng quy ước với ``configure(units:)``.
    public func configure(chains newChains: [String: AdChain]) {
        for (key, chain) in newChains {
            chains[key] = chain
        }
    }

    /// Kịch bản của một màn. `nil` khi màn đó chưa khai trong `ad_chain_config`.
    public func chain(for screen: String) -> AdChain? {
        chains[screen]
    }

    /// Chọn nguồn cấu hình rồi nạp luôn. Gọi một lần lúc launch.
    ///
    ///     MonetAds.shared.configure()                      // Firebase Remote Config (mặc định)
    ///     MonetAds.shared.configure(source: .kitFile)      // file của kit, chỉ cho lúc dev
    ///
    /// Nguồn `.remoteConfig` thì lần nạp ở đây chỉ lấy được default đã đăng ký; cấu hình
    /// thật về sau khi fetch xong, và splash tự gọi ``reloadConfig()`` lúc đó.
    @discardableResult
    public func configure(source: AdConfigSource = .remoteConfig) -> Bool {
        configSource = source
        return reloadConfig()
    }

    /// Nạp lại toàn bộ cấu hình từ ``configSource``.
    ///
    /// Nguồn Remote Config thì phải gọi **sau** khi fetch xong. Nguồn file thì gọi lúc
    /// nào cũng được, kể cả ngay trong `init` của app.
    @discardableResult
    public func reloadConfig() -> Bool {
        let file: AdConfigFile?

        switch configSource {
        case .remoteConfig:
            configure(units: AdRemoteConfig.current)
            configure(chains: AdRemoteConfig.currentChains)
            configure(settings: AdRemoteConfig.currentSettings)
            return true

        case .kitFile:
            file = AdConfigFile.loadFromKit()

        case .appFile(let name):
            file = AdConfigFile.load(name: name, bundle: .main)
        }

        guard let file else { return false }
        configure(units: file.units)
        configure(chains: file.chains)
        configure(settings: file.settings)
        return true
    }

    private func invalidateManagers(for placement: String) {
        interstitials[placement] = nil
        appOpens[placement] = nil
        rewardeds[placement] = nil
        banners[placement] = nil
        natives[placement] = nil
    }

    /// Nhả ad đang giữ ở một vị trí trước khi bỏ manager.
    private func discardManagers(for placement: String) {
        interstitials[placement]?.discard()
        appOpens[placement]?.discard()
        rewardeds[placement]?.discard()
        banners[placement]?.discard()
        natives[placement]?.discard()
    }

    /// Cấu hình dùng được cho placement này, đúng format yêu cầu. `nil` nếu user đã
    /// premium, hoặc placement chưa khai, bị tắt, không có id nào, hoặc khai nhầm loại.
    private func usableUnit(_ placement: String, _ format: MonetAdFormat) -> AdUnit? {
        guard !isSuppressedByPremium else { return nil }
        guard let unit = units[placement], unit.format == format, unit.isUsable else { return nil }
        return unit
    }

    // MARK: - Premium

    /// Theo dõi `StoreKitManager.isPremium` để gỡ quảng cáo ngay lúc mua xong, không đợi
    /// tới lần vào màn kế tiếp. `withObservationTracking` chỉ bắn đúng một lần nên phải
    /// tự đăng ký lại sau mỗi thay đổi.
    private func observePremium() {
        withObservationTracking {
            _ = StoreKitManager.shared.isPremium
        } onChange: {
            Task { @MainActor [weak self] in
                self?.discardAllIfSuppressed()
                self?.observePremium()
            }
        }
    }

    /// Vừa thành premium: bỏ hết ad đang giữ và gỡ manager khỏi cache, để không còn
    /// ad nào nằm chờ trong bộ nhớ. Nơi nào còn giữ tham chiếu manager cũ thì lần hỏi
    /// `MonetAds` kế tiếp sẽ nhận `nil` — quy ước là hỏi lại kit mỗi lần cần quảng cáo.
    private func discardAllIfSuppressed() {
        guard isSuppressedByPremium else { return }

        interstitials.values.forEach { $0.discard() }
        appOpens.values.forEach { $0.discard() }
        rewardeds.values.forEach { $0.discard() }
        banners.values.forEach { $0.discard() }
        natives.values.forEach { $0.discard() }

        interstitials = [:]
        appOpens = [:]
        rewardeds = [:]
        banners = [:]
        natives = [:]
    }

    // MARK: - Manager theo placement

    public func interstitial(_ placement: String) -> InterstitialAdManager? {
        guard let unit = usableUnit(placement, .interstitial) else { return nil }
        if let existing = interstitials[placement] { return existing }
        let manager = InterstitialAdManager(unit: unit)
        interstitials[placement] = manager
        return manager
    }

    public func appOpen(_ placement: String) -> AppOpenAdManager? {
        guard let unit = usableUnit(placement, .appOpen) else { return nil }
        if let existing = appOpens[placement] { return existing }
        let manager = AppOpenAdManager(unit: unit)
        appOpens[placement] = manager
        return manager
    }

    public func rewarded(_ placement: String) -> RewardedAdManager? {
        guard let unit = usableUnit(placement, .rewarded) else { return nil }
        if let existing = rewardeds[placement] { return existing }
        let manager = RewardedAdManager(unit: unit)
        rewardeds[placement] = manager
        return manager
    }

    public func banner(_ placement: String) -> BannerAdManager? {
        guard let unit = usableUnit(placement, .banner) else { return nil }
        if let existing = banners[placement] { return existing }
        let manager = BannerAdManager(unit: unit)
        banners[placement] = manager
        return manager
    }

    public func native(_ placement: String) -> NativeAdManager? {
        guard let unit = usableUnit(placement, .native) else { return nil }
        if let existing = natives[placement] { return existing }
        let manager = NativeAdManager(unit: unit)
        natives[placement] = manager
        return manager
    }
}
