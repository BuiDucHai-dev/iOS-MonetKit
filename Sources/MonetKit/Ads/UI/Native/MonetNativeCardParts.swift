//
//  MonetNativeCardParts.swift
//  MonetKit
//

import SwiftUI
import GoogleMobileAds

//  Mảnh dùng chung của bộ thẻ native nhúng trong layout.
//
//  ``MonetNativeAd320x190`` và ``MonetNativeAd320x250`` chỉ khác nhau ở thứ tự xếp và
//  chiều cao ô media; hàng chữ, icon, nhãn "Ad" và nút thì y hệt. Gom vào đây để sửa một
//  chỗ là cả hai dáng đổi theo.
//
//  Không khai `public`: app không dựng thẻ bằng tay, chỉ gắn ``MonetNativeAd``.

// MARK: - Hàng icon + chữ

/// Icon, nhãn "Ad", headline và body — khối chữ chung của cả hai dáng nhúng.
struct MonetNativeCardHeader: View {

    let ad: NativeAd

    var body: some View {
        HStack(spacing: 14) {
            MonetNativeCardIcon(ad: ad)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    MonetNativeCardBadge()

                    Text(ad.headline ?? "")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Color.monetNativeInk)
                        .lineLimit(1)
                        .monetNativeAsset(.headline)
                }

                if let body = ad.body {
                    Text(body)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.monetNativeInk.opacity(0.6))
                        .lineLimit(1)
                        .monetNativeAsset(.body)
                }
            }

            Spacer(minLength: 0)
        }
    }
}

/// Ad không có icon thì giữ nguyên ô xám: bỏ hẳn ô sẽ làm cả hàng chữ dịch sang trái mỗi
/// lần đổi ad.
struct MonetNativeCardIcon: View {

    let ad: NativeAd

    var body: some View {
        Group {
            if let image = ad.icon?.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.monetNativeIconPlaceholder
            }
        }
        .frame(width: 40, height: 40)
        .clipShape(.rect(cornerRadius: 8))
        .monetNativeAsset(.icon)
    }
}

/// Nhãn bắt buộc theo policy của AdMob. Không phải asset đăng ký được nên không gắn
/// ``SwiftUI/View/monetNativeAsset(_:)``.
struct MonetNativeCardBadge: View {

    var body: some View {
        Text("AD")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: 26, height: 15)
            .background(Color.monetNativeBadge, in: .rect(cornerRadius: 4))
    }
}

// MARK: - Nút

/// Nút CTA chạy hết bề ngang. Không gắn action: cú chạm do gesture mà SDK đặt trên
/// `NativeAdView` xử lý.
struct MonetNativeCardButton: View {

    let ad: NativeAd

    var body: some View {
        Text(ad.callToAction ?? "Install")
            .font(.system(size: 16, weight: .medium))
            .textCase(.uppercase)
            .foregroundStyle(.white)
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(Color.monetNativeAccent, in: .rect(cornerRadius: 20))
            .monetNativeAsset(.callToAction)
    }
}

// MARK: - Màu của thiết kế

/// Lấy cứng từ thiết kế chứ không theo màu hệ thống: thẻ tự mang nền trắng nên chữ xanh
/// đậm vẫn đọc được kể cả khi app đang ở dark mode.
extension Color {

    /// Neutral/11 — `#002153`
    static let monetNativeInk = Color(red: 0 / 255, green: 33 / 255, blue: 83 / 255)

    /// Yellow/100 — `#FEC318`
    static let monetNativeBadge = Color(red: 254 / 255, green: 195 / 255, blue: 24 / 255)

    /// Nút CTA — `#024CE7`
    static let monetNativeAccent = Color(red: 2 / 255, green: 76 / 255, blue: 231 / 255)

    /// Ô icon lúc ad không có icon — `#D3D3D3`
    static let monetNativeIconPlaceholder = Color(red: 211 / 255, green: 211 / 255, blue: 211 / 255)
}
