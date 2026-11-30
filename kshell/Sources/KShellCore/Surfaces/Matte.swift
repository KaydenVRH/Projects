import CoreGraphics
import CoreImage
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
    /// real alpha. `rect` is in the captures' pixels, top-left origin.
    ///
    /// On the GPU: a couple of full-screen windows at Retina size took ~55 ms
    /// a switch on the CPU, all of it before the new workspace could move.
    static func extract(black: CGImage, white: CGImage, rect: CGRect) -> (image: CGImage, translucent: Bool)? {
        let rect = rect.integral
        guard rect.width >= 1, rect.height >= 1, let kernel else { return nil }
        // Core Image keeps what it made of a CGImage keyed by the image, and
        // a capture allocated where a freed one was came back with the freed
        // one's pixels: a stale backdrop, a wrong matte. Start clean.
        context.clearCaches()
        // Core Image counts from the bottom.
        let area = CGRect(x: rect.minX, y: CGFloat(black.height) - rect.maxY, width: rect.width, height: rect.height)
        // Raw values throughout: the arithmetic is on what was captured, not
        // on colours converted for display.
        let raw: [CIImageOption: Any] = [.colorSpace: NSNull()]
        let b = CIImage(cgImage: black, options: raw).cropped(to: area)
        let w = CIImage(cgImage: white, options: raw).cropped(to: area)
        guard let matte = kernel.apply(extent: area, arguments: [b, w]),
              let image = context.createCGImage(matte, from: area, format: .RGBA8,
                                                colorSpace: black.colorSpace ?? space) else { return nil }

        // Corners and anti-aliased edges are partly see-through in any window;
        // a translucent one is see-through across a good part of itself.
        let average = matte.applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: area)])
        var pixel = [UInt8](repeating: 255, count: 4)
        context.render(average, toBitmap: &pixel, rowBytes: 4, bounds: average.extent, format: .RGBA8, colorSpace: nil)
        return (image, pixel[3] < 230)
    }

    /// Over black a pixel is its own colour times its opacity; how much
    /// brighter it is over white is how much shows through.
    private static let kernel = CIColorKernel(source: """
        kernel vec4 matte(__sample black, __sample white) {
            float shows = (white.r - black.r + white.g - black.g + white.b - black.b) / 3.0;
            float alpha = clamp(1.0 - shows, 0.0, 1.0);
            return vec4(min(black.rgb, vec3(alpha)), alpha);
        }
        """)

    private static let context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])

    private static let space = CGColorSpaceCreateDeviceRGB()
    private static let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

    static func image(from data: [UInt8], width: Int, height: Int) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(data) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: width * 4, space: space, bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
