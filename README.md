# MonetKit

Tầng **logic monetization** dùng chung cho các app iOS: in-app purchase, quảng cáo,
remote config, analytics, và model cấu hình paywall. Đóng gói bằng Swift Package Manager —
vai trò giống một `module` bên Android.

**Không vẽ paywall.** Việc vẽ paywall là của app; MonetKit chỉ quyết định *có mở không*
và *mở cái gì* (loại paywall, variant, sản phẩm nào), rồi tra giao diện mà app đã đăng ký.

Phần `Flows/` (Splash, Onboarding) có view SwiftUI, nhưng chúng chỉ là **vỏ chạy logic**:
app truyền content view của mình vào và nhận callback, MonetKit không áp đặt giao diện.

Package có **một product duy nhất**:

| Product | Gồm gì | Dependency kéo theo |
|---|---|---|
| `MonetKit` | IAP, Remote Config, Analytics, paywall, Splash/Onboarding, ads (AdMob) | `firebase-ios-sdk` + `GoogleMobileAds` |

**Bắt buộc với mọi app, kể cả app không chạy quảng cáo:** khai
`GADApplicationIdentifier` trong `Info.plist`. Chỉ cần *link* GoogleMobileAds là SDK tự
kiểm key đó lúc launch và raise `GADInvalidInitializationException` khi thiếu — kể cả khi
không ai gọi `MonetAds.shared.start()`.

- **Platform:** iOS 17+
- **Dependencies:** `firebase-ios-sdk` (FirebaseAnalytics + FirebaseRemoteConfig);
  và `swift-package-manager-google-mobile-ads` 13+ (ads)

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

Tầng quảng cáo (`Sources/MonetKit/Ads/`):

| Kiểu | Vai trò |
|---|---|
| `MonetAds` | Cửa vào tầng ads: start SDK, giữ danh mục, phát manager theo placement |
| `AdUnit` | 1 vị trí quảng cáo: placement, format, thác nước adUnitIDs, enable, timeout, refresh |
| `MonetAdFormat` | `.appOpen` / `.banner` / `.interstitial` / `.rewarded` / `.native` |
| `AdRemoteConfig` | Model payload `ad_config` (mảng `AdUnit`) |
| `AdLoadState` | `.idle` / `.loading` / `.ready` / `.failed` — bind thẳng vào SwiftUI |
| `AdShowResult` | `.dismissed(reward:)` / `.notReady` / `.failedToPresent` |
| `InterstitialAdManager` | Interstitial cho 1 ad unit: `load()` / `show()` |
| `AppOpenAdManager` | App open, tự coi ad quá 4 giờ là hết hạn |
| `RewardedAdManager` | Rewarded, phần thưởng trả kèm trong `.dismissed(reward:)` |
| `BannerAdManager` | Banner full width cao 50 + view `MonetBannerAd` để gắn vào layout |
| `NativeAdManager` | Nạp & giữ kho native ad; `MonetNativeAd` lo phần hiển thị |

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

### 7. Quảng cáo

**Bắt buộc, kể cả khi app không show ad nào:** khai `GADApplicationIdentifier` trong
`Info.plist`, nếu không app crash ngay lúc launch (`GADInvalidInitializationException`):

```xml
<key>GADApplicationIdentifier</key>
<string>ca-app-pub-xxxxxxxxxxxxxxxx~yyyyyyyyyy</string>
```

Khởi động một lần lúc launch và khai nguồn cấu hình:

```swift
await MonetAds.shared.start()
MonetAds.shared.configure(source: .kitFile)   // hoặc .remoteConfig / .appFile(name:)
```

Ba nguồn cấu hình, đọc ra cùng một thứ nên đổi qua lại không đụng code khác:

