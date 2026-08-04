# MonetKit

Tầng **logic monetization** dùng chung cho các app iOS: in-app purchase, remote config,
analytics, và model cấu hình paywall. Đóng gói bằng Swift Package Manager —
vai trò giống một `module` bên Android.

**Không vẽ paywall.** Việc vẽ paywall là của app; MonetKit chỉ quyết định *có mở không*
và *mở cái gì* (loại paywall, variant, sản phẩm nào), rồi tra giao diện mà app đã đăng ký.

Phần `Flows/` (Splash, Onboarding) có view SwiftUI, nhưng chúng chỉ là **vỏ chạy logic**:
app truyền content view của mình vào và nhận callback, MonetKit không áp đặt giao diện.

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
| `PaywallManager` | Stack paywall: `show` / `dismiss` / `dismissAll`, gọi được từ bất kỳ đâu |
| `PaywallRequest` | Một paywall đang mở: type, variant, product ids, lựa chọn mặc định |
| `MonetPaywallUI` | Nơi app cắm giao diện của mình vào theo `(type, variant)` |
| `.monetPaywallHost()` | Gắn một lần ở root — màn điều hướng duy nhất trong kit |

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

### 5. Mở paywall

`PaywallManager` giữ stack paywall đang mở. Gọi được từ bất kỳ đâu vì host đã gắn
sẵn ở root — nơi gọi không cần view context nào.

```swift
PaywallManager.shared.show("settings")                   // fire and forget
PaywallManager.shared.show("settings") { /* đã đóng */ }  // callback
await PaywallManager.shared.show("settings")             // chờ tới lúc đóng
```

`show` đọc `IAPRemoteConfig.current.config(for:)` rồi kiểm 3 thứ, trượt cái nào là
`onClose` chạy ngay và trả `false`:

| Kiểm | Trượt thì |
|---|---|
| User đã premium | Không mở |
| Placement không khai trong `PaywallConfig`, hoặc khai `enable: false` | Không mở |
| Chồng lớp: chỉ đè lên được paywall level thấp hơn hẳn, tối đa `maxDepth` | Không mở |

`ids` rỗng thì lấy toàn bộ catalog; `default_selection` trỏ quá cuối danh sách thì về 0.

App khai giao diện một lần lúc launch, theo từng `(type, variant)`:

```swift
MonetPaywallUI.register(.fullscreen, variant: 1) { ctx in
    MyPaywall(products: ctx.products, onPurchase: ctx.purchase, onClose: ctx.dismiss)
}
```

Rồi gắn host ở root:

```swift
RootView().monetPaywallHost()
```

Host **chỉ điều hướng**: đọc stack, tra view của app theo `(type, variant)`, xếp chồng
theo `zIndex`. Nền, lớp mờ, nút X, animation, trạng thái đang mua — tất cả nằm trong
view của app. Variant chưa đăng ký thì rơi về variant nhỏ nhất cùng type; không có gì
khớp thì host tự đóng request đó.

`ctx.products` trả `nil` cho tới khi **đủ** giá — view vẽ skeleton, giá tự về vì
`StoreKitManager` là `@Observable`. Nạp thêm bằng `ensureLoaded(ids:)` chứ đừng dùng
`loadProducts(ids:)` — cái sau thay thế toàn bộ catalog.

#### App phải tự lo

- Gắn `.monetPaywallHost()` ở root, và đăng ký view **trước** lần `show` đầu tiên.
  Chưa gắn host thì paywall nằm trong stack mà không ai vẽ, `onClose` không nổ.
- `variant` từ Remote Config trỏ tới thiết kế chưa có → tự clamp, đừng crash.
- Tự đóng paywall khi mua xong ở nơi khác: quan sát `StoreKitManager.shared.isPremium`.

### 6. Analytics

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
      "default_selection": 0,
      "ShowTipTextPaywall": true
    },
    "default": { "enable": true, "type": "fullscreen", "variant": 1 }
  },
  "ShowTipTextPaywall": false
}
```

`ShowTipTextPaywall` khai được ở cả hai cấp: cấp ngoài cùng là giá trị chung, khai
lại trong một placement thì placement đó thắng. Không khai ở placement thì nó thừa
hưởng giá trị chung.

Decode rất khoan dung: thiếu field nào thì rơi về mặc định, `default_selection`
nhận cả số lẫn chuỗi, `ShowTipTextPaywall` nhận cả 3 kiểu viết
(PascalCase / snake_case / camelCase).

**Placement không khai trong `PaywallConfig` thì tắt tại đúng vị trí đó** — không
rơi về entry nào khác. Muốn mở chỗ nào thì khai chỗ đó. Hệ quả: chưa fetch được
`iap_config` (offline, hoặc lần chạy đầu chưa kịp fetch) thì **mọi paywall đều tắt**.

## Nguyên tắc thêm code vào package

Chỉ nhận thứ **không dính domain và không dính UI**.

Ở lại phía app: danh sách product id cụ thể, enum event nghiệp vụ, enum placement,
feature flag riêng của app, và toàn bộ view paywall.

Nếu sau này cần thêm mảng có dependency nặng khác, tạo **target riêng** trong
`Package.swift` thay vì nhét chung vào target `MonetKit`.
