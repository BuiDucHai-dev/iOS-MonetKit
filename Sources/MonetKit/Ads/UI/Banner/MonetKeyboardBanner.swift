//
//  MonetKeyboardBanner.swift
//  MonetKit
//

import UIKit
import SwiftUI
import Combine

/// Quản lý hiển thị Banner trực tiếp trên khung `inputAccessoryView` của bàn phím iOS.
/// Khi bật, banner sẽ trở thành một phần của chính bàn phím hệ thống, di chuyển 100% khớp
/// theo chuyển động vuốt/tắt bàn phím của iOS mà không có độ trễ hay khoảng hở.
@MainActor
public final class MonetKeyboardAccessory {

    public static let shared = MonetKeyboardAccessory()

    private init() {}

    public private(set) var isEnabled: Bool = false
    public private(set) var placement: String = "keyboard_ban"

    @ObservationIgnored private var hostingController: UIHostingController<AnyView>?
    @ObservationIgnored private var containerView: UIView?

    /// Bật tính năng gắn Banner trực tiếp lên bàn phím hệ thống.
    public func enable(placement: String = "keyboard_ban") {
        self.placement = placement
        self.isEnabled = true
        MonetKeyboardSwizzler.swizzleIfNeeded()
    }

    /// Tắt tính năng gắn Banner bàn phím.
    public func disable() {
        self.isEnabled = false
        self.containerView = nil
        self.hostingController = nil
    }

    func accessoryView() -> UIView? {
        guard isEnabled else { return nil }
        guard let banner = MonetAds.shared.bannerView(placement: placement) else { return nil }

        if let containerView {
            return containerView
        }

        let width = UIScreen.main.bounds.width
        let height: CGFloat = 50

        let container = UIView(frame: CGRect(x: 0, y: 0, width: width, height: height))
        container.backgroundColor = .systemBackground

        let host = UIHostingController(rootView: AnyView(banner))
        host.view.frame = container.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.view.backgroundColor = .clear

        container.addSubview(host.view)
        self.hostingController = host
        self.containerView = container

        return container
    }
}

// MARK: - Method Swizzling cho inputAccessoryView

/// Đè getter `inputAccessoryView` của `UITextField` / `UITextView` bằng
/// `class_replaceMethod` + IMP block, **không** dùng `method_exchangeImplementations`.
///
/// Lý do phải làm kiểu này: exchange một method khai trên lớp khác (extension của
/// `UIView`) cho nhiều class là hỏng — sau lần exchange đầu, selector trung gian đã giữ
/// IMP gốc của class thứ nhất, lần exchange thứ hai đem IMP đó gắn vào class thứ hai, và
/// getter của `UITextView` chạy bằng code của `UITextField`: đọc ivar sai offset,
/// `EXC_BAD_ACCESS`. Block thì mỗi class tự giữ con trỏ IMP gốc của chính nó, không có
/// selector trung gian nào để dẫm lên nhau.
private enum MonetKeyboardSwizzler {
    private static var isSwizzled = false

    static func swizzleIfNeeded() {
        guard !isSwizzled else { return }
        isSwizzled = true

        swizzleInputAccessoryView(for: UITextField.self)
        swizzleInputAccessoryView(for: UITextView.self)
    }

    private static func swizzleInputAccessoryView(for cls: AnyClass) {
        let selector = #selector(getter: UIResponder.inputAccessoryView)
        guard let method = class_getInstanceMethod(cls, selector) else { return }

        typealias Getter = @convention(c) (AnyObject, Selector) -> UIView?
        let originalIMP = unsafeBitCast(method_getImplementation(method), to: Getter.self)

        let block: @convention(block) (AnyObject) -> UIView? = { receiver in
            // App đã tự đặt accessory view thì tôn trọng, không đè.
            if let original = originalIMP(receiver, selector) {
                return original
            }
            // Getter luôn được UIKit gọi trên main thread.
            return MainActor.assumeIsolated {
                MonetKeyboardAccessory.shared.accessoryView()
            }
        }

        // `class_replaceMethod` trên đúng `cls`: method thừa kế từ lớp cha thì thao tác
        // này thêm một override cho riêng `cls`, không đụng vào lớp cha hay class khác.
        class_replaceMethod(
            cls,
            selector,
            imp_implementationWithBlock(block),
            method_getTypeEncoding(method)
        )
    }
}

// MARK: - SwiftUI Modifier

public struct MonetKeyboardBannerModifier: ViewModifier {

    public let placement: String

    public init(placement: String = "keyboard_ban") {
        self.placement = placement
    }

    public func body(content: Content) -> some View {
        content
            .onAppear {
                MonetKeyboardAccessory.shared.enable(placement: placement)
            }
    }
}

public extension View {
    /// Tự động hiển thị Banner quảng cáo trực tiếp trên thanh accessory của bàn phím hệ thống.
    ///
    /// Gắn một lần ở view gốc của app (cạnh `.monetPaywallHost()`):
    ///
    ///     AppView()
    ///         .monetKeyboardBanner()
    ///
    func monetKeyboardBanner(placement: String = "keyboard_ban") -> some View {
        modifier(MonetKeyboardBannerModifier(placement: placement))
    }
}
