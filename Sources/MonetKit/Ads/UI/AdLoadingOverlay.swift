//
//  AdLoadingOverlay.swift
//  MonetKit
//
//  Màn chờ nạp ad toàn màn hình: phủ trắng 80%, chữ "Ad loading…" và progress bar
//  chạy hết đúng timeout của placement. Hiện trên một `UIWindow` riêng mức
//  `.alert + 1` nên đè lên toàn bộ UI của app — tab bar, navigation bar, sheet —
//  không phụ thuộc màn hình nào đang mở.
//
//  Dùng qua `RewardedAdManager.show(loadingOverlay: true)`; overlay chỉ hiện khi
//  thật sự phải chờ nạp và tự gỡ ngay trước lúc ad present (hoặc khi nạp hỏng).
//

import SwiftUI
import UIKit

@MainActor
enum AdLoadingOverlay {

    private static var window: UIWindow?

    /// Phủ overlay lên toàn bộ app. Gọi lặp khi đang hiện là no-op.
    static func show(duration: TimeInterval) {
        guard window == nil else { return }

        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else {
            return
        }

        let host = UIHostingController(rootView: AdLoadingOverlayView(duration: duration))
        host.view.backgroundColor = .clear

        let overlayWindow = UIWindow(windowScene: scene)
        overlayWindow.windowLevel = .alert + 1
        overlayWindow.backgroundColor = .clear
        overlayWindow.rootViewController = host
        overlayWindow.isHidden = false
        window = overlayWindow
    }

    static func hide() {
        window?.isHidden = true
        window = nil
    }
}

private struct AdLoadingOverlayView: View {

    /// Thời lượng chạy hết progress bar — bằng timeout chờ nạp của placement.
    let duration: TimeInterval

    @State private var progress: Double = 0

    var body: some View {
        ZStack {
            Color.white.opacity(0.8)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                Text("Ad loading…")
                    .font(.headline)
                    .foregroundStyle(.black)

                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .frame(width: 200)
            }
        }
        .onAppear {
            withAnimation(.linear(duration: duration)) {
                progress = 1
            }
        }
    }
}
