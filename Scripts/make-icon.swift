import AppKit
import CoreGraphics

let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
let variants = [(16,1),(16,2),(32,1),(32,2),(128,1),(128,2),(256,1),(256,2),(512,1),(512,2)]
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(red:r,green:g,blue:b,alpha:a) }
for (base, scale) in variants {
    let n = base * scale
    let ctx = CGContext(data: nil, width:n, height:n, bitsPerComponent:8, bytesPerRow:n*4, space:CGColorSpaceCreateDeviceRGB(), bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
    // Original geometric shield: two blue facets and one simple check, no type.
    let rect = CGRect(x:64,y:64,width:896,height:896)
    ctx.addPath(CGPath(roundedRect:rect,cornerWidth:190,cornerHeight:190,transform:nil))
    ctx.setFillColor(color(0.055,0.12,0.22)); ctx.fillPath()
    let shield = CGMutablePath()
    shield.move(to:CGPoint(x:512,y:825)); shield.addLine(to:CGPoint(x:794,y:708)); shield.addLine(to:CGPoint(x:794,y:493))
    shield.addQuadCurve(to:CGPoint(x:512,y:202),control:CGPoint(x:794,y:320))
    shield.addQuadCurve(to:CGPoint(x:230,y:493),control:CGPoint(x:230,y:320))
    shield.addLine(to:CGPoint(x:230,y:708)); shield.closeSubpath()
    ctx.saveGState(); ctx.addPath(shield); ctx.clip()
    ctx.setFillColor(color(0.11,0.62,0.97)); ctx.fill(CGRect(x:220,y:190,width:292,height:650))
    ctx.setFillColor(color(0.10,0.38,0.86)); ctx.fill(CGRect(x:512,y:190,width:300,height:650))
    let facet = CGMutablePath(); facet.move(to:CGPoint(x:512,y:825)); facet.addLine(to:CGPoint(x:794,y:708)); facet.addLine(to:CGPoint(x:794,y:493)); facet.addLine(to:CGPoint(x:512,y:584)); facet.closeSubpath()
    ctx.addPath(facet); ctx.setFillColor(color(0.16,0.52,0.97)); ctx.fillPath()
    ctx.restoreGState()
    ctx.setStrokeColor(color(0.96,0.99,1.0)); ctx.setLineWidth(75); ctx.setLineCap(.round); ctx.setLineJoin(.round)
    ctx.move(to:CGPoint(x:365,y:513)); ctx.addLine(to:CGPoint(x:469,y:409)); ctx.addLine(to:CGPoint(x:668,y:608)); ctx.strokePath()
    let png = NSBitmapImageRep(cgImage:ctx.makeImage()!).representation(using:.png,properties:[:])!
    let name = "icon_\(base)x\(base)" + (scale == 2 ? "@2x" : "") + ".png"
    try png.write(to:directory.appendingPathComponent(name))
}
