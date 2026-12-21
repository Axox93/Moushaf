import SwiftUI

struct ReaderMenuPanel:View {
    let page:Int
    let learning:()->Void
    let review:()->Void
    let browse:()->Void
    let choose:()->Void
    let home:()->Void
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            Text("Valider mon travail").font(.system(size:23,weight:.bold,design:.serif))
            Text("Page \(page)").font(.subheadline).foregroundStyle(.secondary)
            Divider()
            row("Valider mon apprentissage","graduationcap",gold:true,action:learning)
            row("Valider ma révision","arrow.triangle.2.circlepath",action:review)
            Divider()
            row("Parcourir","safari",action:browse)
            row("Choisir une page","book",action:choose)
            Divider()
            row("Revenir à l’accueil","house.fill",action:home)
        }.padding(18).frame(width:315).foregroundStyle(Palette.burgundy).background(Palette.ivory)
    }
    private func row(_ title:String,_ symbol:String,gold:Bool=false,action:@escaping ()->Void)->some View {
        Button(action:action) {HStack(spacing:11) {Image(systemName:symbol).font(.system(size:23)).foregroundStyle(gold ? Palette.gold : Palette.burgundy).frame(width:37,height:39).background(.white.opacity(0.7),in:RoundedRectangle(cornerRadius:10));Text(title).font(.system(size:16,weight:.medium)).multilineTextAlignment(.leading);Spacer(minLength:0);Image(systemName:"chevron.right").font(.caption)}.contentShape(Rectangle()).frame(minHeight:43)}.buttonStyle(.plain).accessibilityLabel(title)
    }
}
