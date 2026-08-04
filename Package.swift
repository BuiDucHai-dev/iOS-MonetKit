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
        )
    ],
    // TẠM TẮT ADS.
    //
    // Chỉ cần *link* GoogleMobileAds là SDK tự kiểm tra `GADApplicationIdentifier`
    // lúc app launch và raise `GADInvalidInitializationException` khi thiếu key đó —
    // kể cả khi không ai gọi `MonetAds.shared.start()`. App iOS-QrCode chưa dùng ads
    // nên gỡ hẳn SDK khỏi build thay vì khai một app ID giả.
    //
    // Code trong `Sources/MonetKit/Ads/` vẫn nằm nguyên trên đĩa. Bật lại ads =
    // trả lại dependency GoogleMobileAds + xoá hai dòng `exclude:` bên dưới.
    dependencies: [
        .package(url: "https://github.com/firebase/firebase-ios-sdk", from: "10.0.0")
    ],
    targets: [
        .target(
            name: "MonetKit",
            dependencies: [
                .product(name: "FirebaseAnalytics", package: "firebase-ios-sdk"),
                .product(name: "FirebaseRemoteConfig", package: "firebase-ios-sdk")
            ],
            exclude: ["Ads"]
        ),
        .testTarget(
            name: "MonetKitTests",
            dependencies: ["MonetKit"],
            exclude: ["AdUnitTests.swift"]
        )
    ]
)
