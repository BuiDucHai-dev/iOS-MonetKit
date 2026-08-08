//
//  MonetNativeAd.swift
//  MonetKit
//

import SwiftUI

public struct MonetNativeAd: View {

    private let placement: String
    private let styleOverride: NativeAdStyle?

    /// Nạp hỏng thì thu về 0 chiều cao thay vì giữ khung xương trống.
    private let collapsesOnFailure: Bool

    @State private var cached: CachedNativeAd?
    @State private var didFinishFirstLoad = false

    /// Vị trí đã phát ra ``cached``. Khác `placement` nghĩa là chỗ gọi vừa đổi vị trí.
    @State private var loadedPlacement: String?

    public init(
        placement: String,
        style: NativeAdStyle? = nil,
        collapsesOnFailure: Bool = true
    ) {
        self.placement = placement
        self.styleOverride = style
        self.collapsesOnFailure = false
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
        } else if !didFinishFirstLoad || manager.isLoading || !collapsesOnFailure {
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
            didFinishFirstLoad = false
            loadedPlacement = placement
        }

        guard let manager else { return }

        // Kho còn ad thì lấy ra luôn, khỏi chờ một vòng mạng.
        takeIfPossible(from: manager)
        if cached != nil { return }

        _ = await manager.load()
        didFinishFirstLoad = true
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
