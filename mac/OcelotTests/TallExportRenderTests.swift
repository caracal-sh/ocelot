import AppKit
import XCTest
@testable import Ocelot

/// Exports of tall artboards: the snapshot has exactly the export's pixels (no redraw from a Retina-sized snapshot, which
/// blurred every export and was why pages taller than 4096 px fell back to 1×), and a page taller than one band
/// (`OffscreenRenderer.bandPixels`) is stitched without a seam.
@MainActor
final class TallExportRenderTests: XCTestCase {
    /// 1-CSS-px black and white stripes in 100 px bands: at the top, across the first band boundary, and at the bottom.
    private func page(height: Int, seamTop: Int) -> String {
        let stripes = "repeating-linear-gradient(to bottom,#000 0,#000 1px,#fff 1px,#fff 2px)"
        return """
        <!doctype html><html><head><meta charset="utf-8"><style>html,body{margin:0;height:100%;overflow:hidden}
        [data-ocelot-root]{position:relative;width:100%;height:100%;background:#fff}
        .band{position:absolute;left:100px;width:400px;height:100px;background:\(stripes)}
        </style></head><body><div data-ocelot-root data-node-id="ab">
          <div class="band" style="top:20px"></div>
          <div class="band" style="top:\(seamTop)px"></div>
          <div class="band" style="top:\(height - 120)px"></div>
        </div></body></html>
        """
    }

    /// Share of sampled pixels in a stripe band that are near black or near white (blurred stripes turn grey).
    private func crisp(_ rep: NSBitmapImageRep, cssTop: Int, scale: Double) -> Double {
        var extreme = 0, total = 0
        for y in Int(Double(cssTop + 10) * scale)..<Int(Double(cssTop + 90) * scale) {
            for x in stride(from: Int(150 * scale), to: Int(450 * scale), by: 7) {
                guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                let v = (c.redComponent + c.greenComponent + c.blueComponent) / 3
                if v < 0.15 || v > 0.85 { extreme += 1 }
                total += 1
            }
        }
        return total == 0 ? 0 : Double(extreme) / Double(total)
    }

    func testTallPageAtTwoTimesIsSharpFromTopToBottomAcrossBands() async throws {
        let height = 5000, scale = 2.0
        // The first band ends at pixel row bandPixels, CSS row bandPixels / 2: the middle stripe band straddles it.
        let seam = OffscreenRenderer.bandPixels / 2 - 50
        let result = try await OffscreenRenderer.shared.render(SnapshotRequest(html: page(height: height, seamTop: seam), width: 1440, height: Double(height), scale: scale, nodeId: "ab", transparent: false))
        let rep = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(Data(base64Encoded: result.png))))
        XCTAssertEqual(rep.pixelsWide, 2880)
        XCTAssertEqual(rep.pixelsHigh, 10_000)
        XCTAssertGreaterThan(crisp(rep, cssTop: 20, scale: scale), 0.95, "top")
        XCTAssertGreaterThan(crisp(rep, cssTop: seam, scale: scale), 0.95, "across the band boundary")
        XCTAssertGreaterThan(crisp(rep, cssTop: height - 120, scale: scale), 0.95, "bottom")
    }

    func testOneTimesIsSharpToo() async throws {
        let result = try await OffscreenRenderer.shared.render(SnapshotRequest(html: page(height: 600, seamTop: 300), width: 800, height: 600, scale: 1, nodeId: "ab", transparent: false))
        let rep = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(Data(base64Encoded: result.png))))
        XCTAssertEqual(rep.pixelsWide, 800)
        XCTAssertEqual(rep.pixelsHigh, 600)
        XCTAssertGreaterThan(crisp(rep, cssTop: 20, scale: 1), 0.95)
    }
}
