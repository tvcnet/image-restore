import AppKit
let folder = URL(fileURLWithPath:"build/Restore.iconset")
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let n = size*scale
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        let ctx = NSGraphicsContext(bitmapImageRep:rep)!
        NSGraphicsContext.current = ctx
        ctx.cgContext.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
        let box = NSBezierPath(roundedRect:NSRect(x:82,y:82,width:860,height:860),xRadius:190,yRadius:190)
        NSGradient(starting:NSColor(srgbRed:0.04,green:0.17,blue:0.51,alpha:1),ending:NSColor(srgbRed:0.14,green:0.62,blue:1,alpha:1))!.draw(in:box,angle:68)
        ctx.cgContext.translateBy(x:512,y:512)
        for i in 0..<6 {
            let p = NSBezierPath()
            p.move(to:NSPoint(x:-271,y:153)); p.line(to:NSPoint(x:74,y:153)); p.line(to:NSPoint(x:169,y:318))
            p.curve(to:NSPoint(x:-271,y:153),controlPoint1:NSPoint(x:20,y:394),controlPoint2:NSPoint(x:-180,y:342))
            NSColor.white.withAlphaComponent(i%2 == 0 ? 1 : 0.82).setFill(); p.fill()
            ctx.cgContext.rotate(by:.pi/3)
        }
        NSGraphicsContext.current = nil
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try rep.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(name))
    }
}
