import AppKit
import CoreImage
import Metal
import ImageIO
import UniformTypeIdentifiers

struct Problem: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct Photo {
    let source: URL?
    let name: String
    let image: CGImage
    let hasAlpha: Bool
    var metadata: [CFString:Any] = [:]

    // Retain only fields that still describe the capture after rotation and resizing.
    static func captureMetadata(_ props: [CFString:Any]) -> [CFString:Any] {
        var saved: [CFString:Any] = [:]
        let allowed: [CFString:Set<CFString>] = [
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal,
                kCGImagePropertyExifDateTimeDigitized, kCGImagePropertyExifFNumber,
                kCGImagePropertyExifExposureTime, kCGImagePropertyExifISOSpeedRatings,
                kCGImagePropertyExifFocalLength, kCGImagePropertyExifLensModel],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFArtist,
                kCGImagePropertyTIFFCopyright, kCGImagePropertyTIFFMake, kCGImagePropertyTIFFModel,
                kCGImagePropertyTIFFImageDescription, kCGImagePropertyTIFFDateTime]
        ]
        for (group, keys) in allowed {
            if let values = props[group] as? [CFString:Any] {
                let selected = values.filter { keys.contains($0.key) }
                if !selected.isEmpty { saved[group] = selected }
            }
        }
        return saved
    }
    var size: String { "\(image.width) × \(image.height)" }
    static let types: [UTType] = [.jpeg, .png, .webP, .tiff, .heic]
    static let limit = 128 * 1024 * 1024

    static func read(_ url: URL?, data: Data? = nil) throws -> Photo {
        let src: CGImageSource?
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        if let url {
            let info = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard info.isRegularFile == true, let bytes = info.fileSize, bytes <= limit else {
                throw Problem("Choose an image file up to 128 MiB.")
            }
            src = CGImageSourceCreateWithURL(url as CFURL, options)
        } else if let data, data.count <= limit {
            src = CGImageSourceCreateWithData(data as CFData, options)
        } else { throw Problem("Paste an image up to 128 MiB.") }
        guard let src, let type = CGImageSourceGetType(src),
              types.contains(where: { $0.identifier == type as String }),
              CGImageSourceGetCount(src) == 1,
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString:Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int, w > 0, h > 0
        else { throw Problem("Choose one valid JPEG, PNG, WebP, HEIC or single-page TIFF image.") }
        guard w <= 24_000_000 / h, max(w,h) <= 16384 else {
            throw Problem("This photo is \(w) × \(h). Choose a copy up to 24 MP and 16,384 pixels per side.")
        }
        let settings: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,
            kCGImageSourceCreateThumbnailWithTransform:true, kCGImageSourceThumbnailMaxPixelSize:max(w,h),
            kCGImageSourceShouldCacheImmediately:true]
        guard let image = CGImageSourceCreateThumbnailAtIndex(src, 0, settings as CFDictionary),
              CGImageSourceGetStatusAtIndex(src, 0) == .statusComplete else {
            throw Problem("The image could not be decoded completely.")
        }
        return Photo(source:url, name:url?.lastPathComponent ?? "Pasted image", image:image,
                     hasAlpha:props[kCGImagePropertyHasAlpha] as? Bool ?? false, metadata:captureMetadata(props))
    }
}

enum Mode: String, CaseIterable {
    case automatic = "Automatic", restore = "Restore", enlarge = "Enlarge", color = "Colorize"
    var explanation: String {
        switch self {
        case .automatic: return "Pick a mode by image size"
        case .restore: return "Reduce noise in a scan"
        case .enlarge: return "Resize and sharpen up to 2×"
        case .color: return "Estimate colors for a photo"
        }
    }
    var symbol: String {
        switch self {
        case .automatic: return "wand.and.stars"
        case .restore: return "slider.horizontal.3"
        case .enlarge: return "arrow.up.left.and.arrow.down.right"
        case .color: return "paintpalette"
        }
    }
}
struct Recipe {
    var mode: Mode = .automatic
    var scale = 1.6
    var cleanup = true
    var protect = true
    var useAI = true
    func resolved(_ image: CGImage) -> Recipe {
        var r = self
        if mode == .automatic {
            r.mode = max(image.width,image.height) <= 720 ? .enlarge : .restore
            r.scale = 1.6
        }
        if r.mode != .enlarge { r.scale = 1 }
        return r
    }
    func dimensions(_ image: CGImage) -> (Int,Int) {
        let factor = resolved(image).scale
        return (Int((Double(image.width)*factor).rounded()),Int((Double(image.height)*factor).rounded()))
    }
}

