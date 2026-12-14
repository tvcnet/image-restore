import XCTest
import AppKit
@testable import Restore

final class RestoreTests: XCTestCase {
    func testCaptureDetails() throws {
        let p = try sample("family")
        let tags: [CFString:Any] = [
            kCGImagePropertyTIFFDictionary:[kCGImagePropertyTIFFArtist:"Test Artist",
                kCGImagePropertyTIFFOrientation:6],
            kCGImagePropertyExifDictionary:[kCGImagePropertyExifDateTimeOriginal:"1991:02:03 04:05:06"],
            kCGImagePropertyGPSDictionary:[kCGImagePropertyGPSLatitude:42.0]]
        for format in ExportFormat.allCases {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+"."+format.fileExtension)
            defer { try? FileManager.default.removeItem(at:file) }
            for keep in [true,false] {
                try Engine.save(p.image,to:file,source:p.source,format:format,metadata:keep ? tags : [:])
                let photo = try Photo.read(file)
                XCTAssertEqual(photo.size,p.size)
                let src = try XCTUnwrap(CGImageSourceCreateWithURL(file as CFURL,nil))
                let props = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any])
                XCTAssertNil(props[kCGImagePropertyGPSDictionary])
                let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString:Any]
                let exif = props[kCGImagePropertyExifDictionary] as? [CFString:Any]
                let expected = keep && format != .png
                XCTAssertEqual(tiff?[kCGImagePropertyTIFFArtist] as? String,expected ? "Test Artist" : nil)
                XCTAssertEqual(exif?[kCGImagePropertyExifDateTimeOriginal] as? String,expected ? "1991:02:03 04:05:06" : nil)
                if format == .tiff { XCTAssertEqual(tiff?[kCGImagePropertyTIFFCompression] as? Int,5) }
            }
        }
    }
    @MainActor func testPreviewCommit() async throws {
        let p = try sample("chess")
        let l = try Engine.prepare(p,Recipe(mode:.enlarge,scale:2))
        let small = try Engine.previewLayers(l)
        XCTAssertEqual(small.original.width,1600)
        let s = Session()
        UserDefaults.standard.register(defaults:["enlargeStrength":60.0,"protect":true])
        s.photo = p; s.recipe = l.recipe; s.process()
        for _ in 0..<1000 where s.busy { try await Task.sleep(nanoseconds:10_000_000) }
        XCTAssertTrue(s.canExport)
        try await Task.sleep(nanoseconds:300_000_000)
        for amount in [25.0,50,75] {
            s.strength = amount; s.adjust()
            XCTAssertFalse(s.canExport)
            try await Task.sleep(nanoseconds:25_000_000)
        }
        for _ in 0..<500 where s.rendering { try await Task.sleep(nanoseconds:10_000_000) }
        XCTAssertTrue(s.canExport)
        XCTAssertNil(s.preview)
        XCTAssertEqual(s.result?.width,1780)
        let expected = try Engine.blend(try XCTUnwrap(s.layers),strength:75,color:100)
        XCTAssertEqual(s.result?.dataProvider?.data as Data?,expected.dataProvider?.data as Data?)
    }
    let root = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
    func sample(_ name:String) throws -> Photo {
        try Photo.read(root.appendingPathComponent("Resources/opt_\(name)_before.jpg"))
    }
    func testSamples() throws {
        for (name,w,h) in [("grandma",720,960),("family",843,632),("store",1152,864),("chess",890,668)] {
            let p = try sample(name)
            let l = try Engine.prepare(p,Recipe())
            XCTAssertEqual(l.cleaned.width,w)
            XCTAssertEqual(l.cleaned.height,h)
        }
    }
    func testModesAndExports() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:folder) }
        let path = folder.appendingPathComponent("source.jpg")
        try FileManager.default.copyItem(at:try XCTUnwrap(sample("grandma").source),to:path)
        let photo = try Photo.read(path)
        let before = try Data(contentsOf:path)
        XCTAssertThrowsError(try Engine.save(photo.image,to:path,source:path,format:.jpeg))
        let alias = folder.appendingPathComponent("alias.jpg")
        try FileManager.default.linkItem(at:path,to:alias)
        XCTAssertThrowsError(try Engine.save(photo.image,to:alias,source:path,format:.jpeg))
        for recipe in [Recipe(mode:.restore), Recipe(mode:.enlarge,scale:2), Recipe(mode:.color,cleanup:false), Recipe(mode:.color,cleanup:true)] {
            let layers = try Engine.prepare(photo,recipe)
            let output = try Engine.blend(layers,strength:60,color:100)
            let size = recipe.mode == .enlarge ? "1440 × 1920" : "720 × 960"
            for format in ExportFormat.allCases {
                let url = folder.appendingPathComponent("test."+format.fileExtension)
                try Engine.save(output,to:url,source:path,format:format)
                XCTAssertEqual(try Photo.read(url).size,size)
            }
            if recipe.mode == .color {
                let gray = try Engine.blend(layers,strength:60,color:0)
                XCTAssertNotEqual(gray.dataProvider?.data as Data?,output.dataProvider?.data as Data?)
            }
        }
        XCTAssertEqual(try Data(contentsOf:path),before)
    }
    func testColorModelsAndFilterChoice() throws {
        for name in ["grandma", "chess", "store", "family"] {
            let photo = try sample(name)
            let ai = try Engine.prepare(photo, Recipe(mode:.color, cleanup:false))
            XCTAssertNotNil(ai.colorMap, name)
            let basic = try Engine.prepare(photo, Recipe(mode:.color, cleanup:false, useAI:false))
            XCTAssertNil(basic.colorMap)
        }
    }

    func testBadFiles() {
        XCTAssertThrowsError(try Photo.read(nil,data:Data([0,1,2])))
        XCTAssertThrowsError(try Photo.read(nil,data:Data(count:Photo.limit+1)))
    }

    func testInputFormats() throws {
        let directory = root.appendingPathComponent("build/fixtures")
        for ext in ["tiff","webp","heic"] {
            let url = directory.appendingPathComponent("scan."+ext)
            if FileManager.default.fileExists(atPath:url.path) {
                let loaded = try Photo.read(url)
                XCTAssertEqual(loaded.size,"720 × 960",ext)
            } else { throw XCTSkip("Run test.sh to generate the sample images.") }
        }
    }

    func testPixelLimitsAndRecommendations() throws {
        for (w,h) in [(720,450),(721,450),(6000,4000),(6001,4000)] {
            let context = try XCTUnwrap(CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,space:Engine.rgb,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
            let bytes = try XCTUnwrap(NSBitmapImageRep(cgImage:try XCTUnwrap(context.makeImage())).representation(using:.png,properties:[:]))
            if w*h > 24_000_000 { XCTAssertThrowsError(try Photo.read(nil,data:bytes)); continue }
            let photo = try Photo.read(nil,data:bytes)
            XCTAssertEqual(Recipe().resolved(photo.image).mode, w == 720 ? .enlarge : .restore)
            if w == 720 {
                let layers = try Engine.prepare(photo,Recipe(mode:.restore))
                let output = try Engine.blend(layers,strength:60,color:0)
                XCTAssertEqual(NSBitmapImageRep(cgImage:output).colorAt(x:0,y:0)?.alphaComponent,0)
            }
        }
    }
    @MainActor func testSession() async throws {
        let session = Session()
        session.photo = try sample("family")
        session.process()
        session.cancel()
        for _ in 0..<1500 where session.busy { try await Task.sleep(nanoseconds:10_000_000) }
        XCTAssertFalse(session.busy)
        XCTAssertNil(session.result)
        session.process()
        for _ in 0..<1500 where session.busy { try await Task.sleep(nanoseconds:10_000_000) }
        XCTAssertTrue(session.canExport)
        session.strength = 10; session.adjust()
        session.reset()
        try await Task.sleep(nanoseconds:100_000_000)
        XCTAssertNil(session.result)
    }
}
