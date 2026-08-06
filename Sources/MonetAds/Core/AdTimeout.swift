//
//  AdTimeout.swift
//  MonetKit
//

import Foundation

/// Chờ `operation` nhưng không quá `seconds`; hết giờ thì trả `fallback`.
///
/// **Vì sao không dùng `withTaskGroup` hay `async let`:** cả hai đều đợi mọi task con
/// kết thúc trước khi thoát scope. Lời gọi nạp của Google Mobile Ads là hàm async bridge
/// từ completion handler nên **không hủy được** — race kiểu cấu trúc sẽ treo đúng bằng
/// thời gian nạp thật, tức là timeout không có tác dụng gì.
///
/// Ở đây hai nhánh chạy trong `Task` không cấu trúc: ai xong trước thì trả về ngay.
/// Nhánh nạp vẫn chạy tiếp sau khi hết giờ — cố ý, để ad nạp xong muộn vẫn vào cache
/// và dùng được cho lần show sau.
@MainActor
func withAdTimeout<T: Sendable>(
    seconds: TimeInterval,
    fallback: T,
    operation: @escaping @MainActor () async -> T
) async -> T {
    await withCheckedContinuation { continuation in
        let gate = ResumeOnce(continuation)

        Task { @MainActor in
            gate.resume(with: await operation())
        }

        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
            gate.resume(with: fallback)
        }
    }
}

/// Cho phép đúng một lần `resume`. Hai nhánh của ``withAdTimeout(seconds:fallback:operation:)``
/// đều cố resume, và resume một continuation hai lần là crash.
@MainActor
private final class ResumeOnce<T> {
    private var continuation: CheckedContinuation<T, Never>?

    init(_ continuation: CheckedContinuation<T, Never>) {
        self.continuation = continuation
    }

    func resume(with value: T) {
        guard let continuation else { return }
        self.continuation = nil
        continuation.resume(returning: value)
    }
}
