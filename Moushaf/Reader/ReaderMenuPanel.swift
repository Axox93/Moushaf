import SwiftUI

struct ReaderMenuPanel:View {
    let page:Int
    let browse:()->Void
    let choose:()->Void
    let more:(String)->Void
    let home:()->Void
    var closeSession:(()->Void)?=nil
    var body:some View {
        VStack(alignment:.leading,spacing:3) {
            HStack {Text("Lecture").font(.system(size:22,weight:.bold,design:.serif))
            Spacer();Text("Page \(page)").font(.caption).foregroundStyle(.secondary)}.padding(.vertical,8)
            Divider()
            row("Parcourir le Coran","book",action:browse);Divider()
            row("Aller à une page","doc.text",action:choose);Divider()
            row("Historique de la page","clock.badge.checkmark") {more("Historique de la page")};Divider()
            row("Versets similaires","rectangle.on.rectangle") {more("Versets similaires")};Divider()
            row("Historique","clock.arrow.circlepath") {more("Historique")};Divider()
            row("Mes signets","bookmark") {more("Mes signets")};Divider()
            row("Mes annotations","square.and.pencil") {more("Mes annotations")};Divider()
            row("Apparence","paintpalette") {more("Apparence")}
            Divider()
            row("Revenir à l’accueil","house.fill",action:home)
            if let closeSession {row("Revenir au programme","calendar",action:closeSession)}
        }.padding(16).frame(width:295).foregroundStyle(Palette.burgundy).background(Palette.ivory)
    }
    private func row(_ title:String,_ symbol:String,gold:Bool=false,action:@escaping ()->Void)->some View {
        Button(action:action) {HStack(spacing:11) {Image(systemName:symbol).font(.system(size:18)).foregroundStyle(gold ? Palette.gold : Palette.burgundy).frame(width:37,height:39);Text(title).font(.system(size:14,weight:.medium)).multilineTextAlignment(.leading);Spacer(minLength:0);Image(systemName:"chevron.right").font(.caption)}.contentShape(Rectangle()).frame(minHeight:39)}.buttonStyle(.plain).accessibilityLabel(title)
    }
}