| Nguồn | Đọc từ | Dùng khi |
|---|---|---|
| `.kitFile` *(mặc định)* | `Sources/MonetKit/Ads/Resources/AdsConfig.json` | Dựng & thử luồng — sửa xong bấm chạy là thấy |
| `.appFile(name:)` | File JSON trong bundle của app | App muốn giữ cấu hình riêng, không sửa vào kit |
| `.remoteConfig` | Firebase, key `ad_config` + `ad_chain_config` | Bản phát hành — đổi cấu hình không cần build |

File `AdsConfig.json` dùng đúng hai khoá của Remote Config, nên chép qua lại không phải
đổi gì:

```json
{
  "ad_config": [
    { "placement": "ads_splash", "format": "appOpen",
      "adUnitIDs": ["ca-app-pub-.../..."], "timeoutSeconds": 8, "enable": true }
  ],
  "ad_chain_config": {
    "splash": {
      "order": ["ads_splash", "ads_splash_inter", "ads_splash_na"],
      "noAdDelaySeconds": 1.5
    }
  }
}
```

Hai khoá đổi vì hai lý do khác nhau, nên tách:

| Khoá | Trả lời câu hỏi |
|---|---|
| `ad_config` | Vị trí này dùng ad unit id nào, chờ nạp bao lâu, có bật không |
| `ad_chain_config` | Màn này thử vị trí nào trước, vị trí nào sau, không có ad thì nán bao lâu |

Vị trí banner của splash (`splash_ban`) và khoảng lặng sau khi đóng ad **không** nằm trên
remote — chúng là hằng số trong `SplashAdPlan`, không đổi theo chiến dịch.

Chuỗi splash chạy đúng `order`: bước nào nạp được ad thì hiện bước đó rồi dừng cả chuỗi;
nạp hỏng hoặc quá `timeoutSeconds` **của chính vị trí đó** thì sang bước sau. Không có
ngân sách chung cho cả chuỗi — trần xấu nhất bằng tổng timeout các bước đã thử.

`"order": []` là **cố ý tắt** chuỗi splash. Còn chưa publish `ad_chain_config` (hoặc chưa
fetch xong) thì rơi về `SplashAdPlan.defaultOrder`, để quên publish không làm tắt doanh
thu. Muốn có kịch bản dùng ngay từ lần chạy đầu thì đăng ký default:

```swift
AdRemoteConfig.jsonString(for: ["splash": SplashAdPlan.defaultChain])
```

Lấy quảng cáo theo placement — cùng cách đặt tên với placement của paywall:

```swift
// Toàn màn hình: show() tự nạp nếu chưa có ad, chờ tối đa `timeoutSeconds`,
// rồi chờ tiếp tới lúc người dùng đóng
await MonetAds.shared.interstitial("home_inter")?.load()   // nạp sớm cho chắc
let result = await MonetAds.shared.interstitial("home_inter")?.show()

// Rewarded: đóng ad KHÔNG đồng nghĩa được thưởng — phải kiểm `reward`
if let reward = await MonetAds.shared.rewarded("unlock_export")?.show().reward {
    grant(amount: reward.amount)
}

// Banner: manager giữ view, app chỉ gắn vào layout
if let banner = MonetAds.shared.banner("home_banner") {
    MonetBannerAd(manager: banner)
}

// Native nhúng trong layout: view tự nạp, tự lấy ad, tự trả ad về kho
MonetNativeAd(placement: "list_native")

// Native toàn màn hình: đi qua show(), trả về giống hệt interstitial
await MonetAds.shared.show(placement: "ads_splash_na")

// Cần cầm ad tận tay thì manager vẫn mở
await MonetAds.shared.native("list_native")?.load(count: 2)
if let cached = MonetAds.shared.native("list_native")?.take() {
    render(cached.ad)
    // trả về kho khi màn hình gỡ đi, để lần sau dùng lại
    MonetAds.shared.native("list_native")?.release(cached)
}
```

#### Giao diện native

Native có ba dáng, chọn bằng `nativeStyle` trong `ad_config` — đổi dáng không phải build
lại app:

