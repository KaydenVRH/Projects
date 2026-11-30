import CoreGraphics
import Foundation

/// A window's own pixels, separated from whatever is behind it.
///
/// A translucent window can't be captured on its own: every capture API hands
/// back its see-through background as opaque grey. Composited over the desktop
/// it is right, but it carries the desktop with it. Composited twice — over
/// black, then over white — it gives itself away: over black a pixel is just
/// the window's own colour, already scaled by its opacity, and how much
/// brighter it gets over white is how much of the backdrop shows through. Its
/// blur doesn't get in the way: a blurred flat colour is the same flat colour.
enum Matte {
    /// One window cut out of the two captures, as a premultiplied image with
    /// real alpha. `rect` is in the captures' pixels.
    static func extract(black: CGImage, white: CGImage, rect: CGRect) -> (image: CGImage, translucent: Bool)? {
        let rect = rect.integral
        guard rect.width >= 1, rect.height >= 1,
              let b = pixels(of: black, in: rect), let w = pixels(of: white, in: rect) else { return nil }
        let width = Int(rect.width), height = Int(rect.height)

        var out = [UInt8](repeating: 0, count: width * height * 4)
        var seeThrough = 0
        b.withUnsafeBufferPointer { b in
            w.withUnsafeBufferPointer { w in
                out.withUnsafeMutableBufferPointer { out in
                    for i in stride(from: 0, to: out.count, by: 4) {
                        // Premultiplied RGBA.
                        let shows = (Int(w[i]) - Int(b[i]) + Int(w[i + 1]) - Int(b[i + 1]) + Int(w[i + 2]) - Int(b[i + 2])) / 3
                        let alpha = UInt8(clamping: 255 - max(0, shows))
                        out[i] = min(b[i], alpha)
                        out[i + 1] = min(b[i + 1], alpha)
                        out[i + 2] = min(b[i + 2], alpha)
                        out[i + 3] = alpha
                        if alpha < 245 && alpha > 10 { seeThrough += 1 }
                    }
                }
            }
        }
        guard let image = image(from: out, width: width, height: height) else { return nil }
        // Corners and anti-aliased edges are partly see-through in any window;
        // a translucent one is see-through across a good part of itself.
        return (image, seeThrough > width * height / 10)
    }

    private static let space = CGColorSpaceCreateDeviceRGB()
    private static let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

    /// The pixels of `rect` in a known layout: premultiplied RGBA, 8 bits.
    private static func pixels(of image: CGImage, in rect: CGRect) -> [UInt8]? {
        guard let cropped = image.cropping(to: rect) else { return nil }
        let width = Int(rect.width), height = Int(rect.height)
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let drawn: Bool = data.withUnsafeMutableBytes { raw in
            guard let context = CGContext(data: raw.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: space, bitmapInfo: bitmapInfo) else { return false }
            context.interpolationQuality = .none
            context.draw(cropped, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? data : nil
    }

    static func image(from data: [UInt8], width: Int, height: Int) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(data) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: width * 4, space: space, bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
