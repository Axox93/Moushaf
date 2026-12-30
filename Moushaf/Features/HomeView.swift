import SwiftUI
import SwiftData

/// Independent procedural illustration. Every contour is drawn locally.
@MainActor struct SunsetMosque:View {
    let hour:Int
    let preview:Color?
    init(hour:Int=Calendar.current.component(.hour,from:Date()),preview:Color?=nil) {self.hour=hour;self.preview=preview}
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        Canvas { context,size in
            let w=size.width,h=size.height
            let night=hour<6 || hour>=21
            let dark=night || scheme == .dark
            let day=hour>=11 && hour<17
            let sky:Color=preview ?? (AppTheme.shared.name != "Bordeaux" ? AppTheme.shared.colors.soft : night ? Color(red:0.19,green:0.15,blue:0.34) : day ? .cyan : hour<11 ? .pink : .orange)
            let base:Color=dark ? Color(red:0.16,green:0.07,blue:0.15) : Color(red:1,green:0.93,blue:0.84)
            context.fill(Path(CGRect(origin:.zero,size:size)),with:.color(base))
            context.fill(Path(CGRect(origin:.zero,size:size)),with:.linearGradient(Gradient(colors:[base,base,sky.opacity(dark ? 0.48 : 0.32)]),startPoint:.zero,endPoint:CGPoint(x:w,y:0)))
            if night {
                for i in 0..<18 {
                    context.fill(Path(ellipseIn:CGRect(x:w*(0.62+CGFloat(i*17%37)/100),y:h*CGFloat(i*13%38)/100,width:1.6,height:1.6)),with:.color(.white.opacity(0.7)))
                }
            }
            let sun=CGRect(x:w*(day ? 0.79 : 0.74),y:h*(night || day ? 0.16 : 0.47),width:36,height:36)
            var orb=Path(ellipseIn:sun)
            if night {orb=orb.subtracting(Path(ellipseIn:sun.offsetBy(dx:8,dy:-7)))}
            context.fill(orb,with:.color(Color(red:1,green:0.86,blue:0.5)))
            let pigment:Color=preview ?? (AppTheme.shared.name=="Bordeaux" ? (dark ? .black : day ? .orange : Palette.brand) : Palette.burgundy)
            for i in 0..<3 {
                let y=h*(0.61+CGFloat(i)*0.13)
                var hill=Path();hill.move(to:CGPoint(x:w*0.32,y:h))
                hill.addCurve(to:CGPoint(x:w,y:y-18),control1:CGPoint(x:w*0.7,y:y-65),control2:CGPoint(x:w*0.69,y:y+60))
                hill.addLine(to:CGPoint(x:w,y:h));hill.closeSubpath()
                context.fill(hill,with:.color(pigment.opacity(dark ? 0.32 : 0.12)))
            }
            let cream=pigment.opacity(dark ? 0.55 : 0.34)
            context.translateBy(x:w*0.2,y:h*0.07)
            context.scaleBy(x:0.81,y:0.8)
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
                context.fill(Path(roundedRect:door,cornerRadius:5),with:.color(dark ? .orange : Palette.brand.opacity(0.55)))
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
    @Environment(\.colorScheme) private var scheme
    @State private var reciting=false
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
                VStack(alignment:.leading,spacing:12) {
                    TimelineView(.everyMinute) {tick in hero(at:tick.date)}
                    HStack {
                        shortcut("Recherche","magnifyingglass") {openTab?(1)}
                        NavigationLink {BookmarksView(open:open,openPosition:openPosition)} label:{shortcutLabel("Signets","bookmark")}
                        shortcut("Réciter","mic") {reciting=true}
                        NavigationLink {MemoryTestSetup(store:learning)} label:{shortcutLabel("Test","checklist")}
                    }
                    TodayStudyCard(store:learning,plan:{openProgramme?(0)},read:{open(history.positions.first?.page ?? lastPage)})
                    PriorityPractice(store:learning)
                    NavigationLink {FindByVoice(store:learning,open:{p,id in if let openPosition {openPosition(p,id)} else {open(p)}})} label:{Label("Trouver un verset à la voix",systemImage:"waveform").font(.caption)}
                    Button {showProgress=true} label:{statistics}.buttonStyle(.plain)
                    Button {openProgramme?(1)} label:{week.dashboardCard()}.buttonStyle(.plain)
                    HomeObjectiveCard(store:learning,open:{openProgramme?(0)})
                    Button("Bilan") {showProgress=true}
                    Text("Lus récemment").font(.system(size:23,weight:.bold,design:.serif))
                    if history.positions.isEmpty {Text("Tes dernières lectures apparaîtront ici.").foregroundStyle(.secondary)}
                    ForEach(Array(history.positions.prefix(3))) {position in
                        Button {if let openPosition {openPosition(position.page,position.wordID ?? position.reference)} else {open(position.page)}} label:{
                            HStack {VStack(alignment:.leading,spacing:5) {Text(ChapterNames.name(position.chapter)).font(.headline);Text("Verset \(position.verse) · p. \(position.page)").font(.subheadline).foregroundStyle(.secondary)};Spacer();Image(systemName:"arrow.up.right")}.dashboardCard()
                        }
                    }
                    HStack {
                        NavigationLink("Mes annotations") {NotesView(reviewOnly:false,open:open,openPosition:openPosition)}
                        Spacer();NavigationLink("Tafsirs") {TafsirLibrary()}
                    }.font(.subheadline).padding(.bottom)
                }.padding(.horizontal,18).padding(.vertical,12)
            }.background(Palette.ivory)
                .navigationTitle("Tilawa").navigationBarTitleDisplayMode(.inline)
                .toolbar {ToolbarItem(placement:.topBarTrailing) {NavigationLink {SettingsView()} label:{Image(systemName:"gearshape").frame(width:40,height:40).background(Palette.surface,in:Circle())}.accessibilityLabel("Réglages")}}
                .fullScreenCover(isPresented:$reciting) {ReaderView(initialPage:history.positions.first?.page ?? (hasRead ? lastPage : 1),initialReference:history.positions.first?.wordID,startReciting:true)}
                .sheet(isPresented:$showProgress) {ProgressViewScreen(open:{page,ref in showProgress=false;if let openPosition {openPosition(page,ref)} else {open(page)}})}
                .task {await learning.prepare();learning.ensureCurrentDayPlan()}
        }.foregroundStyle(Palette.burgundy)
    }
    private func hero(at date:Date)->some View {
        let hour=Calendar.current.component(.hour,from:date)
        let dark=scheme == .dark || hour<6 || hour>=21
        return
        ZStack(alignment:.leading) {
            SunsetMosque(hour:hour)
            VStack(alignment:.leading,spacing:8) {
                DualCalendarLabel(date:date)
                Text(preferredName.isEmpty ? "As Salamou ‘Alaykoum" : "As Salamou ‘Alaykoum\n\(preferredName)").font(.system(size:22,weight:.bold,design:.serif)).lineLimit(2).minimumScaleFactor(0.85)
                if let p=history.positions.first {Text("\(ChapterNames.name(p.chapter)) · Verset \(p.verse) · p. \(p.page)").font(.subheadline.bold()).lineLimit(2)}
                else {Text("Le Coran, au quotidien").font(.subheadline)}
                Button {if let p=history.positions.first,let openPosition {openPosition(p.page,p.wordID ?? p.reference)} else {open(hasRead ? lastPage : 1)}} label:{Label(hasRead ? "Reprendre ma lecture" : "Ouvrir le Coran",systemImage:"book.fill").font(.caption.bold()).padding(.horizontal,13).padding(.vertical,8).background(dark ? Color.white : Palette.brand,in:Capsule()).foregroundStyle(dark ? Palette.brand : Color.white)}
                ProgressView(value:Double(history.positions.first?.page ?? (hasRead ? lastPage : 0)),total:604).tint(dark ? .orange : Palette.brand)
            }.foregroundStyle(dark ? Color.white : Palette.brand).padding(16).frame(maxWidth:.infinity,alignment:.leading)
        }.frame(minHeight:172).clipShape(RoundedRectangle(cornerRadius:23))
    }
    private var statistics:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {Text("Aujourd’hui").font(.system(size:21,weight:.bold,design:.serif));Spacer();Image(systemName:"flame.fill");Text("\(streak) jour\(streak==1 ? "" : "s")").font(.caption)}
            HStack(alignment:.top) {
                statistic(String(format:"%02d:%02d",Int(today?.activeSeconds ?? 0)/60,Int(today?.activeSeconds ?? 0)%60),"Temps actif")
                statistic("\(verseCount(todaySpoken))","Versets récités")
                statistic("\(todaySpoken.reduce(0) {$0+(VerifiedVoiceWords.words[$1]?.filter {$0.isLetter}.count ?? 0)})","Lettres repérées")
            }
            HStack {Text("Coran lu");Spacer();Text("\(verseCount(spoken)) / 6 236 versets")}.font(.caption)
            ProgressView(value:Double(verseCount(spoken)),total:6236).tint(Color(red:1,green:0.76,blue:0.44))
        }.padding(15).foregroundStyle(.white)
            .background {ZStack {LinearGradient(colors:AppTheme.shared.name=="Bordeaux" ? [Color(red:0.23,green:0.07,blue:0.18),Color(red:0.43,green:0.15,blue:0.27)] : [Palette.brand,Palette.brand.opacity(0.88)],startPoint:.leading,endPoint:.trailing);ProgrammeOrnament()}}
            .clipShape(RoundedRectangle(cornerRadius:24))
    }
    private func statistic(_ value:String,_ label:String)->some View {VStack(alignment:.leading,spacing:8) {Text(value).font(.system(size:21,weight:.semibold)).foregroundStyle(Color(red:1,green:0.76,blue:0.44));Text(label).font(.caption).lineLimit(2)}.frame(maxWidth:.infinity,alignment:.leading)}
    private var week:some View {
        HStack {
            ForEach(0..<7,id:\.self) {offset in
                let cal=Calendar(identifier:.iso8601)
                let start=cal.dateInterval(of:.weekOfYear,for:Date())?.start ?? Date()
                let date=cal.date(byAdding:.day,value:offset,to:start) ?? start
                let plan=(learning.archive.dailyPlans ?? []).last {$0.profileID==learning.archive.profileID && cal.isDate($0.date,inSameDayAs:date)}
                let learn=Set(plan?.learning ?? [])
                let review=Set((plan?.recent ?? [])+(plan?.acquired ?? []))
                let done=learn.intersection(learning.planningCompleted(on:date,review:false)).count+review.intersection(learning.planningCompleted(on:date,review:true)).count
                let fraction=CGFloat(done)/CGFloat(max(1,learn.count+review.count))
                VStack(spacing:7) {
                    Text(date.formatted(.dateTime.weekday(.narrow).locale(Locale(identifier:"fr_FR")))).font(.caption.bold())
                    ZStack {
                        Circle().stroke(Palette.burgundy.opacity(0.14),lineWidth:4)
                        Circle().trim(from:0,to:fraction).stroke(scheme == .dark ? Color.orange : Palette.brand,style:.init(lineWidth:4,lineCap:.round)).rotationEffect(.degrees(-90))
                    }.frame(width:24,height:24).accessibilityLabel("\(Int(fraction*100)) %")
                }.frame(maxWidth:.infinity)
            }
        }
    }
    private func shortcutLabel(_ title:String,_ symbol:String)->some View {VStack(spacing:8) {Image(systemName:symbol).font(.system(size:21)).frame(width:46,height:46).background(.pink.opacity(0.07),in:Circle());Text(title).font(.caption)}.frame(maxWidth:.infinity)}
    private func shortcut(_ title:String,_ symbol:String,action:@escaping ()->Void)->some View {Button(action:action) {shortcutLabel(title,symbol)}}
}


