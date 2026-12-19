// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ThorVG",
    platforms: [.macOS(.v12), .iOS(.v15)],
    products: [
        .library(name: "ThorVG", targets: ["ThorVG"]),
    ],
    dependencies: [
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", .upToNextMinor(from: "0.9.19")),
    ],
    targets: [
        // Swift API: Animation and Animations.
        .target(
            name: "ThorVG",
            dependencies: [
                "CThorVG",
                .product(name: "ZIPFoundation", package: "ZIPFoundation"),
            ],
            path: "swift/ThorVG"
        ),
        // The ThorVG library itself, exposed to Swift through its C API.
        .target(
            name: "CThorVG",
            path: ".",
            exclude: [
                "src/renderer/gpu_engine",
                "src/modules/lottie/jerryscript",
                "src/modules/sfnt/tvgOtfReader.cpp",
                "src/modules/lottie/rapidjson/LICENSE",
                "src/common/meson.build",
                "src/renderer/meson.build",
                "src/renderer/cpu_engine/meson.build",
                "src/modules/raw/meson.build",
                "src/modules/svg/meson.build",
                "src/modules/sfnt/meson.build",
                "src/modules/lottie/meson.build",
                "src/bindings/capi/meson.build",
                "src/modules/png/static/load/meson.build",
                "src/modules/jpg/static/meson.build",
                "src/modules/webp/static/meson.build",
                "src/modules/webp/static/dec/meson.build",
                "src/modules/webp/static/dsp/meson.build",
                "src/modules/webp/static/utils/meson.build",
                "src/modules/webp/static/webp/meson.build",
                "src/modules/webp/static/LICENSE",
            ],
            sources: [
                "src/common",
                "src/renderer",
                "src/modules/raw",
                "src/modules/svg",
                "src/modules/sfnt",
                "src/modules/lottie",
                "src/bindings/capi",
                "src/modules/png/static/load",
                "src/modules/jpg/static",
                "src/modules/webp/static",
            ],
            publicHeadersPath: "src/bindings/capi",
            cxxSettings: [
                .headerSearchPath("swift"),
                .headerSearchPath("inc"),
                .headerSearchPath("src/common"),
                .headerSearchPath("src/renderer"),
                .headerSearchPath("src/renderer/cpu_engine"),
                .headerSearchPath("src/modules/raw"),
                .headerSearchPath("src/modules/svg"),
                .headerSearchPath("src/modules/sfnt"),
                .headerSearchPath("src/modules/lottie"),
                .headerSearchPath("src/modules/png/static/load"),
                .headerSearchPath("src/modules/jpg/static"),
                .headerSearchPath("src/modules/webp/static"),
                .define("TVG_STATIC"),
            ]
        ),
    ],
    cxxLanguageStandard: .cxx14
)
