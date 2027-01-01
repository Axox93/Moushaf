import SwiftUI
import UIKit
import CoreText

enum RenderMode: String, CaseIterable { case vector = "Vectoriel fidèle", native = "Core Text (à vérifier)" }
struct WordRegion {
    let word: QuranWord
    let rect: CGRect
    var inkRect:CGRect = .null
}
struct WordHighlight:Equatable {
    static let hesitation=WordHighlight(category:1,opacity:0.30,selectionID:"hint")
    let category:Int
    let opacity:Double
    var selectionID:String=""
    var recoveryStage:Int?=nil
}
enum MushafPageGeometry {
    static func fittedSize(viewport:CGSize,opening:Bool)->CGSize {
        let width=max(1,viewport.width)
        return CGSize(width:width,height:opening ? min(max(1,viewport.height-2),width*1.10) : max(1,viewport.height-2))
    }
}

@MainActor final class MushafScrollView:UIScrollView {
    weak var canvas:MushafCanvas?
    override func layoutSubviews() {
        super.layoutSubviews()
        guard zoomScale<=1.001,let canvas,bounds.width>0,bounds.height>0 else { return }
        let size=MushafPageGeometry.fittedSize(viewport:bounds.size,opening:(canvas.page?.id ?? 3)<=2)
        if canvas.bounds.size != size { canvas.bounds=CGRect(origin:.zero,size:size);canvas.setNeedsDisplay() }
        canvas.center=CGPoint(x:bounds.width/2,y:(canvas.page?.id ?? 3)<=2 ? bounds.height/2 : size.height/2+1)
        if contentSize != bounds.size { contentSize=bounds.size }
    }
}
@MainActor final class WordAccessibilityElement:UIAccessibilityElement {
    var activate:(()->Void)?
    override func accessibilityActivate()->Bool { activate?();return activate != nil }
}

