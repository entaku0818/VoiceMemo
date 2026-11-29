import XCTest
import UIKit
import ComposableArchitecture
@testable import VoiLog

@MainActor
final class AppIconExportTests: XCTestCase {
    func testRGBParserBoundariesAndNormalization() {
        for (input, expected) in [("#000000", "#000000"), ("ffffff", "#FFFFFF"),
                                  (" #aBc\n", "#AABBCC"), ("123abc", "#123ABC"), ("#F00", "#FF0000")] {
            XCTAssertEqual(AppIconRGB(input)?.hex, expected)
        }
        for input in ["", "#", "12", "1234", "#12345", "#1234567", "#FFFFFFFF", "##123ABC",
                      "#GG0000", "0x123456", "#１２３", "#ab cd0", "#💚💚💚", "+12345", "#12\n3456"] {
            XCTAssertNil(AppIconRGB(input), input)
        }
    }

    func testRendererExactSRGBPixelsAndMicrophone() throws {
        for hex in ["#000000", "#FFFFFF", "#123ABC", "#FF0001"] {
            let color = try XCTUnwrap(AppIconRGB(hex))
            let png = try AppIconImageExporter.png(color: color)
            XCTAssertEqual(Array(png.prefix(8)), [137, 80, 78, 71, 13, 10, 26, 10])
            let cg = try XCTUnwrap(UIImage(data: png)?.cgImage)
            XCTAssertEqual(cg.width, 1024)
            XCTAssertEqual(cg.height, 1024)
            XCTAssertEqual(cg.colorSpace?.name, CGColorSpace.sRGB)
            var pixels = [UInt8](repeating: 0, count: 1024 * 1024 * 4)
            try pixels.withUnsafeMutableBytes { buffer in
                let context = try XCTUnwrap(CGContext(
                    data: buffer.baseAddress, width: 1024, height: 1024,
                    bitsPerComponent: 8, bytesPerRow: 4096, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
                ))
                context.draw(cg, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
            }
            for (x, y) in [(0, 0), (1023, 1023), (200, 200)] {
                let offset = (y * 1024 + x) * 4
                XCTAssertEqual(Array(pixels[offset..<offset + 4]), [color.red, color.green, color.blue, 255])
            }
            let center = (512 * 1024 + 512) * 4
            XCTAssertEqual(Array(pixels[center..<center + 4]), [255, 255, 255, 255])
            XCTAssertTrue(stride(from: 3, to: pixels.count, by: 4).allSatisfy { pixels[$0] == 255 })
        }
    }

    func testSnapshotIsUniqueImmutableAndPrunesOnlyExpiredOwnedPNGs() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let color = try XCTUnwrap(AppIconRGB("#123abc"))
        let first = try AppIconImageExporter.snapshot(data: Data([1]), color: color, root: root)
        let unrelated = first.deletingLastPathComponent().appendingPathComponent("unrelated.png")
        try Data([7]).write(to: unrelated)
        let second = try AppIconImageExporter.snapshot(data: Data([2]), color: color, root: root)
        XCTAssertNotEqual(first, second)
        XCTAssertTrue(first.lastPathComponent.hasPrefix("VoiLog-Icon-123ABC-"))
        XCTAssertEqual(try Data(contentsOf: first), Data([1]))
        XCTAssertEqual(try Data(contentsOf: second), Data([2]))
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -90_000)], ofItemAtPath: first.path)
        _ = try AppIconImageExporter.snapshot(data: Data([3]), color: color, root: root)
        XCTAssertFalse(FileManager.default.fileExists(atPath: first.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: second.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: unrelated.path))
    }

    func testValidInputSavesNormalizedAndFreshStateRestoresIt() async {
        let saved = LockIsolated<String?>(nil)
        let store = TestStore(initialState: AppIconExportFeature.State(hasPurchasedPremium: true)) {
            AppIconExportFeature()
        } withDependencies: {
            $0.userDefaults.setCustomAppIconHex = { value in saved.setValue(value) }
        }
        await store.send(.codeChanged("#aBc")) { $0.code = "#aBc" }
        await store.receive(.previewReady("#AABBCC", Data())) {
            $0.previewHex = "#AABBCC"
            $0.png = Data()
        }
        XCTAssertEqual(saved.value, "#AABBCC")
        await store.send(.codeChanged("#12")) {
            $0.code = "#12"
            $0.previewHex = nil
            $0.png = nil
        }
        XCTAssertFalse(store.state.canExport)
        XCTAssertEqual(saved.value, "#AABBCC")
        let restored = TestStore(initialState: AppIconExportFeature.State(hasPurchasedPremium: true)) {
            AppIconExportFeature()
        } withDependencies: {
            $0.userDefaults.customAppIconHex = { saved.value }
        }
        await restored.send(.onAppear) { $0.code = "#AABBCC" }
        await restored.receive(.previewReady("#AABBCC", Data())) {
            $0.previewHex = "#AABBCC"
            $0.png = Data()
        }
    }

    func testSnapshotShareFailureRetryAndLockedAccess() async {
        var initial = AppIconExportFeature.State(hasPurchasedPremium: true)
        initial.png = Data([9])
        initial.previewHex = "#0066CC"
        let store = TestStore(initialState: initial) { AppIconExportFeature() } withDependencies: {
            $0.appIconImageClient.snapshot = { _, _ in throw NSError(domain: "disk", code: 1) }
        }
        await store.send(.shareTapped) { $0.isExporting = true }
        await store.receive(.shareFailed) {
            $0.isExporting = false
            $0.errorMessage = String(localized: "アイコン画像を作成できませんでした。もう一度お試しください。")
        }
        let url = URL(fileURLWithPath: "/VoiLog-Icon-0066CC-snapshot.png")
        store.dependencies.appIconImageClient.snapshot = { data, color in
            XCTAssertEqual(data, Data([9]))
            XCTAssertEqual(color.hex, "#0066CC")
            return url
        }
        await store.send(.shareTapped) { $0.isExporting = true; $0.errorMessage = nil }
        await store.receive(.shareReady(url)) {
            $0.isExporting = false
            $0.shareItem = .init(url: url)
        }
        await store.send(.shareDismissed) { $0.shareItem = nil }
        let locked = TestStore(initialState: AppIconExportFeature.State()) { AppIconExportFeature() }
        await locked.send(.codeChanged("#123ABC"))
        await locked.send(.shareTapped)
    }

    func testStalePreviewAndInvalidSavedValueCannotEnableShare() async {
        let store = TestStore(initialState: AppIconExportFeature.State(hasPurchasedPremium: true)) {
            AppIconExportFeature()
        } withDependencies: { $0.userDefaults.customAppIconHex = { "invalid" } }
        await store.send(.onAppear)
        await store.receive(.previewReady("#0066CC", Data())) {
            $0.previewHex = "#0066CC"; $0.png = Data()
        }
        await store.send(.codeChanged("#12345Z")) {
            $0.code = "#12345Z"; $0.previewHex = nil; $0.png = nil
        }
        await store.send(.previewReady("#0066CC", Data([1])))
        await store.send(.shareTapped)
        XCTAssertFalse(store.state.isIncomplete)
        XCTAssertFalse(store.state.canExport)
    }
}
