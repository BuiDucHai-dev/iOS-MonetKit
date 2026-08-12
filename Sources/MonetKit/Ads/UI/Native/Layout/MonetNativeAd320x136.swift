//
//  MonetNativeAd320x136.swift
//  MonetKit
//

import SwiftUI

/// Dáng ``NativeAdStyle/size136``: banner ngang — ô media 120×120 bên trái, khối chữ và
/// nút CTA chạy hết cột phải. Cao 136.
///
/// Media là `MediaView` thật của SDK (bắt buộc với mọi native ad — thiếu là validator
/// của AdMob báo "MediaView not used for main image or video asset"), không phải icon.
///
/// Dáng này mang màu riêng theo thiết kế `Native banner 342x118`: chữ đen trên nền
/// trắng, body xám, nút xanh `#1349FF` — không dùng bộ màu chung của thẻ.
///
/// Không vẽ nhãn AdChoices dù thiết kế có: SDK tự đắp nhãn đó lên `NativeAdView` ở góc
/// dưới phải, vẽ thêm là thành hai cái.
public struct MonetNativeAd320x136: View {

    private let context: NativeAdViewContext

    public init(context: NativeAdViewContext) {
        self.context = context
    }

    public var body: some View {
        MonetNativeAdContainer(ad: context.ad) {
            HStack(spacing: 8) {
                MonetNativeMediaView()
                    .frame(width: 120, height: 120)
                    .clipShape(.rect(cornerRadius: 2))

                VStack(alignment: .leading, spacing: 9) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 4) {
                            badge

                            Text(context.ad.headline ?? "")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.black)
                                .lineLimit(1)
                                .monetNativeAsset(.headline)
                        }

                        if let body = context.ad.body {
                            Text(body)
                                .font(.system(size: 10))
                                .foregroundStyle(Color.monetNative136Body)
                                .lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .monetNativeAsset(.body)
                        }
                    }

                    button
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .frame(height: 136)
            .background(.white, in: .rect(cornerRadius: 8))
        }
    }

    /// Nhãn bắt buộc theo policy của AdMob, cỡ nhỏ theo thiết kế của dáng này. Không phải
    /// asset đăng ký được nên không gắn ``SwiftUI/View/monetNativeAsset(_:)``.
    private var badge: some View {
        Text("AD")
            .font(.system(size: 8, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: 16, height: 11)
            .background(Color.monetNativeBadge, in: .rect(cornerRadius: 1))
    }

    /// Nút CTA chạy hết cột phải. Không gắn action: cú chạm do gesture mà SDK đặt trên
    /// `NativeAdView` xử lý.
    private var button: some View {
        Text(context.ad.callToAction ?? "Install")
            .font(.system(size: 12, weight: .semibold))
            .textCase(.uppercase)
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(Color.monetNative136Accent, in: .rect(cornerRadius: 16))
            .monetNativeAsset(.callToAction)
    }
}

/// Màu riêng của dáng 320×136, lấy cứng từ thiết kế — không dùng bộ màu chung của thẻ
/// vì thiết kế này khác tông (chữ đen, nút `#1349FF` thay vì `#024CE7`).
private extension Color {

    /// Chữ body — `#838383`
    static let monetNative136Body = Color(red: 131 / 255, green: 131 / 255, blue: 131 / 255)

    /// Nút CTA — `#1349FF`
    static let monetNative136Accent = Color(red: 19 / 255, green: 73 / 255, blue: 255 / 255)
}
