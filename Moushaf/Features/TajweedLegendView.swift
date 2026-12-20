import SwiftUI

struct TajweedLegendView:View {
    private let rules:[(String,String)]=[
        ("Lettre muette","A5A5A5"),("Prolongation naturelle · 2 temps","CE9E00"),
        ("Prolongation séparée · 2, 4 ou 6 temps","FF7B00"),("Prolongation liée · 4 ou 5 temps","F40000"),
        ("Prolongation nécessaire · 6 temps","B50000"),("Ghounna / Ikhfa · nasalisation","09B000"),
        ("Qalqala · résonance","2FADFF"),("Tafkhim · emphase","3F48E6")]
    var body:some View {
        List {
            Section("Palette claire QPC V4") {
                ForEach(Array(rules.enumerated()),id:\.offset) { _,rule in HStack { Circle().fill(color(rule.1)).frame(width:22,height:22);Text(rule.0) } }
            }
            Section { Text("Légende des huit groupes du moushaf QCF V4 publiée par Quran Foundation. Les palettes sombres et sépia proviennent des mêmes polices. Les chiffres indiquent les durées données dans cette légende ; l’apprentissage des règles se fait avec un enseignant.").font(.footnote)
                Link("Documentation de la légende",destination:URL(string:"https://api-docs.quran.foundation/docs/tutorials/fonts/font-rendering/#color-key")!)
            }
        }.navigationTitle("Tajweed")
    }
    private func color(_ hex:String)->Color { let value=UInt(hex,radix:16) ?? 0;return Color(red:Double((value>>16)&255)/255,green:Double((value>>8)&255)/255,blue:Double(value&255)/255) }
}
