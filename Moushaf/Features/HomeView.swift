import SwiftUI
import SwiftData

/// Independent procedural illustration. Every contour is drawn locally.
@MainActor struct SunsetMosque:View {
    var body:some View {
        Canvas { context,size in
            let w=size.width,h=size.height
            let background=Path(CGRect(origin:.zero,size:size))
            context.fill(background,with:.linearGradient(Gradient(colors:[Palette.burgundy,Color(red:0.65,green:0.20,blue:0.28),Palette.gold]),startPoint:.zero,endPoint:CGPoint(x:w,y:h)))
            context.fill(Path(ellipseIn:CGRect(x:w*0.68,y:h*0.35,width:42,height:42)),with:.color(Color(red:1,green:0.85,blue:0.49)))
            for layer in 0..<3 {
                var mountain=Path();mountain.move(to:CGPoint(x:0,y:h))
                for n in 0...8 { mountain.addLine(to:CGPoint(x:CGFloat(n)*w/8,y:h*(0.62+CGFloat(layer)*0.10)-CGFloat((n*17+layer*11)%29))) }
                mountain.addLine(to:CGPoint(x:w,y:h));mountain.closeSubpath()
                context.fill(mountain,with:.color(Palette.burgundy.opacity(0.25+Double(layer)*0.15)))
            }
            let cream=Color(red:0.97,green:0.76,blue:0.46)
            var mosque=Path();mosque.addRect(CGRect(x:w*0.67,y:h*0.73,width:w*0.25,height:h*0.27))
            mosque.addEllipse(in:CGRect(x:w*0.69,y:h*0.55,width:w*0.21,height:h*0.31))
            mosque.addRect(CGRect(x:w*0.71,y:h*0.71,width:w*0.17,height:h*0.12))
            for x in [w*0.64,w*0.94] {
                mosque.addRect(CGRect(x:x,y:h*0.37,width:9,height:h*0.63))
                var cap=Path();cap.move(to:CGPoint(x:x-3,y:h*0.37));cap.addLine(to:CGPoint(x:x+4.5,y:h*0.26));cap.addLine(to:CGPoint(x:x+12,y:h*0.37));cap.closeSubpath();mosque.addPath(cap)
            }
            context.fill(mosque,with:.color(cream))
            for index in 0..<4 {
                let door=CGRect(x:w*0.70+CGFloat(index)*w*0.047,y:h*0.82,width:9,height:h*0.18)
                context.fill(Path(roundedRect:door,cornerRadius:5),with:.color(Palette.burgundy.opacity(0.8)))
            }
            var arch=Path();arch.move(to:CGPoint(x:w*0.57,y:h));arch.addLine(to:CGPoint(x:w*0.57,y:h*0.35));arch.addQuadCurve(to:CGPoint(x:w*0.81,y:8),control:CGPoint(x:w*0.56,y:h*0.12));arch.addQuadCurve(to:CGPoint(x:w-8,y:h*0.35),control:CGPoint(x:w-8,y:h*0.14));arch.addLine(to:CGPoint(x:w-8,y:h))
            context.stroke(arch,with:.color(Palette.gold),lineWidth:3)
        }.accessibilityHidden(true)
    }
}

