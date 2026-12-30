import WidgetKit
import SwiftUI
struct Moment:TimelineEntry {let date:Date}
struct Provider:TimelineProvider{
    func placeholder(in context:Context)->Moment{Moment(date:Date())}
    func getSnapshot(in context:Context,completion:@escaping(Moment)->Void){completion(placeholder(in:context))}
    func getTimeline(in context:Context,completion:@escaping(Timeline<Moment>)->Void){completion(Timeline(entries:[placeholder(in:context)],policy:.never))}
}
struct LinksView:View {
    @Environment(\.widgetFamily) var family
    var body:some View {
        VStack(alignment:.leading,spacing:10){
            Text("Tilawa").font(.system(.title2,design:.serif,weight:.bold))
            Link(destination:URL(string:"tilawa://read")!){Label("Reprendre",systemImage:"book")}
            if family == .systemMedium {
                HStack{
                    Link(destination:URL(string:"tilawa://plan")!){Label("Programme",systemImage:"calendar")}
                    Spacer()
                    Link(destination:URL(string:"tilawa://progress")!){Label("Progrès",systemImage:"chart.bar")}
                }
            }
        }.font(.subheadline).foregroundStyle(.white).widgetURL(URL(string:"tilawa://read"))
        .containerBackground(for:.widget){Color(red:0.33,green:0.03,blue:0.14)}
    }
}
@main struct TilawaWidget:Widget {
    var body:some WidgetConfiguration {
        StaticConfiguration(kind:"Tilawa.shortcuts",provider:Provider()){_ in LinksView()}
            .configurationDisplayName("Tilawa").description("Reprendre la lecture et accéder au programme.")
            .supportedFamilies([.systemSmall,.systemMedium])
    }
}
