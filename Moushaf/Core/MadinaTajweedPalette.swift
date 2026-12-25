import UIKit

/// Map the 1405 source's rule colors to the existing QPC legend. Only ink changes;
/// strings, font shaping, word positions and ornaments remain untouched.
enum MadinaTajweedPalette {
    static let sourceRoles:[UInt32:Int]=[
        0xAAAAAA:1,0xA1A1A1:1,0x169200:1,
        0x537FFF:5,0x4050FF:4,0x2144C1:9,0x000EBC:3,
        0xDD0008:8,
        0x9400A8:6,0xD500B7:6,0x58B800:6,0x26BFFD:6,0x169777:6,0xFF7E1E:6
    ]
    static let light:[Int:UInt32]=[1:0xA5A5A5,3:0xB50000,4:0xFF7B00,5:0xCE9E00,6:0x09B000,7:0x3F48E6,8:0x2FADFF,9:0xF40000]
    static func color(source:UInt32,paint:QPCPaint?,palette:Int)->UIColor {
        guard let role=sourceRoles[source] else {return palette==1 ? .white : .black}
        if let values=paint?.palettes,values.indices.contains(palette),values[palette].indices.contains(role) {
            let rgba=values[palette][role]
            if rgba.count>=3 {return UIColor(red:rgba[0],green:rgba[1],blue:rgba[2],alpha:rgba.count>3 ? rgba[3] : 1)}
        }
        let rgb=light[role] ?? 0x000000
        return UIColor(red:CGFloat(rgb>>16)/255,green:CGFloat((rgb>>8)&255)/255,blue:CGFloat(rgb&255)/255,alpha:1)
    }
}