/// A fixed page coordinate space inside UIScrollView; zoom never reflows a line.
@MainActor final class MushafCanvas: UIView {
    private static let madinaFont:CTFont? = {
        guard let url=Bundle.main.url(forResource:"OldMadina",withExtension:"ttf",subdirectory:"Library"),
              let provider=CGDataProvider(url:url as CFURL),let font=CGFont(provider) else {return nil}
        return CTFontCreateWithGraphicsFont(font,32,nil,nil)
    }()
    var page: QuranPage?
    var vectors: PageVectors?
    var bismillahWords: [QuranWord] = []
    var bismillahVectors: PageVectors?
    var headings:[Int:String]=[:]
    var selectedID: String?
    var westernVerses=false
    var trackingID:String?
    var maskedIDs:Set<String>=[]
    var letterID:String?=nil
    var visibleWordIDs:Set<String>?=nil
    var errorWordIDs:Set<String>=[]
    var annotations: [String:WordHighlight] = [:]
    var monochrome = false
    var dark = false
    var sepia = false
    var lightInk = true
    var mode: RenderMode = .vector
    var onWord: ((QuranWord, Bool) -> Void)?
    var onPageTap:(()->Void)?
    var onBlank: (() -> Void)?
    var onPage: ((Int) -> Void)?
    private(set) var regions: [WordRegion] = []
    private var measuredPage:Int?
    private var measuredLines:[Int:(top:CGFloat,bottom:CGFloat)]=[:]
    private var measuredWidths:[Int:(left:CGFloat,right:CGFloat,total:CGFloat)]=[:]
    override init(frame: CGRect) {
        super.init(frame:frame)
        backgroundColor = .clear
        contentMode = .redraw
        let tap = UITapGestureRecognizer(target:self,action:#selector(tapped(_:)))
        let hold = UILongPressGestureRecognizer(target:self,action:#selector(held(_:)))
        hold.minimumPressDuration = 0.5
        tap.require(toFail:hold)
        addGestureRecognizer(tap); addGestureRecognizer(hold)
        for direction in [UISwipeGestureRecognizer.Direction.left,.right] {
            let swipe=UISwipeGestureRecognizer(target:self,action:#selector(swiped(_:)))
            swipe.direction=direction;addGestureRecognizer(swipe)
        }
        isAccessibilityElement = false
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func hit(_ point: CGPoint) -> QuranWord? { regions.first { $0.rect.contains(point) }?.word }
    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        if let onPageTap {onPageTap();return}
        if let word = hit(gesture.location(in:self)) { onWord?(word,false) } else { onBlank?() }
    }
    @objc private func held(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, let word = hit(gesture.location(in:self)) else { return }
        onWord?(word,true)
    }
    @objc private func swiped(_ gesture:UISwipeGestureRecognizer) {
        guard let scroll=superview as? UIScrollView,scroll.zoomScale<=1.01 else { return }
        onPage?(gesture.direction == .right ? 1 : -1)
    }
    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext(), let page, let vectors else { return }
        regions = []
        let margin: CGFloat = 4
        let width = bounds.width - margin*2
        let rows = max(page.lines.count,1)
        let height = bounds.height / CGFloat(rows)
        // Measure the actual QPC ink, including the vowel and pause marks.
        if !CorpusRepository.preview1405 && measuredPage != page.id {
            measuredLines=Dictionary(uniqueKeysWithValues:page.lines.filter {!$0.words.isEmpty}.map { ($0.number,inkMetrics($0.words,vectors:vectors)) })
            measuredWidths=Dictionary(uniqueKeysWithValues:page.lines.filter {!$0.words.isEmpty}.map { ($0.number,horizontalMetrics($0.words,vectors:vectors)) })
            measuredPage=page.id
        }
        let lineMetrics=measuredLines
        let metrics=(top:lineMetrics.values.map {$0.top}.max() ?? vectors.ascent,bottom:lineMetrics.values.map {$0.bottom}.min() ?? vectors.descent)
        let tallestLine=lineMetrics.values.map {$0.top-$0.bottom}.max() ?? (metrics.top-metrics.bottom)
        let maxAdvance=page.lines.map { line -> CGFloat in let m=measuredWidths[line.number] ?? (0,0,0);return m.total+m.left+m.right+CGFloat(max(0,line.words.count-1))*vectors.unitsPerEm*0.006 }.max() ?? 1
        // QPC advances already include natural side bearings. Reserve only a
        // small font-relative gap, not 3 screen points for every possible gap.
        let scale = min(width/max(maxAdvance,1),height/max(tallestLine,1)*0.98)
        for line in page.lines {
            let y = CGFloat(line.number-1)*height
            if line.kind == "surah_name" {
                drawHeading(line.chapter ?? 1,in:CGRect(x:margin,y:y+4,width:width,height:height-8),context:ctx)
            } else if line.kind == "basmallah", let bv = bismillahVectors {
                drawWords(bismillahWords,vectors:bv,scale:scale*0.85,y:y,height:height,width:width,margin:margin,centered:true,touchable:false,metrics:inkMetrics(bismillahWords,vectors:bv),context:ctx)
            } else {
                if CorpusRepository.preview1405 {
                    drawWords(line.words,vectors:vectors,scale:1,y:y,height:height,width:width,margin:margin,centered:line.centered,touchable:true,metrics:metrics,context:ctx)
                    continue
                }
                let ink=lineMetrics[line.number] ?? metrics
                let extent=measuredWidths[line.number] ?? (left:0,right:0,total:1)
                let advance=extent.total+extent.left+extent.right+CGFloat(max(0,line.words.count-1))*vectors.unitsPerEm*0.006
                // Fit each justified line to the available width. A tall mark on
                // another line must not shrink every word on the whole page.
                // Keep centered short lines at the page's normal size.
                let readingScale=line.centered ? scale : min(width/max(advance,1),height/max(ink.top-ink.bottom,1)*0.98)
                drawWords(line.words,vectors:vectors,scale:readingScale,y:y,height:height,width:width,margin:margin,centered:line.centered,touchable:true,metrics:ink,overhang:measuredWidths[line.number],context:ctx)
            }
        }
        accessibilityElements = regions.map { region -> UIAccessibilityElement in
            let element = WordAccessibilityElement(accessibilityContainer:self)
            if maskedIDs.contains(region.word.id),!errorWordIDs.contains(region.word.id),!region.word.isMarker {
                element.accessibilityLabel="Mot masqué, sourate \(region.word.chapter), verset \(region.word.verse). Touchez pour révéler un indice."
            } else {
                element.accessibilityLabel = region.word.unicode ?? "\(region.word.isMarker ? "Fin du verset" : "Mot \(region.word.position)"), sourate \(region.word.chapter), verset \(region.word.verse)"
            }
            element.accessibilityTraits = .button
            element.accessibilityIdentifier="quran-word-\(region.word.id)"
            if let stage=annotations[region.word.id]?.recoveryStage {element.accessibilityValue=stage==0 ? "Erreur à revoir, rouge clair" : "Une reprise sans alerte, jaune"}
            else {element.accessibilityValue=annotations[region.word.id]==nil ? "Sans surlignage personnel" : "Surlignage personnel"}
            element.accessibilityFrameInContainerSpace = region.rect
            element.activate = { [weak self] in self?.onWord?(region.word,false) }
            return element
        }
    }
    private func inkMetrics(_ words:[QuranWord],vectors:PageVectors)->(top:CGFloat,bottom:CGFloat) {
        var bounds=CGRect.null
        for word in words { for scalar in word.glyph.unicodeScalars {
            for layer in vectors.glyphs[String(scalar.value)]?.layers ?? [] { bounds=bounds.union(layer.path().boundingBoxOfPath) }
        } }
        return bounds.isNull ? (vectors.ascent,vectors.descent) : (bounds.maxY,bounds.minY)
    }
    private func horizontalMetrics(_ words:[QuranWord],vectors:PageVectors)->(left:CGFloat,right:CGFloat,total:CGFloat) {
        var ink=CGRect.null,x:CGFloat=0
        for word in words {
            let advances=vectors.advances(for:word);x-=advances.reduce(0,+);var offset:CGFloat=0
            for (scalar,advance) in zip(word.glyph.unicodeScalars.reversed(),advances) {
                for layer in vectors.glyphs[String(scalar.value)]?.layers ?? [] { ink=ink.union(layer.path().boundingBoxOfPath.offsetBy(dx:x+offset,dy:0)) }
                offset+=advance
            }
        }
        return (ink.isNull ? 0 : max(0,-ink.minX+x),ink.isNull ? 0 : max(0,ink.maxX),-x)
    }
    private func drawWords(_ words: [QuranWord], vectors: PageVectors, scale: CGFloat,y:CGFloat,height:CGFloat,width:CGFloat,margin:CGFloat,centered:Bool,touchable:Bool,metrics:(top:CGFloat,bottom:CGFloat),overhang:(left:CGFloat,right:CGFloat,total:CGFloat)?=nil,context ctx:CGContext) {
        guard !words.isEmpty else { return }
        let nativeLines = CorpusRepository.preview1405 ? words.map {madinaLine($0,paint:vectors.paint)} : []
        let boxes = nativeLines.map { CTLineGetBoundsWithOptions($0, [.useGlyphPathBounds]) }
        // Ink bounds omit side bearings. Using them as advances can overlap
        // adjacent Arabic words and their vowel marks.
        let widths = nativeLines.map { max(1,CGFloat(CTLineGetTypographicBounds($0,nil,nil,nil)))+3 }
        let commonTop=boxes.map(\.maxY).max() ?? 0
        let commonBottom=boxes.map(\.minY).min() ?? 0
        let sizeFactor = min(width/max(1,widths.reduce(0,+)),height*0.94/max(1,boxes.map(\.height).max() ?? 1),centered ? height/42 : height/26)
        let advances = nativeLines.isEmpty ? words.map { vectors.advances(for:$0).reduce(0,+)*scale } : widths.map { $0*sizeFactor }
        let total = advances.reduce(0,+)
        let extents = nativeLines.isEmpty ? (overhang ?? horizontalMetrics(words,vectors:vectors)) : (left:CGFloat.zero,right:CGFloat.zero,total:total)
        let usable=max(1,width-(extents.left+extents.right)*scale)
        let gap = centered ? min(3,max(0,(usable-total)/CGFloat(max(words.count-1,1)))) : max(0,(usable-total)/CGFloat(max(words.count-1,1)))
        var x = margin+width-extents.right*scale-(centered ? max(0,(usable-total-gap*CGFloat(words.count-1))/2) : 0)
        let baseline = y + height*0.5 + (metrics.top+metrics.bottom)*scale*0.5
        for (index,word) in words.enumerated() {
            x -= advances[index]
            var ink = CGRect.null
            var offset:CGFloat = 0
            // QPC strings are logical RTL. Zero-advance pause glyphs follow the
            // base in the data and precede it in visual order at the same origin.
            if !nativeLines.isEmpty {
                ink = CGRect(x:x,y:y,width:advances[index],height:height)
            } else {
            for (scalar,advance) in zip(word.glyph.unicodeScalars.reversed(),vectors.advances(for:word)) {
                guard let glyph = vectors.glyphs[String(scalar.value)] else { continue }
                var transform = CGAffineTransform(a:scale,b:0,c:0,d:-scale,tx:x+offset,ty:baseline)
                for layer in glyph.layers {
                    if let path = layer.path().copy(using:&transform) { ink = ink.union(path.boundingBoxOfPath) }
                }
                offset += advance*scale
            }
            }
            let hitRect = CGRect(x:x-gap/2,y:y,width:advances[index]+gap,height:height).union(ink).intersection(bounds)
            if let visibleWordIDs,!visibleWordIDs.contains(word.id) {x -= gap;continue}
            if touchable {
                regions.append(WordRegion(word:word,rect:hitRect,inkRect:ink))
                if let annotation=annotations[word.id] {
                    let color:UIColor=annotation.recoveryStage.map {$0==0 ? .systemRed : .systemYellow} ?? UIColor(Palette.categories[min(6,max(0,annotation.category))])
                    color.withAlphaComponent(annotation.opacity).setFill()
                    func same(_ neighbor:Int)->Bool {
                        guard words.indices.contains(neighbor),let other=annotations[words[neighbor].id] else { return false }
                        return other.selectionID==annotation.selectionID && other.category==annotation.category && other.opacity==annotation.opacity
                    }
                    var corners:UIRectCorner=[]
                    if !same(index-1) { corners.formUnion([.topRight,.bottomRight]) }
                    if !same(index+1) { corners.formUnion([.topLeft,.bottomLeft]) }
                    UIBezierPath(roundedRect:hitRect.insetBy(dx:0,dy:3),byRoundingCorners:corners,cornerRadii:CGSize(width:5,height:5)).fill()
                }
                if let selected=page?.words.first(where:{$0.id==selectedID}),selected.verseKey==word.verseKey,selected.id != word.id {
                    UIColor(red:1,green:0.72,blue:0.47,alpha:0.08).setFill()
                    UIBezierPath(roundedRect:hitRect.insetBy(dx:1,dy:3),cornerRadius:4).fill()
                }
                if selectedID == word.id {
                    UIColor(red:1,green:0.72,blue:0.47,alpha:0.38).setFill()
                    UIBezierPath(roundedRect:hitRect.insetBy(dx:1,dy:3),cornerRadius:5).fill()
                }
                if trackingID == word.id {
                    UIColor.systemBlue.withAlphaComponent(0.20).setFill()
                    UIBezierPath(roundedRect:hitRect.insetBy(dx:0,dy:3),cornerRadius:5).fill()
                }
                if errorWordIDs.contains(word.id) {
                    UIColor.systemRed.withAlphaComponent(0.16).setFill()
                    let outline=UIBezierPath(roundedRect:hitRect.insetBy(dx:0,dy:3),cornerRadius:5)
                    outline.fill();UIColor.systemRed.withAlphaComponent(0.65).setStroke();outline.lineWidth=1.2;outline.stroke()
                }
            }
            if maskedIDs.contains(word.id),!errorWordIDs.contains(word.id),!word.isMarker {
                if letterID==word.id,let letter=VerseCorpus.label(word).unicodeScalars.first(where: {CharacterSet.letters.contains($0) && (0x600...0x6ff).contains($0.value)}) {
                    let glyph=String(letter) as NSString
                    let attrs:[NSAttributedString.Key:Any]=[.font:UIFont.systemFont(ofSize:min(25,height*0.56)),.foregroundColor:dark ? UIColor.white:UIColor.black]
                    let size=glyph.size(withAttributes:attrs)
                    let box=CGRect(x:hitRect.midX-size.width/2,y:hitRect.midY-size.height/2,width:size.width,height:size.height)
                    UIColor.systemOrange.withAlphaComponent(0.25).setFill()
                    UIBezierPath(roundedRect:box.insetBy(dx:-2,dy:0),cornerRadius:4).fill()
                    glyph.draw(in:box,withAttributes:attrs)
                }
                x -= gap
                continue
            }
            if !nativeLines.isEmpty {
                ctx.saveGState()
                ctx.translateBy(x:x+1.5*sizeFactor,y:y+height/2+(commonTop+commonBottom)*sizeFactor/2)
                ctx.scaleBy(x:sizeFactor,y:-sizeFactor)
                ctx.textMatrix = .identity
                ctx.textPosition = .zero
                let key="\(word.id)-\(word.unicode ?? "")-\(word.glyph)-\(dark)-\(sepia)-\(monochrome)"
                if !lightInk || word.isMarker || !MadinaInkRenderer.draw(nativeLines[index],key:key,scale:hypot(ctx.ctm.a,ctx.ctm.b),context:ctx) {CTLineDraw(nativeLines[index],ctx)}
                ctx.restoreGState()
            } else if mode == .native && !monochrome && !dark && !sepia, let font = try? FontStore.shared.font(word.page,size:vectors.unitsPerEm*scale) {
                let string = NSAttributedString(string:word.glyph,attributes:[NSAttributedString.Key(kCTFontAttributeName as String):font])
                let line = CTLineCreateWithAttributedString(string)
                ctx.saveGState();ctx.translateBy(x:x,y:baseline);ctx.scaleBy(x:1,y:-1);ctx.textMatrix = .identity;ctx.textPosition = .zero
                CTLineDraw(line,ctx);ctx.restoreGState()
            } else {
                offset = 0
                for (scalar,advance) in zip(word.glyph.unicodeScalars.reversed(),vectors.advances(for:word)) {
                    guard let glyph=vectors.glyphs[String(scalar.value)] else { continue }
                    ctx.saveGState();ctx.translateBy(x:x+offset,y:baseline);ctx.scaleBy(x:scale,y:-scale)
                    for (layerIndex,layer) in glyph.layers.enumerated() {
                        let palette=monochrome ? (dark ? 4 : sepia ? 5 : 3) : (dark ? 1 : sepia ? 2 : 0)
                        let actual=vectors.paint?.color(scalar:scalar.value,layer:layerIndex,palette:palette)
                        let c=actual ?? layer.color
                        let source=UIColor(red:c[0],green:c[1],blue:c[2],alpha:c[3])
                        let luminance=c[0]*0.2126+c[1]*0.7152+c[2]*0.0722
                        let color:UIColor
                        if actual != nil { color=source }
                        else if monochrome {
                            let light=word.isMarker ? luminance>0.6 : min(c[0],c[1],c[2])>0.98
                            color=(light != dark) ? .white : .black
                        } else if dark {
                            if word.isMarker { color=UIColor(red:1-c[0],green:1-c[1],blue:1-c[2],alpha:c[3]) }
                            else { color=UIColor(red:0.55+0.45*c[0],green:0.55+0.45*c[1],blue:0.55+0.45*c[2],alpha:c[3]) }
                        } else { color=source }
                        ctx.setFillColor(color.cgColor)
                        ctx.addPath(layer.path());ctx.fillPath()
                    }
                    ctx.restoreGState(); offset += advance*scale
                }
            }
            if westernVerses && word.isMarker {
                var rect=ink
                if !nativeLines.isEmpty {
                    let box=boxes[index]
                    rect=CGRect(x:x+(1.5+box.minX)*sizeFactor,y:y+height/2+((commonTop+commonBottom)/2-box.maxY)*sizeFactor,width:box.width*sizeFactor,height:box.height*sizeFactor)
                }
                let d=min(rect.width,rect.height)
                if d>0 && d.isFinite {
                    let digits=String(word.verse) as NSString
                    let center=CGRect(x:rect.midX-d*0.36,y:rect.midY-d*0.31,width:d*0.72,height:d*0.62)
                    ctx.saveGState()
                    ctx.setFillColor((dark ? UIColor.black : sepia ? UIColor(red:1,green:0.97,blue:0.9,alpha:1) : UIColor.white).cgColor)
                    ctx.fillEllipse(in:center)
                    let font=UIFont.systemFont(ofSize:d*(digits.length==3 ? 0.32 : 0.43),weight:.medium)
                    let attrs:[NSAttributedString.Key:Any]=[.font:font,.foregroundColor:dark ? UIColor.white : UIColor.black]
                    let size=digits.size(withAttributes:attrs)
                    digits.draw(at:CGPoint(x:rect.midX-size.width/2,y:rect.midY-size.height/2),withAttributes:attrs)
                    ctx.restoreGState()
                }
            }
            x -= gap
        }
    }
    private static let excerptCache=NSCache<NSString,UIImage>()
    private static let excerptPainter=MushafCanvas(frame:.zero)
    static func excerpt(_ w:QuranWord,size:CGFloat,dark:Bool,sepia:Bool,mono:Bool)->UIImage?{
        let old=CorpusRepository.preview1405
        let key="\(old)-\(w.id)-\(size)-\(dark)-\(sepia)-\(mono)" as NSString
        if let hit=excerptCache.object(forKey:key){return hit}
        guard let v=try? FontStore.shared.vectors(w.page) else{return nil}
        let painter=excerptPainter
        painter.dark=dark;painter.sepia=sepia;painter.monochrome=mono
        let dim:CGSize
        let image:UIImage
        if old {
            let line=painter.madinaLine(w,paint:v.paint)
            let box=CTLineGetBoundsWithOptions(line,[.useGlyphPathBounds])
            guard !box.isEmpty else{return nil}
            let scale=min(size/32,260/box.width)
            dim=CGSize(width:ceil(box.width*scale)+5,height:ceil(max(size*1.55,box.height*scale+6)))
            image=UIGraphicsImageRenderer(size:dim).image{r in
                let ctx=r.cgContext
                ctx.translateBy(x:dim.width/2-box.midX*scale,y:dim.height/2+box.midY*scale)
                ctx.scaleBy(x:scale,y:-scale);ctx.textMatrix = .identity;ctx.textPosition = .zero
                CTLineDraw(line,ctx)
            }
        } else {
            let metrics=painter.inkMetrics([w],vectors:v)
            let ext=painter.horizontalMetrics([w],vectors:v)
            let width=ext.total+ext.left+ext.right
            guard width>0 else{return nil}
            let scale=min(size/v.unitsPerEm,260/width)
            dim=CGSize(width:ceil(width*scale)+4,height:ceil(max(size*1.55,(metrics.top-metrics.bottom)*scale+6)))
            image=UIGraphicsImageRenderer(size:dim).image{r in
                painter.drawWords([w],vectors:v,scale:scale,y:0,height:dim.height,width:dim.width-4,margin:2,centered:true,touchable:false,metrics:metrics,context:r.cgContext)
            }
        }
        excerptCache.countLimit=350;excerptCache.setObject(image,forKey:key)
        return image
    }
    private func madinaLine(_ word:QuranWord,paint:QPCPaint?) -> CTLine {
        let palette=dark ? 1 : sepia ? 2 : 0
        let font = Self.madinaFont ?? CTFontCreateWithName("AmiriQuran-Regular" as CFString,32,nil)
        let digits=String(word.verse).compactMap { $0.wholeNumberValue }.map {String(Array("٠١٢٣٤٥٦٧٨٩")[$0])}.joined()
        let content = word.isMarker ? "\u{06DD}"+digits : word.unicode ?? ""
        let text = NSMutableAttributedString(string:content,attributes:[
            .font:font, .foregroundColor:dark ? UIColor.white : UIColor.black
        ])
        if !monochrome && !word.isMarker {
            for (index,code) in word.glyph.split(separator:",",omittingEmptySubsequences:false).enumerated() {
                guard index < text.length,code.first=="#",let rgb=UInt32(code.dropFirst(),radix:16) else { continue }
                let color = MadinaTajweedPalette.color(source:rgb,paint:paint,palette:palette)
                text.addAttribute(.foregroundColor,value:color,range:NSRange(location:index,length:1))
            }
        }
        return CTLineCreateWithAttributedString(text)
    }

    private func drawHeading(_ chapter:Int,in rect:CGRect,context:CGContext) {
        let frame=UIBezierPath(roundedRect:rect,cornerRadius:5)
        (dark ? UIColor.white : UIColor.black).withAlphaComponent(0.70).setStroke();frame.lineWidth=0.65;frame.stroke()
        UIBezierPath(roundedRect:rect.insetBy(dx:3,dy:3),cornerRadius:3).stroke()
        if rect.width>100 {
            let ornament=UIBezierPath()
            var x=rect.minX+34
            while x<rect.maxX-34 {
                for y in [rect.minY+2,rect.maxY-2] { ornament.move(to:CGPoint(x:x-2,y:y));ornament.addQuadCurve(to:CGPoint(x:x+2,y:y),controlPoint:CGPoint(x:x,y:y+(y<rect.midY ? 2 : -2))) }
                x+=7
            }
            ornament.lineWidth=0.4;ornament.stroke()
        }
        // Original vector frame. No screenshot or religious text transcribed from references.
        for x in [rect.minX+14,rect.maxX-14] {
            let center=CGPoint(x:x,y:rect.midY)
            for petal in 0..<8 {
                let angle=CGFloat(petal)*CGFloat.pi/4
                UIBezierPath(ovalIn:CGRect(x:center.x+cos(angle)*5-2,y:center.y+sin(angle)*5-2,width:4,height:4)).stroke()
            }
            UIBezierPath(ovalIn:CGRect(x:center.x-10,y:center.y-10,width:20,height:20)).stroke()
        }
        let text=headings[chapter].map { "سورة "+$0 } ?? ChapterNames.name(chapter)
        let font=CTFontCreateWithName("AmiriQuran-Regular" as CFString,25,nil)
        let attrs:[NSAttributedString.Key:Any]=[NSAttributedString.Key(kCTFontAttributeName as String):font,.foregroundColor:dark ? UIColor.white : UIColor.black]
        let line=CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:attrs))
        let ink=CTLineGetBoundsWithOptions(line,.useGlyphPathBounds)
        let scale=min(1,min(max(1,rect.width-70)/max(1,ink.width),max(1,rect.height-12)/max(1,ink.height)))
        context.saveGState();context.translateBy(x:rect.midX-ink.midX*scale,y:rect.midY+ink.midY*scale);context.scaleBy(x:scale,y:-scale);context.textMatrix = .identity;context.textPosition = .zero;CTLineDraw(line,context);context.restoreGState()
    }
}

