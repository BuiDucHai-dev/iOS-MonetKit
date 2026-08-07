//
//  MonetNativeAdUI.swift
//  MonetKit
//

import SwiftUI
import GoogleMobileAds

/// Thứ app nhận được để dựng một native ad toàn màn hình.
@MainActor
public struct NativeAdViewContext {

    /// Ad để bind vào `NativeAdView` của app.
    public let ad: NativeAd

    /// Đã hết thời gian bắt buộc xem chưa. App dùng cờ này để ẩn/hiện nút đóng —
    /// kit không vẽ nút hộ vì nút đóng nằm trong bố cục của app.
    public let canClose: Bool

    /// Đóng native full screen và trả điều khiển về cho chỗ đã gọi.
    public let close: () -> Void
}

/// Nơi app cắm giao diện native toàn màn hình vào kit.
///
/// Khai **một lần** lúc launch, cùng chỗ với ``MonetPaywallUI/bind(_:)``:
///
///     MonetNativeAdUI.bind { ctx in
///         MyFullScreenNativeAd(ad: ctx.ad, canClose: ctx.canClose, onClose: ctx.close)
///     }
///
/// Chưa bind mà chuỗi quảng cáo chạy tới bước native thì bước đó bị bỏ qua — kit không
/// tự vẽ native, vì bố cục native là của app.
@MainActor
public enum MonetNativeAdUI {

    private static var builder: ((NativeAdViewContext) -> AnyView)?

    /// Gắn giao diện của app. Gọi lại sẽ thay bộ cũ.
    public static func bind<Content: View>(
        @ViewBuilder _ builder: @escaping (_ context: NativeAdViewContext) -> Content
    ) {
        Self.builder = { AnyView(builder($0)) }
    }

    /// Gỡ giao diện đang gắn (dùng trong test).
    public static func unbind() {
        builder = nil
    }

    public static var isBound: Bool { builder != nil }

    static func view(for context: NativeAdViewContext) -> AnyView? {
        builder?(context)
    }
}

/// Một lượt hiển thị native toàn màn hình.
@MainActor
public struct NativeFullScreenRequest: Identifiable {
    public let id = UUID()
    public let ad: NativeAd
}

/// Điều phối native toàn màn hình: giữ lượt đang hiện, và biến nó thành một lời gọi
/// `await` trả ``AdShowResult`` giống hệt ad toàn màn hình thật.
///
/// Nhờ vậy ``AdChainRunner`` không phải biết native khác gì interstitial — mọi bước
/// trong chuỗi đều trả về cùng một kiểu kết quả.
@MainActor
@Observable
public final class MonetNativeFullScreen {

    public static let shared = MonetNativeFullScreen()

    private init() {}

    /// Thời gian bắt buộc xem trước khi nút đóng hiện ra.
    public var closeDelay: TimeInterval = 3

    /// Lượt đang hiển thị, `nil` là không có gì trên màn.
    public private(set) var current: NativeFullScreenRequest?

    @ObservationIgnored private var continuation: CheckedContinuation<AdShowResult, Never>?

    /// Hiện native toàn màn hình rồi chờ tới lúc người dùng đóng.
    func present(_ cached: CachedNativeAd) async -> AdShowResult {
        guard MonetNativeAdUI.isBound else {
            return .failedToPresent("Chưa gọi MonetNativeAdUI.bind — không có giao diện cho native toàn màn hình.")
        }
        guard continuation == nil else {
            return .failedToPresent("Đang có một native toàn màn hình khác hiển thị.")
        }

        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            self.current = NativeFullScreenRequest(ad: cached.ad)
        }
    }

    /// Đóng lượt đang hiện. Gọi lại lần nữa là no-op — chặn resume continuation hai lần
    /// khi vừa bấm nút đóng vừa có nhánh nào khác gọi tới.
    public func dismiss() {
        guard let continuation else { return }
        self.continuation = nil
        self.current = nil
        continuation.resume(returning: .dismissed(reward: nil))
    }
}

public extension View {
    /// Gắn chỗ hiển thị native toàn màn hình. Đặt ở view gốc của app, cạnh
    /// `.monetPaywallHost()`.
    func monetNativeAdHost() -> some View {
        modifier(NativeFullScreenHostModifier())
    }
}

private struct NativeFullScreenHostModifier: ViewModifier {

    private var presenter: MonetNativeFullScreen { .shared }

    func body(content: Content) -> some View {
        content.overlay {
            if let request = presenter.current {
                NativeFullScreenLayer(request: request)
                    .ignoresSafeArea()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: presenter.current?.id)
    }
}

private struct NativeFullScreenLayer: View {

    let request: NativeFullScreenRequest

    @State private var canClose = false

    private var presenter: MonetNativeFullScreen { .shared }

    var body: some View {
        Group {
            if let view = MonetNativeAdUI.view(for: context) {
                view
            } else {
                // Không có view thì đừng để lượt này kẹt lại: `await present(...)` sẽ
                // treo và chuỗi quảng cáo đứng luôn ở bước native.
                Color.clear.onAppear {
                    print("[MonetNativeFullScreen] MonetNativeAdUI.bind chưa trả view — tự đóng.")
                    presenter.dismiss()
                }
            }
        }
        .task(id: request.id) {
            canClose = false
            let delay = max(0, presenter.closeDelay)
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            canClose = true
        }
    }

    private var context: NativeAdViewContext {
        NativeAdViewContext(
            ad: request.ad,
            canClose: canClose,
            close: { presenter.dismiss() }
        )
    }
}