@MainActor struct ProgressViewScreen:View {
    var open:(Int,String?)->Void={_,_ in}
    @Environment(\.dismiss) private var dismiss
    var body:some View {NavigationStack {BilanView(open:open).toolbar {Button("Fermer") {dismiss()}}}}
}

@MainActor struct PriorityPractice:View {
    let store:LearningProgramStore
    @State private var active=false
    var body:some View {
        let errors=store.archive.errors.filter{$0.profileID==store.archive.profileID && $0.status == .unchecked}
        let refs=Dictionary(grouping:errors,by:{"\($0.chapter):\($0.verse)"})
        let keys=refs.keys.sorted{(refs[$0]?.flatMap(\.dates).count ?? 0) > (refs[$1]?.flatMap(\.dates).count ?? 0)}
        let scope=store.words.filter{keys.prefix(3).contains($0.verseRef)}
        if !scope.isEmpty {
            Button{active=true}label:{
                HStack{
                    Image(systemName:"target").foregroundStyle(.orange)
                    VStack(alignment:.leading){
                        Text("À consolider aujourd’hui").font(.system(.headline,design:.serif))
                        Text("\(min(keys.count,3)) passage(s) · 5 min").font(.caption)
                    }
                    Spacer()
                    Image(systemName:"play.circle.fill").font(.title2)
                }.padding(12).background(Color.orange.opacity(0.08),in:RoundedRectangle(cornerRadius:15))
            }.fullScreenCover(isPresented:$active){VersePracticeSession(words:scope,title:"À consolider")}
        }
    }
}
