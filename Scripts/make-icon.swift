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
    let rect = CGRect(x:64,y:64,width:896,height:896)
    ctx.addPath(CGPath(roundedRect:rect,cornerWidth:200,cornerHeight:200,transform:nil))
    ctx.setFillColor(color(0.06,0.12,0.19)); ctx.fillPath()
    let shield = CGMutablePath()
    shield.move(to:CGPoint(x:512,y:810)); shield.addLine(to:CGPoint(x:765,y:718)); shield.addLine(to:CGPoint(x:765,y:496))
    shield.addQuadCurve(to:CGPoint(x:512,y:222),control:CGPoint(x:765,y:330))
    shield.addQuadCurve(to:CGPoint(x:259,y:496),control:CGPoint(x:259,y:330))
    shield.addLine(to:CGPoint(x:259,y:718)); shield.closeSubpath()
    ctx.setFillColor(color(0.10,0.24,0.30)); ctx.addPath(shield); ctx.fillPath()
    ctx.setStrokeColor(color(0.80,0.96,0.94)); ctx.setLineWidth(48); ctx.setLineJoin(.round); ctx.addPath(shield); ctx.strokePath()
    ctx.setStrokeColor(color(0.32,0.91,0.73)); ctx.setLineWidth(64); ctx.setLineCap(.round); ctx.setLineJoin(.round)
    ctx.move(to:CGPoint(x:385,y:511)); ctx.addLine(to:CGPoint(x:480,y:416)); ctx.addLine(to:CGPoint(x:649,y:585)); ctx.strokePath()
    let png = NSBitmapImageRep(cgImage:ctx.makeImage()!).representation(using:.png,properties:[:])!
    let name = "icon_\(base)x\(base)" + (scale == 2 ? "@2x" : "") + ".png"
    try png.write(to:directory.appendingPathComponent(name))
}
