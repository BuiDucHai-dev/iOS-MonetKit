// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "MonetKit",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "MonetKit",
            targets: ["MonetKit"]
        ),
        // Ads tách thành product riêng, KHÔNG nằm trong `MonetKit`.
        //
        // Chỉ cần *link* GoogleMobileAds là SDK tự kiểm tra `GADApplicationIdentifier`
        // lúc app launch và raise `GADInvalidInitializationException` khi thiếu key đó —
        // kể cả khi không ai gọi `MonetAds.shared.start()`. App nào chưa chạy ads thì
        // chỉ thêm product `MonetKit`, SDK không vào binary, không có gì để crash.
        //
        // Chạy ads = thêm product `MonetAds` vào target của app + khai
        // `GADApplicationIdentifier` trong Info.plist.
        .library(
            name: "MonetAds",
            targets: ["MonetAds"]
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
                .product(name: "FirebaseRemoteConfig", package: "firebase-ios-sdk")
            ]
        ),
        .target(
            name: "MonetAds",
            dependencies: [
                "MonetKit",
                .product(
                    name: "GoogleMobileAds",
                    package: "swift-package-manager-google-mobile-ads"
                )
            ]
        ),
        .testTarget(
            name: "MonetKitTests",
            dependencies: ["MonetKit"]
        ),
        .testTarget(
            name: "MonetAdsTests",
            dependencies: ["MonetAds"]
        )
    ]
)
