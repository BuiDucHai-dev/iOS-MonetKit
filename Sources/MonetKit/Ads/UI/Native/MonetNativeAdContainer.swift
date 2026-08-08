//
//  MonetNativeAdContainer.swift
//  MonetKit
//

import SwiftUI
import GoogleMobileAds

/// Một ô asset của native ad mà AdMob cần biết vị trí để đếm impression và bắt click.
public enum MonetNativeAsset: String, Sendable, Hashable, CaseIterable {
    case headline
    case body
    case icon
    case image
    case callToAction
    case advertiser
    case price
    case store
    case starRating
}

/// Vị trí từng ô asset, gom từ các `.monetNativeAsset(_:)` bên trong nội dung.
private struct MonetNativeAssetAnchorKey: PreferenceKey {

    static var defaultValue: [MonetNativeAsset: Anchor<CGRect>] { [:] }

    static func reduce(
        value: inout [MonetNativeAsset: Anchor<CGRect>],
        nextValue: () -> [MonetNativeAsset: Anchor<CGRect>]
    ) {
        value.merge(nextValue()) { _, new in new }
    }
}

public extension View {
    /// Khai view này là asset nào của native ad.
    ///
    /// Kit không đọc nội dung view — nó chỉ lấy **khung** của view và dựng một ô trong
    /// suốt đúng chỗ đó để đăng ký với `NativeAdView`. Thiếu khai thì AdMob coi như ad
    /// không hiển thị asset đó: impression vẫn tính nhưng policy có thể tuýt còi.
    ///
    /// Riêng ``MonetNativeAsset/callToAction``: ô trong suốt nằm **đè lên** view của app
    /// và nuốt cú chạm, vì click phải do SDK xử lý. Nên nút CTA cứ vẽ như nút bình thường
    /// nhưng đừng gắn action — action có gắn cũng không chạy.
    func monetNativeAsset(_ asset: MonetNativeAsset) -> some View {
        anchorPreference(key: MonetNativeAssetAnchorKey.self, value: .bounds) { [asset: $0] }
    }
}

/// Cách ``MonetNativeAdContainer`` chọn kích thước.
public enum MonetNativeSizing: Sendable {
    /// Cao đúng bằng nội dung. Dùng cho dáng nhúng trong layout.
    case fitContent
    /// Nhận đúng kích thước mà layout đề nghị. Dùng cho dáng toàn màn hình.
    case fill
}

/// Bọc một bố cục SwiftUI vào `NativeAdView` thật của Google Mobile Ads.
///
/// Đây là chỗ duy nhất trong kit đụng tới `NativeAdView`. App viết layout bằng SwiftUI
/// như bình thường, đánh dấu từng asset bằng ``SwiftUI/View/monetNativeAsset(_:)``, còn
/// việc dựng ô, đăng ký asset view và gán `nativeAd` là của container:
///
///     MonetNativeAdContainer(ad: ctx.ad) {
///         VStack(alignment: .leading) {
///             Text(ctx.ad.headline ?? "").monetNativeAsset(.headline)
///             MonetNativeMediaView()
///             Text(ctx.ad.callToAction ?? "")
///                 .padding()
///                 .background(.tint, in: .capsule)
///                 .monetNativeAsset(.callToAction)
///         }
///     }
///
/// Không bọc container thì ad **không được tính impression** và click không ăn — SDK chỉ
/// nhận ra ad khi nó nằm trong một `NativeAdView` có gán `nativeAd`.
public struct MonetNativeAdContainer<Content: View>: View {

    private let ad: NativeAd
    private let sizing: MonetNativeSizing
    private let content: Content

    @State private var bridge = MonetNativeAdBridge()

    public init(
        ad: NativeAd,
        sizing: MonetNativeSizing = .fitContent,
        @ViewBuilder content: () -> Content
    ) {
        self.ad = ad
        self.sizing = sizing
        self.content = content()
    }

