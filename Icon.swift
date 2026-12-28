import AppKit
let destination = URL(fileURLWithPath: CommandLine.arguments[1])
func ink(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: r, green: g, blue: b, alpha: a)
}
func tile(_ rect: CGRect, _ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
}
for pt in [16, 32, 128, 256, 512] {
    for scale in [1,2] {
        let n = pt * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        let ctx = NSGraphicsContext(bitmapImageRep:bitmap)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        ctx.cgContext.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
        let base = tile(CGRect(x:98,y:98,width:828,height:828),190)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowBlurRadius = 32
        shadow.shadowOffset = NSSize(width:0,height:-15)
        shadow.shadowColor = ink(0,0.02,0.16,0.38)
        shadow.set()
        ink(0.04,0.09,0.19).setFill()
        base.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(colors:[ink(0.03,0.08,0.18),ink(0.11,0.18,0.38),ink(0.2,0.37,0.60)])!.draw(in:base,angle:62)
        ink(1,1,1,0.22).setStroke()
        base.lineWidth = 6
        base.stroke()
        let phone = tile(CGRect(x:318,y:202,width:388,height:620),83)
        NSGradient(starting:ink(0.57,0.8,1,0.14), ending:ink(0.03,0.07,0.16,0.6))!.draw(in: phone,angle:90)
        phone.lineWidth = 36
        ink(0.81,0.93,1).setStroke()
        phone.stroke()
        ink(0.81,0.93,1).setFill()
        tile(CGRect(x:454,y:748,width:116,height:27),14).fill()
        for (i,h) in [76,155,255,354,228,132,66].enumerated() {
            let bar = tile(CGRect(x:CGFloat(218+i*90),y:CGFloat(512-h/2),width:48,height:CGFloat(h)),24)
            ink(0.06,0.13,0.27).setStroke()
            bar.lineWidth = 23
            bar.stroke()
            NSGradient(starting:ink(0.17,0.8,0.94), ending:ink(0.54,1,0.84))!.draw(in:bar,angle:90)
        }
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        try bitmap.representation(using:.png,properties:[:])!.write(to:destination.appendingPathComponent("icon_\(pt)x\(pt)\(suffix).png"))
    }
}
