import CoreML
import CoreImage
import Foundation

enum PhotoModels {
    static let side = 256
    static let plane = side * side
    static let directory: URL = {
        #if SWIFT_PACKAGE
        return URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Resources/Models")
        #else
        return Bundle.main.resourceURL!.appendingPathComponent("Models")
        #endif
    }()

    private static func load(_ name: String, units: MLComputeUnits) throws -> MLModel {
        let config = MLModelConfiguration()
        config.computeUnits = units
        return try MLModel(contentsOf: directory.appendingPathComponent(name + ".mlmodelc"), configuration: config)
    }

    private static let denoiser = Result { try load("Clean", units: .all) }
    // Automatic compute selection produced incorrect chroma on the test Mac.
    private static let colorizer = Result { try load("Color", units: .cpuOnly) }

    private static func input() throws -> MLMultiArray {
        try MLMultiArray(shape: [1, 3, 256, 256], dataType: .float32)
    }

    private static func predict(_ model: MLModel, _ pixels: MLMultiArray, channels: Int) throws -> [Float] {
        try Task.checkCancellation()
        let features = try MLDictionaryFeatureProvider(dictionary: ["pixels": MLFeatureValue(multiArray: pixels)])
        let prediction = try model.prediction(from: features)
        try Task.checkCancellation()
        guard let output = prediction.featureValue(for: "prediction")?.multiArrayValue,
              output.dataType == .float32, output.shape.map({ $0.intValue }) == [1, channels, side, side] else {
            throw Problem("The photo model returned an unexpected image size.")
        }
        let stride = output.strides.map { $0.intValue }
        let ptr = output.dataPointer.assumingMemoryBound(to: Float.self)
        var values = [Float](repeating: 0, count: channels * plane)
        for channel in 0..<channels {
            for y in 0..<side {
                let row = channel * stride[1] + y * stride[2]
                for x in 0..<side {
                    let value = ptr[row + x * stride[3]]
                    guard value.isFinite else { throw Problem("The model returned invalid colors.") }
                    values[channel * plane + y * side + x] = value
                }
            }
        }
        return values
    }

    private static func bitmap(_ image: CGImage, width: Int, height: Int) throws -> CGContext {
        guard let context = CGContext(data:nil, width:width, height:height, bitsPerComponent:8,
            bytesPerRow:width * 4, space:Engine.rgb, bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw Problem("Unable to allocate memory for this scan.")
        }
        context.interpolationQuality = .high
        context.draw(image, in:CGRect(x:0, y:0, width:width, height:height))
        return context
    }

    static func restore(_ image: CGImage, progress: (String) -> Void) throws -> CGImage {
        let model = try denoiser.get()
        let w = image.width, h = image.height
        let source = try bitmap(image, width:w, height:h)
        let destination = try bitmap(image, width:w, height:h)
        guard let src = source.data?.assumingMemoryBound(to:UInt8.self),
              let dst = destination.data?.assumingMemoryBound(to:UInt8.self) else { throw Problem("Can't read pixels.") }
        defer { withExtendedLifetime(source) {} }
        // The 20 convolution layers need 20 surrounding pixels. Discard that border at every join.
        let margin = 20
        let step = side - 2 * margin
        let total = ((w + step - 1) / step) * ((h + step - 1) / step)
        let tensor = try input()
        let floats = tensor.dataPointer.assumingMemoryBound(to:Float.self)
        var tile = 0
        for top in stride(from:0, to:h, by:step) {
            for left in stride(from:0, to:w, by:step) {
                try Task.checkCancellation()
                tile += 1
                progress("Removing noise · Tile \(tile) of \(total)")
                try autoreleasepool {
                    for y in 0..<side {
                        let row = min(h - 1, max(0, top + y - margin)) * w
                        for x in 0..<side {
                            let start = 4 * (row + min(w - 1, max(0, left + x - margin)))
                            let alpha = Float(max(1,src[start + 3]))
                            let index = y * side + x
                            for c in 0..<3 { floats[c * plane + index] = Float(src[start + c]) / alpha }
                        }
                    }
                    let output = try predict(model, tensor, channels:3)
                    for y in 0..<min(h - top, step) {
                        for x in 0..<min(w - left, step) {
                            let start = 4 * ((top + y) * w + left + x)
                            let index = (y + margin) * side + x + margin
                            let alpha = Float(src[start + 3])
                            for c in 0..<3 {
                                dst[start + c] = UInt8(clamping:Int((output[c * plane + index] * alpha).rounded()))
                            }
                        }
                    }
                }
            }
        }
        guard let result = destination.makeImage() else { throw Problem("Unable to finish cleanup.") }
        return result
    }

    static func colorMap(_ image: CGImage) throws -> CGImage {
        let model = try colorizer.get()
        for size in [side, 160, 128] {
            if let map = try predictColors(image, model:model, size:size) { return map }
        }
        throw Problem("DDColor found very little color. Turn off Use on-device AI to try a warm tint.")
    }

    private static func predictColors(_ image: CGImage, model: MLModel, size: Int) throws -> CGImage? {
        let context = try bitmap(image, width:size, height:size)
        let inset = (side - size) / 2
        guard let bytes = context.data?.assumingMemoryBound(to:UInt8.self) else { throw Problem("Can't read pixels.") }
        let tensor = try input()
        let pixels = tensor.dataPointer.assumingMemoryBound(to:Float.self)
        // Retry weak predictions at a different scene scale. Extend the nearest
        // pixels into the margin, then crop the prediction back to the photo.
        for row in 0..<side {
            let sy = min(size - 1, max(0, row - inset))
            for col in 0..<side {
                let sx = min(size - 1, max(0, col - inset))
                let offset = (sy * size + sx) * 4
                let gray = (0.299 * Float(bytes[offset]) + 0.587 * Float(bytes[offset+1]) +
                            0.114 * Float(bytes[offset+2])) / 255
                for c in 0..<3 { pixels[c * plane + row * side + col] = gray }
            }
        }
        let ab = try predict(model, tensor, channels:2)
        var chromaticPixels = 0
        // DDColor predicts CIE Lab a* and b*. Convert with D65 and the input lightness.
        func xyz(_ f: Float) -> Float { f > 0.206897 ? f*f*f : (116*f - 16)/903.3 }
        func encoded(_ value: Float) -> UInt8 {
            let linear = min(1, max(0, value))
            let gamma = linear <= 0.0031308 ? linear * 12.92 : 1.055 * powf(linear, 1/2.4) - 0.055
            return UInt8(clamping:Int((255 * gamma).rounded()))
        }
        for i in 0..<(size * size) {
            let index = (i / size + inset) * side + i % size + inset
            let gray = pixels[index]
            if abs(ab[index]) + abs(ab[plane+index]) > 3 { chromaticPixels += 1 }
            let y = gray <= 0.04045 ? gray/12.92 : powf((gray+0.055)/1.055, 2.4)
            let fy = y > 0.008856 ? cbrtf(y) : (903.3*y+16)/116
            let x = 0.95047 * xyz(fy + ab[index]/500)
            let z = 1.08883 * xyz(fy - ab[plane+index]/200)
            bytes[4*i] = encoded(3.24045*x - 1.53714*y - 0.49853*z)
            bytes[4*i+1] = encoded(-0.96927*x + 1.87601*y + 0.04156*z)
            bytes[4*i+2] = encoded(0.05564*x - 0.20403*y + 1.05723*z)
            bytes[4*i+3] = 255
        }
        guard chromaticPixels > size * size / 50 else { return nil }
        guard let map = context.makeImage() else { throw Problem("Unable to finish colorization.") }
        return map
    }
}
