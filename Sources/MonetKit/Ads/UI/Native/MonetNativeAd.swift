//
//  MonetNativeAd.swift
//  MonetKit
//

import SwiftUI

/// Chỗ đặt native ad trong layout.
///
/// Cả vòng đời nằm trong view: nạp lúc hiện lên, lấy ad khỏi kho, trả ad về kho lúc rời
/// màn hình, và đổi sang ad mới khi manager nạp được lứa mới. App không phải gọi
/// `load` / `take` / `release` bằng tay.
///
/// Layout của cả ba dáng nằm sẵn trong kit (``MonetNativeDefaultAd``). Dáng lấy từ
/// `nativeStyle` của chính placement đó; truyền `style:` chỉ khi cần đè cứng tại một chỗ.
///
/// **Chỗ đặt chỉ thu về 0 chiều cao khi vị trí bị tắt hẳn**: chưa khai trong `ad_config`,
/// `enable: false`, hoặc user đã mua premium. Còn lại — đang nạp, hay nạp hỏng — đều giữ
/// khung xương đúng chiều cao, để layout quanh nó không co ra co vào theo từng lần nạp.
public struct MonetNativeAd: View {

    private let placement: String
    private let styleOverride: NativeAdStyle?

    @State private var cached: CachedNativeAd?

    /// Vị trí đã phát ra ``cached``. Khác `placement` nghĩa là chỗ gọi vừa đổi vị trí.
    @State private var loadedPlacement: String?

    public init(placement: String, style: NativeAdStyle? = nil) {
        self.placement = placement
        self.styleOverride = style
    }

    private var manager: NativeAdManager? { MonetAds.shared.native(placement) }

    private var unit: AdUnit? { MonetAds.shared.unit(for: placement) }

    private var style: NativeAdStyle {
        styleOverride ?? unit?.resolvedNativeStyle ?? .size190
    }

    public var body: some View {
        Group {
            if let manager {
                body(for: manager)
            }
        }
        .task(id: placement) { await loadIfNeeded() }
        .onDisappear { teardown() }
        .onChange(of: manager?.hasFreshAd ?? false) { _, hasFresh in
            if hasFresh { swapToFreshAd() }
        }
    }

    @ViewBuilder
    private func body(for manager: NativeAdManager) -> some View {
        if let cached {
            MonetNativeDefaultAd(
                context: NativeAdViewContext(
                    ad: cached.ad,
                    placement: placement,
                    style: style
                )
            )
            .onAppear { manager.resumeRefresh() }
        } else {
            // Chưa có ad thì giữ khung xương, kể cả khi lần nạp vừa rồi hỏng: lần sau có
            // thể mang ad về, và layout quanh chỗ này không được co ra co vào theo đó.
            MonetNativeAdPlaceholder(style: style)
        }
    }

    // MARK: - Vòng đời ad

    private func loadIfNeeded() async {
        // Cùng một view mà chỗ gọi đổi `placement` (đổi trang onboarding chẳng hạn):
        // `onDisappear` không chạy vì view vẫn còn, nên phải tự dọn ở đây. Bỏ qua bước
        // này thì `cached` giữ ad của vị trí cũ, view hiện nhầm quảng cáo, và ad đó
        // không bao giờ được trả về kho.
        if loadedPlacement != placement {
            releaseCached(to: loadedPlacement)
            loadedPlacement = placement
        }

        guard let manager else { return }

        // Kho còn ad thì lấy ra luôn, khỏi chờ một vòng mạng.
        takeIfPossible(from: manager)
        if cached != nil { return }

        _ = await manager.load()
        takeIfPossible(from: manager)
    }

    private func takeIfPossible(from manager: NativeAdManager) {
        guard cached == nil else { return }
        cached = manager.take()
    }

    /// Manager vừa nạp xong lứa mới: đổi sang ad chưa ai xem, trả ad cũ về kho.
    ///
    /// Lấy ad mới **trước** rồi mới trả ad cũ — trả trước thì chính ad cũ lại lọt vào
    /// vòng fallback và được chọn lại.
    private func swapToFreshAd() {
        guard let manager, let fresh = manager.take() else { return }
        if let cached { manager.release(cached) }
        cached = fresh
    }

    private func teardown() {
        releaseCached(to: loadedPlacement)
        loadedPlacement = nil
    }

    /// Trả ad về **đúng kho đã phát nó ra**, chứ không phải kho của `placement` hiện tại
    /// — lúc chỗ gọi vừa đổi placement thì hai kho đó là hai kho khác nhau.
    private func releaseCached(to placement: String?) {
        defer { cached = nil }

        guard let placement, let manager = MonetAds.shared.native(placement) else { return }
        if let cached { manager.release(cached) }
        manager.pauseRefresh()
    }
}
