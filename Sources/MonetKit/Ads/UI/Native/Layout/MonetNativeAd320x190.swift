//
//  MonetNativeAd320x190.swift
//  MonetKit
//

import SwiftUI

/// Dáng ``NativeAdStyle/size190``: hàng icon + chữ ở trên, media ở giữa, nút CTA chạy hết
/// bề ngang ở đáy. Cao 232.
///
/// Không vẽ nhãn AdChoices dù thiết kế có: SDK tự đắp nhãn đó lên `NativeAdView` ở góc
/// trên phải, vẽ thêm là thành hai cái.
public struct MonetNativeAd320x190: View {

    private let context: NativeAdViewContext

    public init(context: NativeAdViewContext) {
        self.context = context
    }

    public var body: some View {
        MonetNativeAdContainer(ad: context.ad) {
            VStack(alignment: .leading, spacing: 8) {
                MonetNativeCardHeader(ad: context.ad)

                MonetNativeMediaView()
                    .frame(maxWidth: .infinity)
                    .frame(height: 120)

                MonetNativeCardButton(ad: context.ad)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(.white)
        }
    }
}
