import SwiftUI
import SwiftData

/// Independent procedural illustration. Every contour is drawn locally.
@MainActor struct SunsetMosque:View {
    var body:some View {
        Canvas { context,size in
            let w=size.width,h=size.height
            let background=Path(CGRect(origin:.zero,size:size))
            context.fill(background,with:.linearGradient(Gradient(colors:[Color(red:1,green:0.96,blue:0.86),Color(red:1,green:0.79,blue:0.67)]),startPoint:.zero,endPoint:CGPoint(x:w,y:h)))
            context.fill(Path(ellipseIn:CGRect(x:w*0.68,y:h*0.35,width:42,height:42)),with:.color(Color(red:1,green:0.85,blue:0.49)))
            let cream=Palette.burgundy.opacity(0.22)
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

        }.accessibilityHidden(true)
    }
}

@MainActor struct HomeView:View {
    let open:(Int)->Void
    var openPosition:((Int,String?)->Void)?=nil
    var openTab:((Int)->Void)?=nil
    var openProgramme:((Int)->Void)?=nil
    @AppStorage("lastPage") private var lastPage=520
    @AppStorage("hasRead") private var hasRead=false
    @AppStorage("preferredName.v1") private var preferredName=""
    @Query private var days:[ReadingDay]
    @State private var learning=LearningProgramStore.shared
    @State private var history=ReadingHistoryStore.shared
    @State private var showProgress=false
    private var today:ReadingDay? {days.first {Calendar.current.isDateInToday($0.date)}}
    private var spoken:Set<String> {Set((learning.archive.recitationPractices ?? []).filter {$0.profileID==learning.archive.profileID}.flatMap(\.wordIDs))}
    private var todaySpoken:Set<String> {Set((learning.archive.recitationPractices ?? []).filter {$0.profileID==learning.archive.profileID && Calendar.current.isDateInToday($0.date)}.flatMap(\.wordIDs))}
    private func verseCount(_ ids:Set<String>)->Int {
        Dictionary(grouping:learning.words,by:{"\($0.chapter):\($0.verse)"}).values.filter {!$0.isEmpty && $0.allSatisfy {ids.contains($0.id)}}.count
    }
    private var activeDates:Set<Date> {Set(days.filter {$0.activeSeconds>0 || !$0.validated.isEmpty}.map {Calendar.current.startOfDay(for:$0.date)})}
    private var streak:Int {
        var date=Calendar.current.startOfDay(for:Date()),count=0
        if !activeDates.contains(date) {date=Calendar.current.date(byAdding:.day,value:-1,to:date) ?? date}
        while activeDates.contains(date) {count+=1;guard let prior=Calendar.current.date(byAdding:.day,value:-1,to:date) else {break};date=prior}
        return count
    }
    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:20) {
                    hero
                    HStack {
                        shortcut("Recherche","magnifyingglass") {openTab?(1)}
                        NavigationLink {BookmarksView(open:open,openPosition:openPosition)} label:{shortcutLabel("Signets","bookmark")}
                        NavigationLink {ProgrammeView(open:open,initialSection:3)} label:{shortcutLabel("Erreurs","pencil.line")}
                        shortcut("Bilan","chart.bar") {showProgress=true}
                    }
                    statistics
                    PlanningCard(store:learning,openDay:{openProgramme?(0)},openWeek:{openProgramme?(1)})
                    Text("Cette semaine").font(.system(size:23,weight:.bold,design:.serif))
                    week.dashboardCard()
                    Text("Lus récemment").font(.system(size:23,weight:.bold,design:.serif))
                    if history.positions.isEmpty {Text("Tes dernières lectures apparaîtront ici.").foregroundStyle(.secondary)}
                    ForEach(Array(history.positions.prefix(3))) {position in
                        Button {if let openPosition {openPosition(position.page,position.wordID ?? position.reference)} else {open(position.page)}} label:{
                            HStack {VStack(alignment:.leading,spacing:5) {Text(ChapterNames.name(position.chapter)).font(.headline);Text("Verset \(position.verse) · p. \(position.page)").font(.subheadline).foregroundStyle(.secondary)};Spacer();Image(systemName:"arrow.up.right")}.dashboardCard()
                        }
                    }
                    HStack {
                        NavigationLink("Mes notes") {NotesView(reviewOnly:false,open:open,openPosition:openPosition)}
                        Spacer();NavigationLink("Tafsir As-Sa’di") {TafsirLibrary()}
                    }.font(.subheadline).padding(.bottom)
                }.padding(.horizontal,18).padding(.vertical,12)
            }.background(Palette.ivory)
                .navigationTitle("Tilawa").navigationBarTitleDisplayMode(.inline)
                .toolbar {ToolbarItem(placement:.topBarTrailing) {NavigationLink {SettingsView()} label:{Image(systemName:"gearshape").frame(width:40,height:40).background(.white,in:Circle())}.accessibilityLabel("Réglages")}}
                .sheet(isPresented:$showProgress) {ProgressViewScreen()}
                .task {await learning.prepare()}
        }.foregroundStyle(Palette.burgundy)
    }
    private var hero:some View {
        ZStack(alignment:.leading) {
            SunsetMosque()
            VStack(alignment:.leading,spacing:12) {
                Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide))).font(.caption.bold()).foregroundStyle(.secondary)
                Text(preferredName.isEmpty ? "As Salamou ‘Alaykoum" : "As Salamou ‘Alaykoum \(preferredName)").font(.system(size:29,weight:.bold,design:.serif)).lineLimit(2).minimumScaleFactor(0.85)
                if let p=history.positions.first {Text("\(ChapterNames.name(p.chapter)) · Verset \(p.verse) · p. \(p.page)").font(.subheadline.bold()).lineLimit(2)}
                else {Text("Le Coran, au quotidien").font(.subheadline)}
                Button {if let p=history.positions.first,let openPosition {openPosition(p.page,p.wordID ?? p.reference)} else {open(hasRead ? lastPage : 1)}} label:{Label(hasRead ? "Reprendre" : "Ouvrir",systemImage:"book.fill").font(.headline).padding(.horizontal,18).padding(.vertical,11).background(Palette.burgundy,in:Capsule()).foregroundStyle(.white)}
            }.padding(18).frame(maxWidth:.infinity,alignment:.leading)
        }.frame(minHeight:200).clipShape(RoundedRectangle(cornerRadius:23))
    }
    private var statistics:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {Text("Aujourd’hui").font(.system(size:25,weight:.bold,design:.serif));Spacer();Image(systemName:"flame.fill");Text("\(streak) jour\(streak==1 ? "" : "s")").font(.caption)}
            HStack(alignment:.top) {
                statistic(String(format:"%02d:%02d",Int(today?.activeSeconds ?? 0)/60,Int(today?.activeSeconds ?? 0)%60),"Temps actif")
                statistic("\(verseCount(todaySpoken))","Versets récités")
                statistic("\(todaySpoken.reduce(0) {$0+(VerifiedVoiceWords.words[$1]?.filter {$0.isLetter}.count ?? 0)})","Lettres repérées")
            }
            HStack {Text("Coran lu");Spacer();Text("\(verseCount(spoken)) / 6 236 versets")}.font(.caption)
            ProgressView(value:Double(verseCount(spoken)),total:6236).tint(Color(red:1,green:0.76,blue:0.44))
        }.padding(20).foregroundStyle(.white)
            .background {ZStack {LinearGradient(colors:[Color(red:0.23,green:0.07,blue:0.18),Color(red:0.43,green:0.15,blue:0.27)],startPoint:.leading,endPoint:.trailing);ProgrammeOrnament()}}
            .clipShape(RoundedRectangle(cornerRadius:24))
    }
    private func statistic(_ value:String,_ label:String)->some View {VStack(alignment:.leading,spacing:8) {Text(value).font(.system(size:25,weight:.semibold)).foregroundStyle(Color(red:1,green:0.76,blue:0.44));Text(label).font(.caption).lineLimit(2)}.frame(maxWidth:.infinity,alignment:.leading)}
    private var week:some View {
        HStack {
            ForEach(0..<7,id:\.self) {offset in
                let cal=Calendar.current
                let start=cal.dateInterval(of:.weekOfYear,for:Date())?.start ?? Date()
                let date=cal.date(byAdding:.day,value:offset,to:start) ?? start
                VStack(spacing:14) {Text(date.formatted(.dateTime.weekday(.narrow))).font(.caption.bold());Circle().fill(activeDates.contains(cal.startOfDay(for:date)) ? Palette.burgundy : .gray.opacity(0.18)).frame(width:13,height:13)}.frame(maxWidth:.infinity)
            }
            Button {showProgress=true} label:{Image(systemName:"chevron.right").frame(width:32,height:44)}.accessibilityLabel("Bilan de la semaine")
        }
    }
    private func shortcutLabel(_ title:String,_ symbol:String)->some View {VStack(spacing:8) {Image(systemName:symbol).font(.system(size:21)).frame(width:46,height:46).background(.pink.opacity(0.07),in:Circle());Text(title).font(.caption)}.frame(maxWidth:.infinity)}
    private func shortcut(_ title:String,_ symbol:String,action:@escaping ()->Void)->some View {Button(action:action) {shortcutLabel(title,symbol)}}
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
