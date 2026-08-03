//
//  PaywallDialogLayer.swift
//  MonetKit
//

import SwiftUI

/// Paywall dạng hộp thoại: căn giữa màn hình, phóng to dần khi xuất hiện.
struct PaywallDialogLayer<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            content()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .transition(.scale(scale: 0.9).combined(with: .opacity))
    }
}