struct Layers {
    let original: CGImage
    let cleaned: CGImage
    let recipe: Recipe
    let colorMap: CGImage?

    var method: String {
        if !recipe.useAI || recipe.mode == .enlarge { return "Core Image" }
        if recipe.mode == .color { return recipe.cleanup ? "DnCNN + DDColor" : "DDColor" }
        return "DnCNN"
    }
}

enum ExportFormat: String, CaseIterable {
    case png = "PNG"
    case jpeg = "JPEG"
    case tiff = "TIFF"

    var type: UTType {
        switch self {
        case .png: return .png
        case .jpeg: return .jpeg
        case .tiff: return .tiff
        }
    }

    var fileExtension: String { self == .jpeg ? "jpg" : rawValue.lowercased() }

    var details: String {
        switch self {
        case .png: return "Lossless PNG with transparency"
        case .jpeg: return "JPEG at 92% quality. Transparency becomes white."
        case .tiff: return "TIFF with lossless LZW compression"
        }
    }

    var properties: [CFString: Any] {
        switch self {
        case .png: return [:]
        case .jpeg: return [kCGImageDestinationLossyCompressionQuality: 0.92]
        case .tiff: return [kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFCompression: 5]]
        }
    }
}

enum Engine {
    static let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
    static let device = MTLCreateSystemDefaultDevice()
    static let context = device.map { CIContext(mtlDevice:$0, options:[.cacheIntermediates:false]) }
        ?? CIContext(options:[.cacheIntermediates:false])

    // Cache scaled inputs once. The Metal preview and export share the same
    // blend operations, including luminance, alpha and color-space handling.
    static func previewLayers(_ layers: Layers) throws -> Layers {
        let edge = max(layers.original.width,layers.original.height)
        guard edge > 1600 else { return layers }
        let scale = 1600.0 / Double(edge)
        func shrink(_ image: CGImage) throws -> CGImage {
            let reduced = CIImage(cgImage:image).applyingFilter("CILanczosScaleTransform",
                parameters:["inputScale":scale, "inputAspectRatio":1.0])
            return try raster(reduced, reduced.extent.integral)
        }
        let original = try shrink(layers.original)
        let cleaned = layers.original === layers.cleaned ? original : try shrink(layers.cleaned)
        return Layers(original:original, cleaned:cleaned, recipe:layers.recipe, colorMap:layers.colorMap)
    }
    static func raster(_ image: CIImage, _ rect: CGRect) throws -> CGImage {
        try Task.checkCancellation()
        guard let result = context.createCGImage(image, from:rect, format:.RGBA8, colorSpace:rgb) else {
            throw Problem("Unable to render the image. Try a smaller copy.")
        }
        try Task.checkCancellation()
        return result
    }
    static func prepare(_ photo: Photo, _ request: Recipe, progress: (String) -> Void = { _ in }) throws -> Layers {
        let r = request.resolved(photo.image)
        let (w,h) = r.dimensions(photo.image)
        guard max(w,h) <= 16384, w <= 96_000_000 / h else {
            throw Problem("Choose a smaller scale. Output supports up to 96 MP and 16,384 pixels per side.")
        }
        let rect = CGRect(x:0,y:0,width:w,height:h)
        if r.useAI && r.mode != .enlarge {
            var cleaned = photo.image
            if r.mode == .restore || r.cleanup {
                cleaned = try PhotoModels.restore(photo.image, progress:progress)
                if r.protect {
                    let detail = CIImage(cgImage:cleaned).clampedToExtent()
                        .applyingFilter("CIUnsharpMask", parameters:["inputRadius":1.0,"inputIntensity":0.25])
                    cleaned = try raster(detail,rect)
                }
            }
            var map: CGImage?
            if r.mode == .color {
                progress("Estimating colors with DDColor…")
                map = try PhotoModels.colorMap(cleaned)
            }
            return Layers(original:photo.image,cleaned:cleaned,recipe:r,colorMap:map)
        }
        var base = CIImage(cgImage:photo.image)
        if r.mode == .enlarge {
            let y = Double(h)/Double(photo.image.height)
            base = base.clampedToExtent().applyingFilter("CILanczosScaleTransform",parameters:[
                "inputScale":y,"inputAspectRatio":Double(w)/Double(photo.image.width)/y]).cropped(to:rect)
        }
        let original = r.mode == .enlarge ? try raster(base,rect) : photo.image
        var clean = CIImage(cgImage:original).clampedToExtent()
        if r.mode == .enlarge {
            clean = clean.applyingFilter("CIUnsharpMask", parameters:["inputRadius":1.35,"inputIntensity":r.protect ? 0.45 : 0.8])
        } else if r.mode != .color || r.cleanup {
            clean = clean.applyingFilter("CINoiseReduction",parameters:["inputNoiseLevel":r.protect ? 0.025 : 0.06,"inputSharpness":0.45])
                .applyingFilter("CIColorControls",parameters:["inputContrast":1.045])
        }
        return Layers(original:original,cleaned:try raster(clean,rect),recipe:r,colorMap:nil)
    }
    static func blend(_ layers: Layers, strength: Double, color: Double) throws -> CGImage {
        let base = CIImage(cgImage:layers.original)
        let mix = layers.recipe.mode == .color && !layers.recipe.cleanup ? 0 : strength/100
        var result = base.applyingFilter("CIDissolveTransition", parameters:[
            "inputTargetImage":CIImage(cgImage:layers.cleaned),"inputTime":mix])
        if let map = layers.colorMap, color > 0 {
            let size = base.extent.size
            let scaled = CIImage(cgImage:map).clampedToExtent()
                .transformed(by:CGAffineTransform(scaleX:size.width / CGFloat(map.width),
                                                   y:size.height / CGFloat(map.height)))
                .cropped(to:base.extent)
            let colored = scaled.applyingFilter("CIColorBlendMode",parameters:[kCIInputBackgroundImageKey:result])
            let masked = colored.applyingFilter("CISourceInCompositing",parameters:[kCIInputBackgroundImageKey:base])
            result = result.applyingFilter("CIDissolveTransition",parameters:[
                "inputTargetImage":masked,"inputTime":color/100])
        } else if layers.recipe.mode == .color && color > 0 {
            // Map shadows to cool gray and midtones to amber. Keep black and white neutral.
            let gray = result.applyingFilter("CIColorControls", parameters:["inputSaturation":0])
            let tone = gray.applyingFilter("CIColorPolynomial",parameters:[
                "inputRedCoefficients":CIVector(x:0,y:0.96,z:0.89,w:-0.85),
                "inputGreenCoefficients":CIVector(x:0,y:1.02,z:0.01,w:-0.03),
                "inputBlueCoefficients":CIVector(x:0,y:1.18,z:-1.13,w:0.95)])
            result = result.applyingFilter("CIDissolveTransition",parameters:["inputTargetImage":tone,"inputTime":color/100])
        }
        return try raster(result,base.extent)
    }

