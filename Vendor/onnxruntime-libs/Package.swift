// swift-tools-version: 5.9
import PackageDescription

// Stands in for github.com/csukuangfj/onnxruntime-libs 1.28.2, which sherpa-onnx 2.0.4 asks for.
// Its macOS archives hold broken links that Xcode 27.3 refuses to unpack, and Xcode fetches
// them even for an iPhone app. This offers only the iPhone archives, with the original
// addresses and checksums; the macOS names have to exist, so they point there as well.
// When sherpa-onnx is updated: match its version, or remove this if the archives are fixed.
let release = "https://github.com/csukuangfj/onnxruntime-libs/releases/download/v1.28.2"
let package = Package(
    name: "onnxruntime-libs",
    platforms: [.macOS(.v10_15), .iOS(.v15)],
    products: [
        .library(name: "onnxruntime-ios", targets: ["OnnxruntimeIOS"]),
        .library(name: "onnxruntime-macos", targets: ["OnnxruntimeIOS"]),
        .library(name: "onnxruntime-ios-shared", targets: ["OnnxruntimeIOSShared"]),
        .library(name: "onnxruntime-macos-shared", targets: ["OnnxruntimeIOSShared"]),
    ],
    targets: [
        .binaryTarget(
            name: "OnnxruntimeIOS",
            url: "\(release)/onnxruntime-ios-static-xcframework-1.28.2.xcframework.zip",
            checksum: "2c2299acbb461d26d4bac4bc85985d40e7c7177ed6072703ae0846d88b0b4599"),
        .binaryTarget(
            name: "OnnxruntimeIOSShared",
            url: "\(release)/onnxruntime-ios-shared-xcframework-1.28.2.xcframework.zip",
            checksum: "d955b44322de53cc0be60e4939c89e46c2ba9dc0e9eef7f25ec8c73427ac6546"),
    ]
)