| `nativeStyle` | Case | Dùng ở đâu | Hiện thế nào |
|---|---|---|---|
| `320x190` (mặc định) | `.size190` | đáy màn, giữa list | thẻ ngang: icon + chữ + CTA |
| `320x250` | `.size250` | onboarding, màn kết quả | thẻ dọc: media lớn + icon + chữ + CTA |
| `fullScreen` | `.fullScreen` | thay interstitial | phủ kín màn, nút đóng hiện sau `closeDelay` |

Tên case lấy theo chiều cao vì bề rộng luôn là 320. Thêm thiết kế mới thì thêm
`case size300 = "320x300"` — không phải nghĩ nó "vừa" hay "lớn" hơn cái nào.

Layout của cả ba dáng **cố định trong kit** (`MonetNativeDefaultAd`). App chỉ khai
placement và dáng, không cắm giao diện riêng vào được — khác `MonetPaywallUI.bind`.

```swift
// Dáng lấy từ `nativeStyle` của placement
MonetNativeAd(placement: "home_na")

// Đè cứng dáng tại một chỗ
MonetNativeAd(placement: "home_na", style: .size250)
```

Đổi lại quyền tuỳ biến là ba thứ không bao giờ sai: nhãn "Ad" luôn có, media luôn là
`MediaView` thật của SDK, mọi asset đăng ký đúng outlet. Đó là ba lỗi policy hay gặp
nhất khi mỗi app tự vẽ một kiểu — ad hiện ra mà không tính impression, tức không ra tiền.

Layout tự hợp light/dark mode vì lấy màu hệ thống; nút CTA theo `.tint` của app, nên đổi
`.tint` ở view gốc là đổi được màu nhấn.

Dáng `fullScreen` cần một chỗ hiển thị ở view gốc, cạnh `.monetPaywallHost()`:

```swift
ContentView()
    .monetPaywallHost()
    .monetNativeAdHost()
```

#### Cache & nạp lại

Mọi vị trí đều giữ lại ad sau khi nạp xong, và **không bao giờ nạp trùng**: đã có ad
sẵn thì `load()` trả về ngay, đang nạp dở thì mọi lời gọi cùng chờ chung một lần nạp
chứ không bắn thêm request.

| Loại | Sau khi hiển thị | Nạp lại |
|---|---|---|
| appOpen / interstitial / rewarded | nhả khỏi cache ngay (ad chỉ dùng được một lần) | `autoReloadAfterShow` nạp sẵn ad kế tiếp |
| banner / native | **giữ lại để dùng lại**, đánh dấu qua cờ `hasLoadedAd` / `isInUse` | theo `refreshSeconds` |

Ba loại toàn màn hình có `timeoutSeconds`: `show()` chờ tối đa chừng đó rồi trả
`.notReady` nếu chưa có ad. Lần nạp **vẫn chạy tiếp** ở nền, ad về muộn nằm sẵn cho
lần sau. Nơi gọi tự quyết định xử lý `.notReady` thế nào:

```swift
// Chặn tính năng: không có ad thì KHÔNG mở khoá
guard await rewarded.show().reward != nil else { return }
unlockExport()

// Không chặn: app open ở splash, hết timeout thì vẫn vào màn chính
await appOpen.show()
goToMain()
```

Cần "chỉ show nếu ad đã nằm sẵn, không chờ một giây nào" thì dùng `showIfReady()`.

`MonetAds.shared.xxx(placement)` trả `nil` khi trượt bất kỳ điều nào sau đây — nơi gọi
chỉ cần `?.` là xong, không có quảng cáo nào tự mọc ra ở chỗ chưa ai cấu hình:

| Kiểm | Trượt thì |
|---|---|
| User đã premium (`respectsPremium`, mặc định bật) | `nil` |
| Placement chưa khai trong `ad_config` | `nil` |
| Khai `enable: false`, hoặc không còn ad unit id nào | `nil` |
| Xin sai loại (khai `interstitial` mà gọi `.rewarded(_:)`) | `nil` |

