import CoreGraphics
import Testing
@testable import SimplerMacCore

@Suite struct MenuBarIconDrawingTests {
    /// The alpha of the pixel at a point, in points with y up, of an image drawn at scale 2.
    private func alpha(of image: CGImage, at point: CGPoint) -> UInt8 {
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        // The buffer's first row is the top of the image.
        let x = Int(point.x * 2), y = height - 1 - Int(point.y * 2)
        return pixels[(y * width + x) * 4 + 3]
    }

    private func center(_ rect: CGRect) -> CGPoint { CGPoint(x: rect.midX, y: rect.midY) }

    /// On, like the app icon: a solid knob at the right. Off: a hollow knob at the left.
    @Test func theKnobShowsWhetherSomethingIsWorking() throws {
        let on = try #require(MenuBarIconDrawing.image(isOn: true))
        let off = try #require(MenuBarIconDrawing.image(isOn: false))
        let right = MenuBarIconDrawing.knobRect(isOn: true)
        let left = MenuBarIconDrawing.knobRect(isOn: false)
        #expect(right.midX > left.midX)

        #expect(alpha(of: on, at: center(right)) == 255)
        #expect(alpha(of: on, at: center(left)) < 128)
        // Hollow: clear in the middle, inked at its edge.
        #expect(alpha(of: off, at: center(left)) == 0)
        #expect(alpha(of: off, at: CGPoint(x: left.minX + 0.75, y: left.midY)) > 128)
        #expect(alpha(of: off, at: center(right)) == 0)
    }

    @Test func itFitsItsSize() {
        let bounds = CGRect(origin: .zero, size: MenuBarIconDrawing.size)
        #expect(bounds.contains(MenuBarIconDrawing.knobRect(isOn: true)))
        #expect(bounds.contains(MenuBarIconDrawing.knobRect(isOn: false)))
    }
}
