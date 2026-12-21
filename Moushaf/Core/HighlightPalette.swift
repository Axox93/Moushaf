import SwiftUI
import UIKit
import Observation

@MainActor @Observable final class HighlightPalette {
    static let shared=HighlightPalette()
    private(set) var hexes:[String]
    private static let defaults=["FF3B30","FF9500","FFCC00","34C759","007AFF","AF52DE","FF2D55"]
    init() { let saved=UserDefaults.standard.stringArray(forKey:"highlightPalette.v1");hexes=saved?.count==7 && saved!.allSatisfy({UInt($0,radix:16) != nil && $0.count==6}) ? saved! : Self.defaults }
    func color(_ index:Int)->Color {
        let value=UInt(hexes[index],radix:16) ?? 0
        return Color(red:Double((value>>16)&255)/255,green:Double((value>>8)&255)/255,blue:Double(value&255)/255)
    }
    func set(_ color:Color,at index:Int) {
        var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0
        guard UIColor(color).getRed(&r,green:&g,blue:&b,alpha:&a) else { return }
        hexes[index]=String(format:"%02X%02X%02X",Int(r*255),Int(g*255),Int(b*255))
        UserDefaults.standard.set(hexes,forKey:"highlightPalette.v1")
    }
    func reset() {hexes=Self.defaults;UserDefaults.standard.set(hexes,forKey:"highlightPalette.v1")}
}

/// Separate colour and category without changing the existing SwiftData schema.
@MainActor enum AnnotationStyle {
    static func colorIndex(_ annotation:Annotation)->Int {let values=UserDefaults.standard.dictionary(forKey:"annotationColors.v1") as? [String:Int] ?? [:];return min(6,max(0,values[annotation.id.uuidString] ?? annotation.category))}
    static func setColor(_ index:Int,for id:UUID) {var values=UserDefaults.standard.dictionary(forKey:"annotationColors.v1") as? [String:Int] ?? [:];values[id.uuidString]=min(6,max(0,index));UserDefaults.standard.set(values,forKey:"annotationColors.v1")}
}
