//
//  DynamicCodingKey.swift
//  MonetKit
//

import Foundation

/// Coding key dựng từ chuỗi bất kỳ tại thời điểm chạy.
/// Dùng cho những payload Remote Config mà cùng một field có thể được gõ theo
/// nhiều kiểu (PascalCase / snake_case / camelCase) — thử lần lượt từng tên
/// thay vì bắt người khai báo JSON phải nhớ đúng một kiểu.
public struct DynamicCodingKey: CodingKey {
    public var stringValue: String
    public var intValue: Int?

    public init?(stringValue: String) {
        self.stringValue = stringValue
        self.intValue = nil
    }

    public init?(intValue: Int) {
        self.stringValue = "\(intValue)"
        self.intValue = intValue
    }
}
