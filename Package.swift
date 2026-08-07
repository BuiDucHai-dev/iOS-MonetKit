// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "MonetKit",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        // Một product duy nhất, ads nằm luôn bên trong.
        //
        // ĐÁNH ĐỔI: chỉ cần *link* GoogleMobileAds là SDK tự kiểm tra
        // `GADApplicationIdentifier` lúc app launch và raise
        // `GADInvalidInitializationException` khi thiếu key đó — kể cả khi không ai gọi
        // `MonetAds.shared.start()`. Nên mọi app dùng `MonetKit`, kể cả app không chạy
        // quảng cáo, BẮT BUỘC khai `GADApplicationIdentifier` trong Info.plist.
        .library(
            name: "MonetKit",
            targets: ["MonetKit"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/firebase/firebase-ios-sdk", from: "10.0.0"),
        .package(
            // 13.x trở lên: `largeAnchoredAdaptiveBanner(width:)` chỉ có từ SDK 13,
            // thay cho `currentOrientationAnchoredAdaptiveBanner` đã deprecated.
            url: "https://github.com/googleads/swift-package-manager-google-mobile-ads.git",
            from: "13.0.0"
        )
    ],
    targets: [
        .target(
            name: "MonetKit",
            dependencies: [
                .product(name: "FirebaseAnalytics", package: "firebase-ios-sdk"),
                .product(name: "FirebaseRemoteConfig", package: "firebase-ios-sdk"),
                .product(
                    name: "GoogleMobileAds",
                    package: "swift-package-manager-google-mobile-ads"
                )
            ],
            // `AdsConfig.json` — danh mục vị trí và bảng chuỗi mặc định, ship kèm kit.
            // App sửa thẳng file này, hoặc trỏ sang file của riêng nó bằng
            // `AdConfigSource.appFile(name:)`, hoặc lấy từ Firebase bằng `.remoteConfig`.
            resources: [.process("Ads/Resources")]
        ),
        .testTarget(
            name: "MonetKitTests",
            dependencies: ["MonetKit"]
        )
    ]
)
