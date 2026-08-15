//
//  PaywallHost.swift
//  MonetKit
//

import SwiftUI

public extension View {
    func monetPaywallHost() -> some View {
        modifier(PaywallHostModifier())
    }
}

private struct PaywallHostModifier: ViewModifier {
    private var manager: PaywallManager { PaywallManager.shared }

    func body(content: Content) -> some View {
        content
            .overlay {
                ZStack {
                    ForEach(Array(manager.requests.enumerated()), id: \.element.id) { index, request in
                        PaywallLayer(request: request)
                            .zIndex(Double(index * 10 + request.type.level))
                    }
                }
                .ignoresSafeArea()
                .animation(.spring(response: 0.28, dampingFraction: 0.98), value: manager.requests.map(\.id))
            }
    }
}

struct PaywallLayer: View {
    let request: PaywallRequest

    @State private var isPurchasing = false

    private var manager: PaywallManager { PaywallManager.shared }

    var body: some View {
        if let view = MonetPaywallUI.view(for: context) {
            switch request.type {
            case .fullscreen:
                PaywallFullscreenLayer { view }
            case .bottomSheet:
                PaywallBottomSheetLayer { view }
            case .dialog:
                PaywallDialogLayer { view }
            }
        } else {
            // Không có view nào khớp: đừng để paywall vô hình kẹt trong stack, vì
            // `onClose` sẽ không bao giờ nổ và `await show(...)` sẽ treo luôn.
            Color.clear.onAppear {
                print("[PaywallLayer] MonetPaywallUI.bind chưa trả view cho (\(request.type), variant \(request.variant)) — tự đóng '\(request.placement)'.")
                manager.dismiss(id: request.id)
            }
        }
    }

    private var context: PaywallViewContext {
        PaywallViewContext(
            request: request,
            purchase: { productID in
                guard let productID = productID ?? request.defaultProductID,
                      !isPurchasing else { return }
                MonetAnalytics.logCTAClicked(request: request, productID: productID)
                isPurchasing = true
                Task {
                    _ = await manager.purchase(productID)
                    isPurchasing = false
                }
            },
            dismiss: { manager.dismiss() },
            restore: { Task { await manager.restore() } },
            isPurchasing: isPurchasing
        )
    }
}
