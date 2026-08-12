//
//  MonetNativeFullScreen.swift
//  MonetKit
//

import SwiftUI
import GoogleMobileAds

/// Một lượt hiển thị native toàn màn hình.
@MainActor
public struct NativeFullScreenRequest: Identifiable {
    public let id = UUID()
    public let ad: NativeAd
    public let placement: String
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
    func present(_ cached: CachedNativeAd, placement: String) async -> AdShowResult {
        guard continuation == nil else {
            return .failedToPresent("Đang có một native toàn màn hình khác hiển thị.")
        }
        guard !MonetAds.shared.isPresentingFullScreenAd else {
            return .failedToPresent("Đang có một quảng cáo toàn màn hình khác hiển thị.")
        }
        guard !PaywallManager.shared.isPaywallShowing else {
            return .failedToPresent("Paywall đang hiển thị.")
        }

        MonetAds.shared.beginPresentingFullScreen()

        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            self.current = NativeFullScreenRequest(ad: cached.ad, placement: placement)
        }
    }

    /// Đóng lượt đang hiện. Gọi lại lần nữa là no-op — chặn resume continuation hai lần
    /// khi vừa bấm nút đóng vừa có nhánh nào khác gọi tới.
    public func dismiss() {
        guard let continuation else { return }
        self.continuation = nil
        self.current = nil
        MonetAds.shared.endPresentingFullScreen()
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

    private var ads: MonetAds { .shared }

    func body(content: Content) -> some View {
        content
            // Tấm chắn trắng phủ kín UI app trong lúc có ad toàn màn hình — che banner /
            // native đang nhúng trong layout để không dính lỗi policy "ad đè ad".
            //
            // Nằm **trên** UI app nhưng **dưới** view controller mà SDK present, nên chỉ
            // che nội dung phía sau chứ không che chính quảng cáo. Với native toàn màn
            // hình, tấm chắn nằm dưới ``NativeFullScreenLayer`` ở overlay kế tiếp.
            .overlay {
                if ads.isPresentingFullScreenAd {
                    Color.white
                        .ignoresSafeArea()
                        .transition(.opacity)
                }
            }
            .overlay {
                if let request = presenter.current {
                    NativeFullScreenLayer(request: request)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: ads.isPresentingFullScreenAd)
            .animation(.easeInOut(duration: 0.2), value: presenter.current?.id)
    }
}

/// Xếp nút đóng **chồng lên trên** layout ad, không lồng vào trong nó.
///
/// Nút đóng bắt buộc phải nằm ngoài `NativeAdView`: SDK gắn gesture nhận click lên toàn
/// bộ view đó, nên nút nằm bên trong sẽ không bao giờ nhận được cú chạm — bấm vào chỉ mở
/// trang quảng cáo. Vì vậy vị trí nút do host quyết định, layout không vẽ nút.
private struct NativeFullScreenLayer: View {

    let request: NativeFullScreenRequest

    @State private var canClose = false

    private var presenter: MonetNativeFullScreen { .shared }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            MonetNativeDefaultAd(context: context)
                .ignoresSafeArea()

            closeButton
                .padding(.trailing, 16)
                .padding(.top, 8)
        }
        .task(id: request.id) {
            canClose = false
            let delay = max(0, presenter.closeDelay)
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            canClose = true
        }
    }

    /// Giữ nguyên chỗ từ đầu, chỉ đổi độ mờ — không thì layout nhảy một nhịp đúng lúc nút
    /// hiện ra.
    private var closeButton: some View {
        Button(action: presenter.dismiss) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
                .background(.background.secondary, in: .circle)
        }
        .opacity(canClose ? 1 : 0)
        .disabled(!canClose)
        .accessibilityLabel("Đóng quảng cáo")
        .accessibilityHidden(!canClose)
    }

    private var context: NativeAdViewContext {
        NativeAdViewContext(
            ad: request.ad,
            placement: request.placement,
            style: .fullScreen,
            canClose: canClose,
            close: { presenter.dismiss() }
        )
    }
}
