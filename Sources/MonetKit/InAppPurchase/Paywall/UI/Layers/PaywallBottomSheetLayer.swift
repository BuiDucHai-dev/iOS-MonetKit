//
//  PaywallBottomSheetLayer.swift
//  MonetKit
//

import SwiftUI

/// Paywall neo ở đáy màn hình, cao bao nhiêu là do view của app quyết định.
/// Trượt lên từ đáy.
struct PaywallBottomSheetLayer<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            content()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .transition(.move(edge: .bottom))
    }
}