    public var body: some View {
        MonetNativeAdViewRepresentable(ad: ad, sizing: sizing, bridge: bridge) {
            content
                .environment(\.monetNativeAdBridge, bridge)
                .backgroundPreferenceValue(MonetNativeAssetAnchorKey.self) { anchors in
                    GeometryReader { proxy in
                        let frames = anchors.mapValues { proxy[$0] }
                        Color.clear
                            .onAppear { bridge.update(frames: frames) }
                            .onChange(of: frames) { _, new in bridge.update(frames: new) }
                    }
                }
        }
    }
}

/// Ô media của native ad (ảnh hoặc video). Bắt buộc có nếu ad có `mediaContent`.
///
/// Khác các asset khác, media **không** dùng ô trong suốt: nó là `MediaView` thật của
/// SDK, do SDK tự vẽ nội dung. Nên không cần gọi `.monetNativeAsset(.media)` — view này
/// tự đăng ký với container.
public struct MonetNativeMediaView: View {

    @Environment(\.monetNativeAdBridge) private var bridge

    public init() {}

    public var body: some View {
        MonetNativeMediaRepresentable(bridge: bridge)
    }
}

private struct MonetNativeMediaRepresentable: UIViewRepresentable {

    let bridge: MonetNativeAdBridge?

    func makeUIView(context: Context) -> MediaView {
        let view = MediaView()
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        bridge?.register(mediaView: view)
        return view
    }

    func updateUIView(_ uiView: MediaView, context: Context) {
        bridge?.register(mediaView: uiView)
    }

    /// Nhận đúng chỗ layout đề nghị thay vì kích thước nội tại của `MediaView`.
    ///
    /// Bỏ hàm này thì SwiftUI hỏi `MediaView` xem nó muốn to bằng nào, và nó trả về theo
    /// tỉ lệ của media — một ad ảnh dọc sẽ kéo thẻ cao gấp mấy lần thiết kế, tràn ra
    /// ngoài `NativeAdView` và SDK báo "Not all asset views lie inside the native ad
    /// view": ad hiện ra mà không tính impression.
    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: MediaView,
        context: Context
    ) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}

// MARK: - Cầu nối SwiftUI ↔ NativeAdView

private struct MonetNativeAdViewRepresentable<Content: View>: UIViewRepresentable {

    let ad: NativeAd
    let sizing: MonetNativeSizing
    let bridge: MonetNativeAdBridge
    @ViewBuilder let content: () -> Content

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> NativeAdView {
        let adView = NativeAdView()
        adView.backgroundColor = .clear

        let host = UIHostingController(rootView: content())
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        // `safeAreaRegions` rỗng: hosting controller nằm giữa layout của app, không phải
        // ở gốc màn hình — để nó tự chèn safe area thì native ad sẽ thừa padding.
        host.safeAreaRegions = []

        adView.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: adView.topAnchor),
            host.view.leadingAnchor.constraint(equalTo: adView.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: adView.trailingAnchor),
            host.view.bottomAnchor.constraint(equalTo: adView.bottomAnchor)
        ])

        context.coordinator.hostingController = host
        bridge.attach(adView: adView)
        bridge.apply(ad: ad)

        return adView
    }

    func updateUIView(_ uiView: NativeAdView, context: Context) {
        context.coordinator.hostingController?.rootView = content()
        bridge.attach(adView: uiView)
        bridge.apply(ad: ad)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: NativeAdView,
        context: Context
    ) -> CGSize? {
        guard sizing == .fitContent, let host = context.coordinator.hostingController else {
            // `nil` là nhận nguyên kích thước layout đề nghị.
            return nil
        }

        let width = proposal.width ?? UIScreen.main.bounds.width
        let fitted = host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: fitted.height)
    }

    final class Coordinator {
        var hostingController: UIHostingController<Content>?
    }
}

/// Giữ liên kết giữa layout SwiftUI và `NativeAdView` bọc ngoài nó.
///
/// Ba việc: nhớ khung từng asset, dựng ô trong suốt đúng chỗ, và gán `nativeAd` **sau
/// khi** đã đăng ký đủ asset view — gán trước thì SDK đăng ký vào một view rỗng.
@MainActor
final class MonetNativeAdBridge {

