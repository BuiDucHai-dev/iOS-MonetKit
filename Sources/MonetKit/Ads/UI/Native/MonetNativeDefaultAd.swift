//
//  MonetNativeDefaultAd.swift
//  MonetKit
//

import SwiftUI
import GoogleMobileAds

/// Layout của kit cho cả ba dáng native. Đây là **layout duy nhất** — app truyền
/// placement và dáng, kit lo phần vẽ.
///
/// Đổi lại quyền tuỳ biến là ba thứ không bao giờ sai: nhãn "Ad" luôn có, media view
/// luôn là `MediaView` thật của SDK, và mọi asset đều đăng ký đúng outlet — ba lỗi
/// policy hay gặp nhất khi mỗi app tự vẽ một kiểu.
///
/// Toàn bộ màu lấy từ hệ thống nên tự hợp cả light lẫn dark mode. Màu nút CTA theo
/// `.tint` của app.
public struct MonetNativeDefaultAd: View {

    private let context: NativeAdViewContext

    public init(context: NativeAdViewContext) {
        self.context = context
    }

    public var body: some View {
        switch context.style {
        case .size136:    MonetNativeAd320x136(context: context)
        case .size190:    MonetNativeAd320x190(context: context)
        case .size250:    MonetNativeAd320x250(context: context)
        case .fullScreen: MonetNativeFullScreenAd(context: context)
        }
    }
}

// MARK: - Full screen

/// Phủ kín màn hình, dùng thay interstitial. Nút đóng chỉ hiện sau ``MonetNativeFullScreen/closeDelay``.
public struct MonetNativeFullScreenAd: View {

    private let context: NativeAdViewContext

    public init(context: NativeAdViewContext) {
        self.context = context
    }

    public var body: some View {
        MonetNativeAdContainer(ad: context.ad, sizing: .fill) {
            VStack(spacing: 0) {
                header

                Spacer(minLength: 12)

                MonetNativeMediaView()
                    .aspectRatio(mediaAspectRatio, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipShape(.rect(cornerRadius: 16))
                    .padding(.horizontal, 20)

                Spacer(minLength: 12)

                footer
            }
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.background)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            MonetNativeIcon(ad: context.ad, size: 44)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    MonetNativeAdBadge()
                    MonetNativeAdvertiser(ad: context.ad)
                }

                Text(context.ad.headline ?? "")
                    .font(.headline)
                    .lineLimit(2)
                    .monetNativeAsset(.headline)
            }

            Spacer(minLength: 0)
        }
        // Chừa chỗ cho nút đóng mà host vẽ chồng lên góc phải trên — nút không nằm trong
        // layout này được, xem ``SwiftUI/View/monetNativeAdHost()``.
        .padding(.leading, 20)
        .padding(.trailing, 62)
    }

    private var footer: some View {
        VStack(spacing: 12) {
            if let body = context.ad.body {
                Text(body)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .monetNativeAsset(.body)
            }

            MonetNativeCallToAction(ad: context.ad, fillsWidth: true)
        }
        .padding(.horizontal, 20)
    }

    private var mediaAspectRatio: CGFloat {
        let ratio = context.ad.mediaContent.aspectRatio
        return ratio > 0 ? ratio : 1
    }
}

// MARK: - Mảnh dùng chung

/// Nhãn "Ad" bắt buộc theo policy của AdMob. Đây không phải asset đăng ký được, nên
/// không gắn ``SwiftUI/View/monetNativeAsset(_:)``.
public struct MonetNativeAdBadge: View {

    public init() {}

    public var body: some View {
        Text("Ad")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.black)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(.yellow, in: .rect(cornerRadius: 3))
    }
}

public struct MonetNativeAdvertiser: View {

    private let ad: NativeAd

    public init(ad: NativeAd) {
        self.ad = ad
    }

    public var body: some View {
        if let advertiser = ad.advertiser ?? ad.store {
            Text(advertiser)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .monetNativeAsset(ad.advertiser != nil ? .advertiser : .store)
        }
    }
}

public struct MonetNativeIcon: View {

    private let ad: NativeAd
    private let size: CGFloat

    public init(ad: NativeAd, size: CGFloat) {
        self.ad = ad
        self.size = size
    }

    public var body: some View {
        if let image = ad.icon?.image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(.rect(cornerRadius: size * 0.22))
                .monetNativeAsset(.icon)
        }
    }
}

/// Nút CTA. Không có action: cú chạm do SDK xử lý qua ô đăng ký đè lên nút này.
public struct MonetNativeCallToAction: View {

    private let ad: NativeAd
    private let fillsWidth: Bool

    public init(ad: NativeAd, fillsWidth: Bool = false) {
        self.ad = ad
        self.fillsWidth = fillsWidth
    }

    public var body: some View {
        Text(ad.callToAction ?? "Install")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: fillsWidth ? .infinity : nil)
            .background(.tint, in: .capsule)
            .monetNativeAsset(.callToAction)
    }
}

// MARK: - Khung xương

/// Khung xương mặc định, hiện trong lúc chờ ad về.
public struct MonetNativeAdPlaceholder: View {

    private let style: NativeAdStyle

    public init(style: NativeAdStyle) {
        self.style = style
    }

    public var body: some View {
        switch style {
        case .size136:
            // Cùng số đo với ``MonetNativeAd320x136``: media trái, cột chữ + nút phải.
            HStack(spacing: 8) {
                block(width: 120, height: 120, radius: 2)
                VStack(alignment: .leading, spacing: 9) {
                    VStack(alignment: .leading, spacing: 8) {
                        block(width: 100, height: 19, radius: 4)
                        block(height: 32, radius: 4)
                    }
                    block(height: 34, radius: 16)
                }
            }
            .padding(8)

        case .size190:
            // Cùng số đo với ``MonetNativeAd320x190`` để lúc ad về, layout quanh nó không
            // phải giãn ra thêm một nhịp.
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 14) {
                    block(width: 40, height: 40, radius: 8)
                    VStack(alignment: .leading, spacing: 6) {
                        block(width: 180, height: 14, radius: 4)
                        block(width: 240, height: 12, radius: 4)
                    }
                    Spacer(minLength: 0)
                }
                block(height: 120, radius: 0)
                block(height: 40, radius: 20)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

        case .size250:
            // Cùng số đo với ``MonetNativeAd320x250``, kể cả thứ tự: media lên trên.
            VStack(alignment: .leading, spacing: 8) {
                block(height: 142, radius: 0)
                HStack(spacing: 14) {
                    block(width: 40, height: 40, radius: 8)
                    VStack(alignment: .leading, spacing: 6) {
                        block(width: 180, height: 14, radius: 4)
                        block(width: 240, height: 12, radius: 4)
                    }
                    Spacer(minLength: 0)
                }
                block(height: 40, radius: 20)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

        case .fullScreen:
            // Native toàn màn hình không hiện khung xương: lượt hiển thị chỉ bắt đầu khi
            // đã có ad trong tay.
            Color.clear.frame(height: 0)
        }
    }

    private func block(width: CGFloat? = nil, height: CGFloat, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius)
            .fill(.quaternary)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil)
    }
}
