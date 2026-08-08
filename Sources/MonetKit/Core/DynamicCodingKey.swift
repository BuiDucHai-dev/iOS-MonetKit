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

public extension KeyedDecodingContainer where Key == DynamicCodingKey {

    /// Đọc một field theo tên tự do. Thiếu field, hoặc field có mà sai kiểu, đều trả `nil`
    /// — đây là đường đọc bí danh, không phải đường đọc chính, nên không ném.
    func decodeIfPresentString(_ name: String) -> String? {
        guard let key = DynamicCodingKey(stringValue: name) else { return nil }
        return try? decodeIfPresent(String.self, forKey: key)
    }
}
