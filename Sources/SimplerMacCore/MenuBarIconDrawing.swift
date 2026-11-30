import CoreGraphics

/// Draws the menu bar item: the app icon's switch, small and in one color, so the system can
/// draw it as a template image in the menu bar's own color.
///
/// - On (something is working): the track faintly filled with its outline, and a solid knob
///   at the right end, like the app icon.
/// - Off (nothing is working, because the app waits for system access or every switch is
///   off): the outline alone, and a hollow knob at the left end.
public enum MenuBarIconDrawing {
    /// The image's size, in points.
    public static let size = CGSize(width: 24, height: 16)

    /// The switch's pill, in points, y up.
    static let track = CGRect(x: 1, y: 2, width: 22, height: 12)
    static let line: CGFloat = 1.5
    static let knobInset: CGFloat = 2.75

    /// Where the knob sits, in points, y up.
    public static func knobRect(isOn: Bool) -> CGRect {
        let diameter = track.height - knobInset * 2
        let x = isOn ? track.maxX - knobInset - diameter : track.minX + knobInset
        return CGRect(x: x, y: track.minY + knobInset, width: diameter, height: diameter)
    }

    /// Draws the switch in black on a clear context of `size` points, y up. Scale the context
    /// first for a Retina image.
    public static func draw(in context: CGContext, isOn: Bool) {
        let black = CGColor(gray: 0, alpha: 1)
        let outline = track.insetBy(dx: line / 2, dy: line / 2)
        let radius = outline.height / 2
        let path = CGPath(roundedRect: outline, cornerWidth: radius, cornerHeight: radius, transform: nil)
        if isOn {
            context.addPath(path)
            context.setFillColor(CGColor(gray: 0, alpha: 0.3))
            context.fillPath()
        }
        context.addPath(path)
        context.setStrokeColor(black)
        context.setLineWidth(line)
        context.strokePath()

        let knob = knobRect(isOn: isOn)
        if isOn {
            context.setFillColor(black)
            context.fillEllipse(in: knob)
        } else {
            context.setStrokeColor(black)
            context.setLineWidth(line)
            context.strokeEllipse(in: knob.insetBy(dx: line / 2, dy: line / 2))
        }
    }

    /// The switch drawn on a clear image at `scale` pixels per point, for tests and renders.
    public static func image(isOn: Bool, scale: CGFloat = 2) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.scaleBy(x: scale, y: scale)
        draw(in: context, isOn: isOn)
        return context.makeImage()
    }
}
