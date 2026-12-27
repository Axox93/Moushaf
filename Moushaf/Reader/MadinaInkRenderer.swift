import UIKit
import CoreText

/// A subpixel edge adjustment of the original shaped line. Text, advances,
/// baselines and touch regions always use the unmodified Core Text metrics.
@MainActor enum MadinaInkRenderer {
    nonisolated static let preferenceKey="madinaLightInk.v1"
    private final class Ink:NSObject {
        let image:CGImage;let bounds:CGRect
        init(_ image:CGImage,_ bounds:CGRect) {self.image=image;self.bounds=bounds}
    }
    private static let cache:NSCache<NSString,Ink> = {
        let value=NSCache<NSString,Ink>();value.totalCostLimit=16*1024*1024;value.countLimit=400;return value
    }()
    /// Blend with a one-pixel erosion only at alpha edges. Solid interiors and
    /// unpremultiplied Tajwid hues remain intact; even a one-pixel dot survives.
    static func refineRGBA(_ source:[UInt8],width:Int,height:Int,amount:Double=0.82)->[UInt8] {
        guard width>0,height>0,source.count==width*height*4 else {return source}
        var result=source
        let weight=Int((min(0.90,max(0,amount))*1000).rounded())
        for y in 0..<height {for x in 0..<width {
            let i=(y*width+x)*4,alpha=Int(source[i+3]);guard alpha>0 else {continue}
            let left=x>0 ? Int(source[i-1]) : 0,right=x+1<width ? Int(source[i+7]) : 0
            let above=y>0 ? Int(source[i-width*4+3]) : 0,below=y+1<height ? Int(source[i+width*4+3]) : 0
            let minimum=min(alpha,min(min(left,right),min(above,below)))
            // Protect isolated dots and thin vowel marks by measuring cross-stroke support.
            let supported=max(min(left,right),min(above,below))
            let strength=minimum==0 && supported<100 ? min(weight,260) : weight
            let refined=max(alpha*35/100,(alpha*(1000-strength)+minimum*strength+500)/1000)
            guard refined<alpha else {continue}
            for channel in 0..<3 {result[i+channel]=UInt8((Int(source[i+channel])*refined+alpha/2)/alpha)}
            result[i+3]=UInt8(refined)
        }}
        return result
    }
    static func draw(_ line:CTLine,key:String,scale:CGFloat,context:CGContext)->Bool {
        let pixelScale=max(1,scale),identifier=(key+"-\(Double(pixelScale).bitPattern)") as NSString
        if let ink=cache.object(forKey:identifier) {context.draw(ink.image,in:ink.bounds);return true}
        var bounds=CTLineGetBoundsWithOptions(line,[.useGlyphPathBounds]).integral.insetBy(dx:-1,dy:-1)
        guard !bounds.isEmpty,!bounds.isInfinite,bounds.width.isFinite,bounds.height.isFinite else {return false}
        let width=Int(ceil(bounds.width*pixelScale)),height=Int(ceil(bounds.height*pixelScale))
        guard width>0,height>0,width<=8192,height<=2048,
              let bitmap=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue|CGBitmapInfo.byteOrder32Big.rawValue),
              let bytes=bitmap.data?.assumingMemoryBound(to:UInt8.self) else {return false}
        bitmap.scaleBy(x:pixelScale,y:pixelScale);bitmap.translateBy(x:-bounds.minX,y:-bounds.minY)
        bitmap.textMatrix = .identity;bitmap.textPosition = .zero
        CTLineDraw(line,bitmap)
        let original=Array(UnsafeBufferPointer(start:bytes,count:width*height*4))
        let refined=refineRGBA(original,width:width,height:height)
        refined.withUnsafeBufferPointer {buffer in if let base=buffer.baseAddress {bytes.update(from:base,count:buffer.count)}}
        guard let image=bitmap.makeImage() else {return false}
        bounds.size=CGSize(width:CGFloat(width)/pixelScale,height:CGFloat(height)/pixelScale)
        let ink=Ink(image,bounds);cache.setObject(ink,forKey:identifier,cost:width*height*4)
        context.draw(image,in:bounds);return true
    }
}
