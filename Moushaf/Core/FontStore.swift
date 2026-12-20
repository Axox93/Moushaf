import Foundation
import CoreText
import UIKit
import zlib

struct PathCommand: Decodable {
    let op: String
    let values: [CGFloat]
    init(from decoder: Decoder) throws {
        var data = try decoder.unkeyedContainer()
        op = try data.decode(String.self)
        var numbers: [CGFloat] = []
        while !data.isAtEnd { numbers.append(try data.decode(CGFloat.self)) }
        values = numbers
    }
}
struct VectorLayer: Decodable {
    let color: [CGFloat]
    let ops: [PathCommand]
    func path() -> CGPath {
        let path = CGMutablePath()
        for item in ops {
            let v = item.values
            switch item.op {
            case "m" where v.count == 2: path.move(to: CGPoint(x:v[0],y:v[1]))
            case "l" where v.count == 2: path.addLine(to: CGPoint(x:v[0],y:v[1]))
            case "c" where v.count == 6: path.addCurve(to: CGPoint(x:v[4],y:v[5]),control1: CGPoint(x:v[0],y:v[1]),control2: CGPoint(x:v[2],y:v[3]))
            case "z": path.closeSubpath()
            default: break
            }
        }
        return path
    }
}
struct VectorGlyph: Decodable {
    let advance: CGFloat
    let layers: [VectorLayer]
}
struct PageVectors: Decodable {
    let unitsPerEm: CGFloat
    let ascent: CGFloat
    let descent: CGFloat
    let glyphs: [String: VectorGlyph]
    var wordAdvances:[String:[CGFloat]]=[:]
    var paint:QPCPaint?=nil
    private enum CodingKeys:String,CodingKey { case unitsPerEm,ascent,descent,glyphs }
    func advances(for word:QuranWord)->[CGFloat] {
        if let values=wordAdvances[word.id],values.count==word.glyph.unicodeScalars.count { return values }
        return word.glyph.unicodeScalars.reversed().map { glyphs[String($0.value)]?.advance ?? 0 }
    }
}
struct QPCPaint:Decodable {
    let palettes:[[[CGFloat]]]
    let indices:[String:[Int]]
    func color(scalar:UInt32,layer:Int,palette:Int)->[CGFloat]? {
        guard palettes.indices.contains(palette),let values=indices[String(scalar)],values.indices.contains(layer) else { return nil }
        let index=values[layer]==65535 ? 0 : values[layer]
        guard palettes[palette].indices.contains(index) else { return nil }
        return palettes[palette][index]
    }
}

/// Bounded, main-actor cache: Core Text registration + exact COLR/CPAL outline fallback.
@MainActor final class FontStore {
    static let shared = FontStore()
    private var cache: [Int: PageVectors] = [:]
    private var recent: [Int] = []
    private var registered: [Int: String] = [:]
    private var registeredFonts:[Int:CGFont]=[:]
    private var registrationOrder:[Int]=[]
    private let limit = 5
    private lazy var wordPositions:[String:[String:[CGFloat]]] = {
        guard let url=Bundle.main.url(forResource:"word-positions",withExtension:"json",subdirectory:"Corpus"),let data=try? Data(contentsOf:url),let value=try? JSONDecoder().decode([String:[String:[CGFloat]]].self,from:data) else { return [:] }
        return value
    }()
    func vectors(_ page: Int) throws -> PageVectors {
        if let value = cache[page] { touch(page); return value }
        let data:Data
        if let url=Bundle.main.url(forResource:"p\(page)-vectors",withExtension:"json.zlib",subdirectory:"Corpus") {
            let packed=try Data(contentsOf:url)
            guard packed.count>4 else { throw CorpusError.database("Contours QPC incomplets") }
            let expected=packed.prefix(4).enumerated().reduce(0) { $0 | (Int($1.element) << ($1.offset*8)) }
            guard expected>0,expected<40_000_000 else { throw CorpusError.database("Taille des contours QPC invalide") }
            var output=Data(count:expected);var actual=uLongf(expected)
            let compressed=packed.dropFirst(4)
            let status=output.withUnsafeMutableBytes { destination in compressed.withUnsafeBytes { source in
                uncompress(destination.bindMemory(to:Bytef.self).baseAddress,&actual,source.bindMemory(to:Bytef.self).baseAddress,uLong(compressed.count))
            } }
            guard status==Z_OK,actual==uLongf(expected) else { throw CorpusError.database("Contours QPC illisibles") };data=output
        } else if let url=Bundle.main.url(forResource:"p\(page)-vectors",withExtension:"json",subdirectory:"Corpus") { data=try Data(contentsOf:url) }
        else { throw CorpusError.pageMissing(page) }
        var value = try JSONDecoder().decode(PageVectors.self,from:data)
        if let url=Bundle.main.url(forResource:"p\(page)-palettes",withExtension:"json",subdirectory:"Corpus"),let data=try? Data(contentsOf:url) { value.paint=try? JSONDecoder().decode(QPCPaint.self,from:data) }
        value.wordAdvances=wordPositions[String(page)] ?? [:]
        cache[page] = value; touch(page)
        while recent.count > limit { cache.removeValue(forKey:recent.removeFirst()) }
        return value
    }
    private func touch(_ page: Int) { recent.removeAll { $0 == page }; recent.append(page) }
    func font(_ page: Int, size: CGFloat) throws -> CTFont {
        if registered[page] == nil {
            guard let url = Bundle.main.url(forResource: "p\(page)",withExtension:"ttf",subdirectory:"Corpus"),
                  let provider = CGDataProvider(url:url as CFURL), let cg = CGFont(provider) else { throw CorpusError.pageMissing(page) }
            var error: Unmanaged<CFError>?
            if !CTFontManagerRegisterGraphicsFont(cg,&error), let error {
                let code = CFErrorGetCode(error.takeRetainedValue())
                guard code == CTFontManagerError.alreadyRegistered.rawValue else { throw CorpusError.database("Police QPC : \(code)") }
            }
            registered[page] = cg.postScriptName.map { $0 as String }
            registeredFonts[page]=cg
        }
        registrationOrder.removeAll {$0==page};registrationOrder.append(page)
        while registrationOrder.count>limit {
            let old=registrationOrder.removeFirst()
            if let font=registeredFonts.removeValue(forKey:old) { CTFontManagerUnregisterGraphicsFont(font,nil) }
            registered.removeValue(forKey:old)
        }
        guard let name = registered[page] else { throw CorpusError.missing }
        return CTFontCreateWithName(name as CFString,size,nil)
    }
    func preload(_ pages: [Int]) { for page in pages { _ = try? vectors(page) } }
}
