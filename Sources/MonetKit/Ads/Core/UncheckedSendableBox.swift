//
//  UncheckedSendableBox.swift
//  MonetKit
//

import Foundation

/// Bọc một giá trị non-Sendable để chuyển qua ranh giới isolation.
///
/// Chỉ dùng cho đúng một trường hợp: `AdLoaderDelegate` của Google Mobile Ads **không**
/// được khai `NS_SWIFT_UI_ACTOR` (khác với `FullScreenContentDelegate` và
/// `BannerViewDelegate`), nên callback về ở context nonisolated và phải nhảy sang
/// `@MainActor`. SDK luôn gọi các callback này trên main thread, và giá trị được bọc
/// chỉ đi một chiều rồi được dùng ngay trên main — nên `@unchecked` ở đây là an toàn.
struct UncheckedSendableBox<Value>: @unchecked Sendable {
    let value: Value

    init(_ value: Value) {
        self.value = value
    }
}
