# MonetKit

Tầng **logic monetization** dùng chung cho các app iOS: in-app purchase, remote config,
analytics, và model cấu hình paywall. Đóng gói bằng Swift Package Manager —
vai trò giống một `module` bên Android.

**Không chứa UI.** Không có View, không màu, không design system. Việc vẽ paywall là của app;
MonetKit chỉ mang *quyết định* hiển thị cái gì (loại paywall, variant, sản phẩm nào).

- **Platform:** iOS 17+
- **Dependencies:** `firebase-ios-sdk` (FirebaseAnalytics + FirebaseRemoteConfig)

## Nội dung

| Kiểu | Vai trò |
|---|---|
| `MonetConfig` | Nơi app khai báo product ids & key — **phải set trước tiên** |
| `StoreKitManager` | Engine IAP (StoreKit 2): load product, mua, restore, entitlement |
| `PurchaseOutcome` | Kết quả mua: `.success` / `.cancelled` / `.pending` / `.failed` |
| `Product` extensions | Free trial, discount, chu kỳ, quy đổi giá theo tuần |
| `RemoteConfigService` | Bọc Firebase Remote Config, key kiểu String |
| `AnalyticsService` | Bọc Firebase Analytics (log event / screen / user property) |
| `IAPRemoteConfig` | Model payload `iap_config`: `AllProduct` + `PaywallConfig` |
| `PaywallPlacementConfig` | Cấu hình 1 vị trí paywall: enable, type, variant, ids |
| `PaywallType` | `.fullscreen` / `.dialog` / `.bottomSheet` + thứ tự chồng lớp |

## Cài đặt

### Local package (đang dev song song)

**File → Add Package Dependencies… → Add Local…** rồi chọn thư mục này.
Sửa code trong package là app build lại thấy ngay, không cần commit/push.

### Qua GitHub

```swift
.package(url: "https://github.com/<user>/MonetKit.git", from: "1.0.0")
```

## Sử dụng

### 1. Khai báo cấu hình — làm sớm nhất có thể

Đặt trong `init()` của `App`, ngay sau `FirebaseApp.configure()`.
Phải chạy **trước** khi bất cứ thứ gì đọc Remote Config, vì giá trị fallback của
`iap_config` được dựng từ đây:

```swift
init() {
    FirebaseApp.configure()

    MonetConfig.defaultProductIDs   = StoreProducts.all
    MonetConfig.entitlementKey      = "is_purchased"   // key UserDefaults sẵn có của app
    MonetConfig.iapConfigKey        = "iap_config"
    MonetConfig.defaultPlacementKey = "default"
}
```

### 2. Nạp Remote Config rồi StoreKit

```swift
await RemoteConfigService.configure(defaults: [
    "paywall_enabled": true as NSNumber,
    "iap_config": IAPRemoteConfig.fallback.jsonString as NSString,
])
await StoreKitManager.shared.configure(ids: IAPRemoteConfig.current.allIDs)
```

### 3. Mua / restore / kiểm tra quyền

```swift
if StoreKitManager.shared.isPremium { /* ẩn paywall */ }

let outcome = await StoreKitManager.shared.purchase(productID)
if outcome == .success { dismissPaywall() }

await StoreKitManager.shared.restore()
```

### 4. Đọc cấu hình paywall theo placement

MonetKit dùng placement kiểu `String` để mỗi app giữ enum riêng của mình.
Bắc cầu bằng một extension nhỏ:

```swift
extension IAPRemoteConfig {
    func config(for placement: PaywallPlacement) -> PaywallPlacementConfig {
        config(for: placement.rawValue)
    }
}

let cfg = IAPRemoteConfig.current.config(for: .onboarding)
// cfg.enable, cfg.paywallType, cfg.variant, cfg.ids, cfg.defaultSelection
```

### 5. Analytics

App tự khai enum event của mình rồi đẩy qua transport:

```swift
enum AnalyticsEvent {
    case scanCompleted(format: String)
    var name: String { ... }
    var parameters: [String: String] { ... }
}

AnalyticsService.log(event.name, parameters: event.parameters)
```

## JSON `iap_config` trên Firebase console

```json
{
  "AllProduct": ["com.example.app.week", "com.example.app.year"],
  "PaywallConfig": {
    "onboarding": {
      "enable": true,
      "type": "fullscreen",
      "variant": 1,
      "ids": ["com.example.app.week", "com.example.app.year"],
      "default_selection": 0
    },
    "default": { "enable": true, "type": "fullscreen", "variant": 1 }
  },
  "ShowTipTextPaywall": false
}
```

Decode rất khoan dung: thiếu field nào thì rơi về mặc định, `default_selection`
nhận cả số lẫn chuỗi, `ShowTipTextPaywall` nhận cả 3 kiểu viết
(PascalCase / snake_case / camelCase). Placement không khai trong `PaywallConfig`
sẽ rơi về entry `"default"`.

## Nguyên tắc thêm code vào package

Chỉ nhận thứ **không dính domain và không dính UI**.

Ở lại phía app: danh sách product id cụ thể, enum event nghiệp vụ, enum placement,
feature flag riêng của app, và toàn bộ view paywall.

Nếu sau này cần thêm mảng có dependency nặng khác, tạo **target riêng** trong
`Package.swift` thay vì nhét chung vào target `MonetKit`.