Mua premium xong thì quảng cáo tắt **ngay**: `MonetAds` quan sát
`StoreKitManager.isPremium`, bỏ hết ad đang giữ và gỡ manager khỏi cache. App nào bán
premium **không** kèm gỡ quảng cáo thì đặt `MonetAds.shared.respectsPremium = false`.

#### App phải tự lo

- Khai `GADApplicationIdentifier` + `SKAdNetworkItems` trong `Info.plist`.
- Hỏi đồng ý ATT/UMP trước khi `start()` nếu phát hành ở thị trường cần — kit chưa bọc
  phần này (SDK có sẵn `GoogleUserMessagingPlatform`, gọi thẳng).
- Giãn cách giữa hai lần interstitial (cooldown / đếm số lần) — kit không áp luật nào,
  vì mỗi app một kiểu.
- Nạp trước: `load()` sớm ở màn trước, đừng gọi `load()` rồi `show()` liền — người dùng
  sẽ đứng chờ.

## JSON `ad_config` trên Firebase console

Một mảng phẳng, mỗi phần tử là một `AdUnit`:

```json
[
  {
    "placement": "splash_open",
    "format": "appOpen",
    "adUnitIDs": ["ca-app-pub-.../cao", "ca-app-pub-.../thap"],
    "timeoutSeconds": 5
  },
  { "placement": "home_inter",  "format": "interstitial", "adUnitID": "ca-app-pub-.../..." },
  {
    "placement": "home_banner",
    "format": "banner",
    "adUnitIDs": ["ca-app-pub-.../..."],
    "refreshSeconds": 60,
    "enable": false
  }
]
```

| Field | Bắt buộc | Ý nghĩa |
|---|---|---|
| `placement` | ✓ | Khoá nghiệp vụ app gọi tới |
| `format` | ✓ | `appOpen` / `banner` / `interstitial` / `rewarded` / `native` |
| `adUnitIDs` | ✓ | **Thác nước**: thử lần lượt từ đầu tới cuối, dừng ở id đầu tiên nạp được |
| `adUnitID` | — | Dạng một id, tương đương `adUnitIDs` một phần tử |
| `enable` | — | Thiếu là **bật**. Tắt riêng một vị trí mà không cần gỡ khỏi payload |
| `timeoutSeconds` | — | Chỉ có nghĩa với 3 loại toàn màn hình. Thiếu là 10s |
| `refreshSeconds` | — | Chỉ có nghĩa với banner/native. Thiếu là không tự nạp lại |
| `nativeStyle` | — | Chỉ có nghĩa với native: `320x190` / `320x250` / `fullScreen`. Thiếu hoặc gõ sai là `320x190` |

Khai `adUnitID` (một chuỗi) hay `adUnitIDs` (mảng) đều được — payload cũ chỉ có
`adUnitID` vẫn chạy y nguyên. Thiếu `enable` thì mặc định **bật** — quên khai flag không
được âm thầm tắt quảng cáo. Thiếu key `ad_config` hoặc JSON sai thì danh mục rỗng, tức
không quảng cáo nào chạy.

Tắt một vị trí = khai `"enable": false` cho vị trí đó, hoặc gọi `configure(units:)`
với bản `AdUnit` đã sửa cờ — manager cũ bị bỏ ngay, lần hỏi kế tiếp trả `nil`.

Đã bật auto-refresh cho banner/native ở AdMob console thì **đừng** khai `refreshSeconds`
— hai cơ chế sẽ cùng làm một việc.

Muốn có danh mục dùng tạm trước lần fetch đầu tiên thì đăng ký default:

```swift
await RemoteConfigService.configure(defaults: [
    "ad_config": AdRemoteConfig.jsonString(for: fallbackUnits) as NSString,
])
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

Mọi thứ nằm chung target `MonetKit`, gồm cả ads. Đổi lại, dependency nặng nào vào kit
là vào binary của **mọi** app dùng kit — cân nhắc trước khi thêm.
