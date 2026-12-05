import AppKit
let folder = CommandLine.arguments[1]
for size in [16,32,64,128,256,512,1024] {
 let image = NSImage(size:NSSize(width:size,height:size))
 image.lockFocus()
 let scale = CGFloat(size)/1024
 let transform = NSAffineTransform(); transform.scale(by:scale); transform.concat()
 NSColor(calibratedRed:0.14,green:0.24,blue:0.34,alpha:1).setFill()
 NSBezierPath(roundedRect:NSRect(x:0,y:0,width:1024,height:1024),xRadius:220,yRadius:220).fill()
 let heights:[CGFloat] = [130,240,350,490,300,190,360,540,390,220,140]
 for (i,h) in heights.enumerated() {
  NSColor(calibratedRed:0.4,green:0.85,blue:0.77,alpha:1).setFill()
  NSBezierPath(roundedRect:NSRect(x:150+CGFloat(i)*66,y:512-h/2,width:35,height:h),xRadius:17,yRadius:17).fill()
 }
 NSColor.white.setStroke(); let cut=NSBezierPath();cut.lineWidth=15;cut.setLineDash([25,20],count:2,phase:0);cut.move(to:NSPoint(x:512,y:160));cut.line(to:NSPoint(x:512,y:864));cut.stroke()
 image.unlockFocus()
 let rep=NSBitmapImageRep(data:image.tiffRepresentation!)!
 try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"\(folder)/icon-\(size).png"))
}
