import AppKit

// Package the approved artwork at standard Finder and Retina icon sizes.
let source = URL(fileURLWithPath:#filePath).deletingLastPathComponent().appendingPathComponent("Yiyan.png")
guard let bitmap=NSBitmapImageRep(data:try Data(contentsOf:source)),let artwork=bitmap.cgImage,
      artwork.width==artwork.height,artwork.width>=1024 else {
    fatalError("Missing or invalid ReleaseTools/Yiyan.png")
}

func icon(_ side:Int) throws -> Data {
    let image=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:side,pixelsHigh:side,
        bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,
        colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    let ctx=NSGraphicsContext(bitmapImageRep:image)!
    let c=ctx.cgContext
    c.scaleBy(x:CGFloat(side)/1024,y:CGFloat(side)/1024)
    c.interpolationQuality = .high
    // The launcher tile uses the yellow interior of the original design.
    // The cream paper and the drawn perimeter are outside its bounds.
    let frame=CGRect(x:92,y:92,width:840,height:840)
    c.addPath(CGPath(roundedRect:frame,cornerWidth:222,cornerHeight:222,transform:nil))
    c.clip()
    let inset=CGRect(x:99,y:132,width:1035,height:1015)
    let sx=frame.width/inset.width,sy=frame.height/inset.height
    let rect=CGRect(x:frame.minX-inset.minX*sx,y:frame.minY-(1254-inset.maxY)*sy,
                    width:1254*sx,height:1254*sy)
    c.draw(artwork,in:rect)
    return image.representation(using:.png,properties:[:])!
}
let out=URL(fileURLWithPath:CommandLine.arguments[1])
for size in [16,32,128,256,512] {
    for multiplier in [1,2] {
        let file="icon_\(size)x\(size)"+(multiplier==2 ? "@2x":"")+".png"
        try icon(size*multiplier).write(to:out.appendingPathComponent(file))
    }
}