@MainActor struct HomeView:View {
    let open:(Int)->Void
    var openPosition:((Int,String?)->Void)?=nil
    @AppStorage("lastPage") private var lastPage=520
    @AppStorage("hasRead") private var hasRead=false
    @AppStorage("dailyGoal") private var goal=10
    @Query private var days:[ReadingDay]
    @Query(sort:\Bookmark.created,order:.reverse) private var bookmarks:[Bookmark]
    @State private var showProgress=false
    @State private var learning=LearningProgramStore.shared
    @AppStorage("preferredName.v1") private var preferredName=""
    private var validated:Int { days.first { Calendar.current.isDateInToday($0.date) }?.validated.count ?? 0 }
    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    HStack(spacing:10) { Image("BrandMark").resizable().scaledToFit().frame(width:32,height:32).clipShape(RoundedRectangle(cornerRadius:8)).accessibilityHidden(true);Text("Tilawa").font(.title2.bold()) }.foregroundStyle(Palette.burgundy)
                    Text(preferredName.isEmpty ? "Salam" : "Salam \(preferredName)").font(.largeTitle.bold()).foregroundStyle(Palette.burgundy)
                    ZStack(alignment:.leading) {
                        SunsetMosque()
                        VStack(alignment:.leading,spacing:10) {
                            Text(hasRead ? "Dernière lecture" : "Bienvenue dans Tilawa").font(.headline)
                            Text(hasRead ? "Repère \(lastPage)" : "Le Coran, au quotidien").font(.title.bold())
                            Text(hasRead ? "Retrouvez votre lecture" : "Lire le Coran hors connexion").font(.subheadline)
                            Button { open(hasRead ? lastPage : 1) } label: { Label(hasRead ? "Reprendre" : "Ouvrir",systemImage:"arrow.right").font(.headline).padding(.horizontal,18).padding(.vertical,10).background(Palette.ivory,in:Capsule()).foregroundStyle(Palette.burgundy) }.padding(.top,8)
                        }.foregroundStyle(Palette.ivory).padding(22).frame(maxWidth:270,alignment:.leading)
                    }.frame(height:230).clipShape(RoundedRectangle(cornerRadius:22))
                    Button { showProgress=true } label: {
                        HStack(spacing:18) {
                            ZStack { Circle().stroke(Palette.burgundy.opacity(0.1),lineWidth:7);Circle().trim(from:0,to:min(1,Double(validated)/Double(max(goal,1)))).stroke(Palette.burgundy,style:StrokeStyle(lineWidth:7,lineCap:.round)).rotationEffect(.degrees(-90));Text("\(Int(min(1,Double(validated)/Double(max(goal,1)))*100)) %").font(.caption.bold()) }.frame(width:62,height:62)
                            VStack(alignment:.leading,spacing:4) { Text("Objectif du jour").font(.headline);Text("\(validated) pages validées sur \(goal)").font(.subheadline) }
                            Spacer();Image(systemName:"chevron.right")
                        }.foregroundStyle(Palette.burgundy).padding().background(Color.white,in:RoundedRectangle(cornerRadius:20))
                    }
                    HStack {
                        NavigationLink { TafsirLibrary() } label: { tile("Tafsirs","books.vertical",.pink) }
                        NavigationLink { NotesView(reviewOnly:true,open:open,openPosition:openPosition) } label: { tile("À revoir","arrow.triangle.2.circlepath",.orange) }
                        NavigationLink { NotesView(reviewOnly:false,open:open,openPosition:openPosition) } label: { tile("Mes notes","pencil",.green) }
                    }
                    NavigationLink { ProgrammeView(open:open) } label:{
                        VStack(alignment:.leading,spacing:9) {
                            Text("Mon programme").font(.title3.bold())
                            if let config=learning.archive.configuration { Text("\(config.dayType.rawValue) · \(config.dailyLines) lignes · \(config.reviewMinutes) min de révision").font(.subheadline);Text("Voir ma séance →").font(.headline) }
                            else { Text("Choisir mon rythme et mon premier passage").font(.subheadline) }
                        }.frame(maxWidth:.infinity,alignment:.leading).padding(18).background(.background,in:RoundedRectangle(cornerRadius:18)).foregroundStyle(Palette.burgundy)
                    }
                    Text("Mes signets").font(.title2.bold()).foregroundStyle(Palette.burgundy)
                    if bookmarks.isEmpty { Text("Vos passages favoris apparaîtront ici.").foregroundStyle(.secondary).padding(.vertical,12) }
                    ForEach(Array(bookmarks.prefix(3))) { item in Button { open(item.page) } label: { HStack { Image(systemName:"bookmark.fill");Text(item.wordID ?? "Page \(item.page)");Spacer();Image(systemName:"chevron.right") }.padding().background(.background,in:RoundedRectangle(cornerRadius:14)) } }
                }.padding(20)
            }.background(Palette.ivory)
            .sheet(isPresented:$showProgress) { ProgressViewScreen() }
        }
    }
    private func tile(_ title:String,_ symbol:String,_ color:Color)->some View { VStack(spacing:12) { Image(systemName:symbol).font(.title2);Text(title).font(.caption.bold()) }.frame(maxWidth:.infinity,minHeight:96).foregroundStyle(Palette.burgundy).background(color.opacity(0.08),in:RoundedRectangle(cornerRadius:16)) }
}

@MainActor struct ProgressViewScreen:View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("dailyGoal") private var goal=10
    @Query(sort:\ReadingDay.date,order:.reverse) private var days:[ReadingDay]
    private var completed:Set<Int> { Set(days.flatMap(\.validated)) }
    var body:some View {
        NavigationStack { Form {
            Stepper("Objectif : \(goal) pages / jour",value:$goal,in:1...100)
            Section("Khatma") { Text("\(completed.count) pages validées sur 604");ProgressView(value:Double(completed.count),total:604);Text("Estimation à l’objectif actuel : \(Int(ceil(Double(604-completed.count)/Double(max(goal,1))))) jours").foregroundStyle(.secondary) }
            Section("Historique") { ForEach(days) { day in VStack(alignment:.leading) { Text(day.date,style:.date);Text("\(day.consulted.count) consultées · \(day.validated.count) validées · \(Int(day.activeSeconds/60)) min actives").font(.caption) } } }
        }.navigationTitle("Ma lecture").toolbar { Button("Fermer") { dismiss() } } }
    }
}