    private weak var adView: NativeAdView?
    private weak var mediaView: MediaView?

    private var proxies: [MonetNativeAsset: UIView] = [:]
    private var frames: [MonetNativeAsset: CGRect] = [:]
    private var ad: NativeAd?

    /// Chữ ký của lần gán gần nhất: ad nào, với đúng bộ asset nào.
    ///
    /// Gán `nativeAd` lại mỗi lần layout đổi là bắt SDK đăng ký lại impression liên tục,
    /// nên chỉ gán khi chữ ký đổi. Khung asset xê dịch thì chỉ cần dời ô, không gán lại.
    private var appliedSignature: Int?

    func attach(adView: NativeAdView) {
        guard self.adView !== adView else { return }
        self.adView = adView
        appliedSignature = nil
    }

    func register(mediaView: MediaView) {
        guard self.mediaView !== mediaView else { return }
        self.mediaView = mediaView
        appliedSignature = nil
        applyIfNeeded()
    }

    func update(frames: [MonetNativeAsset: CGRect]) {
        guard self.frames != frames else { return }
        self.frames = frames
        applyIfNeeded()
    }

    func apply(ad: NativeAd) {
        if self.ad !== ad {
            self.ad = ad
            appliedSignature = nil
        }
        applyIfNeeded()
    }

    private func applyIfNeeded() {
        guard let adView, let ad else { return }

        layoutProxies(in: adView)

        var hasher = Hasher()
        hasher.combine(ObjectIdentifier(ad))
        hasher.combine(proxies.keys.sorted { $0.rawValue < $1.rawValue })
        hasher.combine(mediaView != nil)
        let signature = hasher.finalize()

        guard signature != appliedSignature else { return }
        appliedSignature = signature

        adView.headlineView = proxies[.headline]
        adView.bodyView = proxies[.body]
        adView.iconView = proxies[.icon]
        adView.imageView = proxies[.image]
        adView.callToActionView = proxies[.callToAction]
        adView.advertiserView = proxies[.advertiser]
        adView.priceView = proxies[.price]
        adView.storeView = proxies[.store]
        adView.starRatingView = proxies[.starRating]
        adView.mediaView = mediaView

        // Gán cuối cùng: đây là lệnh làm SDK gắn gesture và bắt đầu đếm impression.
        adView.nativeAd = ad
    }

    /// Dựng, dời, và bỏ ô trong suốt theo khung mới nhất.
    private func layoutProxies(in adView: NativeAdView) {
        for (asset, frame) in frames {
            let proxy = proxies[asset] ?? makeProxy(for: asset)
            proxies[asset] = proxy
            proxy.frame = frame
            if proxy.superview !== adView {
                // Thêm sau hosting view nên luôn nằm trên cùng — ô CTA phải bắt được
                // cú chạm trước layout của app.
                adView.addSubview(proxy)
            }
        }

        for (asset, proxy) in proxies where frames[asset] == nil {
            proxy.removeFromSuperview()
            proxies[asset] = nil
        }
    }

    private func makeProxy(for asset: MonetNativeAsset) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isOpaque = false
        // Mọi ô đều tắt tương tác, kể cả CTA. Cú chạm do gesture mà SDK gắn lên
        // `NativeAdView` xử lý; ô nào bật tương tác sẽ nuốt mất cú chạm trước khi tới đó,
        // và SDK báo thẳng: "User interactions must be disabled on the asset view to
        // enable click handling."
        view.isUserInteractionEnabled = false
        return view
    }
}

private struct MonetNativeAdBridgeKey: EnvironmentKey {
    static let defaultValue: MonetNativeAdBridge? = nil
}

extension EnvironmentValues {
    var monetNativeAdBridge: MonetNativeAdBridge? {
        get { self[MonetNativeAdBridgeKey.self] }
        set { self[MonetNativeAdBridgeKey.self] = newValue }
    }
}