    static func checkDestination(_ url: URL, source: URL?) throws {
        guard let source else { return }
        if source.resolvingSymlinksInPath().standardizedFileURL == url.resolvingSymlinksInPath().standardizedFileURL {
            throw Problem("Choose a different name to keep your original intact.")
        }
        var a = stat(), b = stat()
        if stat(source.path, &a) == 0 && stat(url.path, &b) == 0 && a.st_dev == b.st_dev && a.st_ino == b.st_ino {
            throw Problem("This is the original file. Choose another location.")
        }
    }
    static func save(_ image: CGImage, to url: URL, source: URL?, format: ExportFormat, metadata: [CFString:Any] = [:]) throws {
        try checkDestination(url,source:source)
        let temp = url.deletingLastPathComponent().appendingPathComponent(".restore-\(UUID().uuidString).tmp")
        defer { try? FileManager.default.removeItem(at:temp) }
        var output = image
        if format == .jpeg {
            let input = CIImage(cgImage:image)
            output = try raster(input.composited(over:CIImage(color:.white)),input.extent)
        }
        guard let dest = CGImageDestinationCreateWithURL(temp as CFURL,format.type.identifier as CFString,1,nil) else {
            throw Problem("Can't create a file in this folder.")
        }
        var properties = format.properties
        if format != .png {
            for (group, value) in Photo.captureMetadata(metadata) {
                var tags = properties[group] as? [CFString:Any] ?? [:]
                tags.merge(value as? [CFString:Any] ?? [:]) { existing,_ in existing }
                properties[group] = tags
            }
        }
        CGImageDestinationAddImage(dest,output,properties as CFDictionary)
        guard CGImageDestinationFinalize(dest),
              let src = CGImageSourceCreateWithURL(temp as CFURL,nil),
              CGImageSourceGetType(src) as String? == format.type.identifier,
              let props = CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any],
              props[kCGImagePropertyPixelWidth] as? Int == image.width,
              props[kCGImagePropertyPixelHeight] as? Int == image.height else {
            throw Problem("Couldn't verify the saved copy. Check free space and try again.")
        }
        try checkDestination(url,source:source)
        try Task.checkCancellation()
        guard rename(temp.path,url.path) == 0 else { throw Problem("Unable to save the copy. Try a different folder.") }
    }
}
