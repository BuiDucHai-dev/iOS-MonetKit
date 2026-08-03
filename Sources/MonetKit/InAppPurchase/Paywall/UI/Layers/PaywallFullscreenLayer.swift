//
//  PaywallFullscreenLayer.swift
//  MonetKit
//

import SwiftUI

/// Paywall chiếm trọn màn hình: tràn cả safe area, trượt lên từ đáy.
struct PaywallFullscreenLayer<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
            .transition(.move(edge: .bottom))
    }
}