struct ZoomableMushaf: UIViewRepresentable {
    @AppStorage("westernVerses") private var westernVerses=false
    let page: QuranPage
    let vectors: PageVectors
    let bismillah: [QuranWord]
    let bismillahVectors: PageVectors?
    let headings:[Int:String]
    let selectedID: String?
    var trackingID:String?=nil
    var maskedIDs:Set<String>=[]
    var letterID:String?=nil
    var visibleWordIDs:Set<String>?=nil
    var errorWordIDs:Set<String>=[]
    let annotations: [String:WordHighlight]
    let monochrome: Bool
    var dark:Bool=false
    var sepia:Bool=false
    let mode: RenderMode
    let onWord: (QuranWord,Bool) -> Void
    let onBlank: () -> Void
    let onPage: (Int) -> Void
    var onPageTap:(()->Void)?
    var bookPaging=false
    var onZoomChanged:((CGFloat)->Void)?=nil
    @AppStorage(MadinaInkRenderer.preferenceKey) private var lightInk=true
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context:Context) -> UIScrollView {
        let scroll=MushafScrollView();scroll.minimumZoomScale=1;scroll.maximumZoomScale=4;scroll.delegate=context.coordinator
        scroll.accessibilityIdentifier="mushaf-scroll"
        scroll.contentInsetAdjustmentBehavior = .never;scroll.showsVerticalScrollIndicator=false;scroll.showsHorizontalScrollIndicator=false;scroll.bounces=false
        let canvas=MushafCanvas(frame:CGRect(x:0,y:0,width:390,height:650))
        scroll.addSubview(canvas);scroll.canvas=canvas;context.coordinator.canvas=canvas
        let double=UITapGestureRecognizer(target:context.coordinator,action:#selector(Coordinator.doubleTap(_:)));double.numberOfTapsRequired=2
        canvas.addGestureRecognizer(double)
        for recognizer in canvas.gestureRecognizers ?? [] where recognizer !== double && recognizer is UITapGestureRecognizer { recognizer.require(toFail:double) }
        for recognizer in canvas.gestureRecognizers ?? [] where recognizer is UISwipeGestureRecognizer { scroll.panGestureRecognizer.require(toFail:recognizer) }
        return scroll
    }
    func updateUIView(_ scroll:UIScrollView,context:Context) {
        guard let canvas=context.coordinator.canvas else { return }
        context.coordinator.bookPaging=bookPaging;context.coordinator.onZoomChanged=onZoomChanged
        scroll.panGestureRecognizer.isEnabled = !bookPaging || scroll.zoomScale>1.01
        for recognizer in canvas.gestureRecognizers ?? [] where recognizer is UISwipeGestureRecognizer {recognizer.isEnabled = !bookPaging && scroll.zoomScale<=1.01}
        let changed=canvas.westernVerses != westernVerses || canvas.page?.id != page.id || canvas.selectedID != selectedID || canvas.trackingID != trackingID || canvas.letterID != letterID || canvas.maskedIDs != maskedIDs || canvas.visibleWordIDs != visibleWordIDs || canvas.errorWordIDs != errorWordIDs || canvas.annotations != annotations || canvas.monochrome != monochrome || canvas.dark != dark || canvas.sepia != sepia || canvas.mode != mode || canvas.headings != headings || canvas.lightInk != lightInk
        let animate = !bookPaging && canvas.page != nil && canvas.page?.id != page.id && !UIAccessibility.isReduceMotionEnabled
        if canvas.page?.id != page.id { scroll.setZoomScale(1,animated:false);scroll.contentOffset = .zero }
        let apply = {
        canvas.page=page;canvas.vectors=vectors;canvas.bismillahWords=bismillah;canvas.bismillahVectors=bismillahVectors
        canvas.visibleWordIDs=visibleWordIDs
        canvas.lightInk=lightInk
        canvas.headings=headings
        canvas.westernVerses=westernVerses;canvas.selectedID=selectedID;canvas.trackingID=trackingID;canvas.maskedIDs=maskedIDs;canvas.letterID=letterID;canvas.errorWordIDs=errorWordIDs;canvas.annotations=annotations;canvas.monochrome=monochrome;canvas.dark=dark;canvas.sepia=sepia;canvas.mode=mode;canvas.onWord=onWord;canvas.onPageTap=onPageTap;canvas.onBlank=onBlank;canvas.onPage=onPage
        if changed { canvas.setNeedsDisplay();scroll.setNeedsLayout();scroll.layoutIfNeeded();canvas.layer.displayIfNeeded() }
        }
        let coordinator=context.coordinator
        coordinator.transitionID += 1
        let token=coordinator.transitionID
        if animate {
            canvas.isUserInteractionEnabled=false
            UIView.transition(with:canvas,duration:0.28,options:[.transitionCrossDissolve,.allowAnimatedContent,.beginFromCurrentState],animations:apply) { _ in if coordinator.transitionID==token {canvas.isUserInteractionEnabled=true} }
        } else { apply();canvas.isUserInteractionEnabled=true }
    }
    @MainActor final class Coordinator:NSObject,UIScrollViewDelegate {
        weak var canvas:MushafCanvas?
        var transitionID=0
        var bookPaging=false
        var onZoomChanged:((CGFloat)->Void)?
        func viewForZooming(in scrollView:UIScrollView) -> UIView? { canvas }
        func scrollViewDidZoom(_ scrollView:UIScrollView) {
            guard let canvas else { return }
            canvas.center=CGPoint(x:max(scrollView.contentSize.width,scrollView.bounds.width)/2,y:max(scrollView.contentSize.height,scrollView.bounds.height)/2)
            scrollView.panGestureRecognizer.isEnabled = !bookPaging || scrollView.zoomScale>1.01
            for recognizer in canvas.gestureRecognizers ?? [] where recognizer is UISwipeGestureRecognizer { recognizer.isEnabled = !bookPaging && scrollView.zoomScale<=1.01 }
            onZoomChanged?(scrollView.zoomScale)
        }
        @objc func doubleTap(_ recognizer:UITapGestureRecognizer) {
            guard let canvas,let scroll=canvas.superview as? UIScrollView else { return }
            let point=recognizer.location(in:canvas)
            if let word=canvas.hit(point) {if canvas.onPageTap != nil {canvas.onWord?(word,false)};return}
            if scroll.zoomScale > 1 { scroll.setZoomScale(1,animated:true) }
            else { scroll.zoom(to:CGRect(x:point.x-90,y:point.y-120,width:180,height:240),animated:true) }
        }
    }
}
