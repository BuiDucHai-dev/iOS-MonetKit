//
//  MonetNativeAd320x250.swift
//  MonetKit
//

import SwiftUI

/// Dáng ``NativeAdStyle/size250``: media lên trên cùng và cao hơn, rồi mới tới hàng icon
/// + chữ, nút CTA vẫn ở đáy. Cao 254.
///
/// Khác ``MonetNativeAd320x190`` đúng hai chỗ: thứ tự xếp và chiều cao ô media. Mọi mảnh
/// còn lại dùng chung, xem ``MonetNativeCardHeader``.
public struct MonetNativeAd320x250: View {

    private let context: NativeAdViewContext

    public init(context: NativeAdViewContext) {
        self.context = context
    }

    public var body: some View {
        MonetNativeAdContainer(ad: context.ad) {
            VStack(alignment: .leading, spacing: 8) {
                MonetNativeMediaView()
                    .frame(maxWidth: .infinity)
                    .frame(height: 142)

                MonetNativeCardHeader(ad: context.ad)

                MonetNativeCardButton(ad: context.ad)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(.white)
        }
    }
}
