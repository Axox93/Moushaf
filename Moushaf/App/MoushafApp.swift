import SwiftUI
import SwiftData
import UIKit

@main @MainActor struct MoushafApp: App {
    @State private var startup=PersonalStoreStartup()
    var body:some Scene {
        WindowGroup {
            Group {
                if FamilyShelf.shared.active != nil { ChildHome() }
                else if let container=startup.container { RootView().modelContainer(container).tint(Palette.burgundy) }
                else {PersonalStoreRecoveryView(startup:startup)}
            }
            .onReceive(NotificationCenter.default.publisher(for:UIApplication.protectedDataDidBecomeAvailableNotification)) {_ in startup.retry()}
        }
    }
}

@MainActor private struct PersonalStoreRecoveryView:View {
    let startup:PersonalStoreStartup
    @State private var document:ArchiveDocument?
    @State private var exporting=false
    @State private var exportError:String?
    var body:some View {
        ScrollView {
            VStack(spacing:24) {
                Image(systemName:"externaldrive.badge.exclamationmark").font(.system(size:44)).foregroundStyle(Palette.burgundy)
                Text("Retrouvons vos données").font(.title2.bold())
                Text(startup.message).multilineTextAlignment(.center).foregroundStyle(.secondary)
                Button("Réessayer l’ouverture") {startup.retry()}.buttonStyle(.borderedProminent)
                Button("Sauvegarder mes données") {
                    do {document=ArchiveDocument(data:try startup.rescueArchive());exporting=true}
                    catch {exportError=error.localizedDescription}
                }.buttonStyle(.bordered)
                Text("Cette sauvegarde de secours contient vos fichiers personnels. Conservez-la dans Fichiers. Ne désinstallez pas l’application.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                ShareLink("Partager le diagnostic",item:startup.diagnostic)
            }.padding(28).frame(maxWidth:520).frame(maxWidth:.infinity).padding(.top,100)
        }.background(Palette.ivory).tint(Palette.burgundy)
        .fileExporter(isPresented:$exporting,document:document,contentType:.json,defaultFilename:"Tilawa-secours") {result in if case .failure(let error)=result {exportError=error.localizedDescription}}
        .alert("Sauvegarde",isPresented:Binding(get:{exportError != nil},set:{if !$0 {exportError=nil}})) {Button("Fermer") {}} message:{Text(exportError ?? "")}
    }
}

enum Palette {
    /// Filled controls retain the original brand; text and surfaces follow iOS.
    static var brand:Color {AppTheme.shared.colors.solid}
    static var burgundy:Color {AppTheme.shared.colors.text}
    static let ivory=adaptive(light:0xFCF7F0,dark:0x191519)
    static let surface=adaptive(light:0xFFFFFF,dark:0x292329)
    static let gold=adaptive(light:0xA56C18,dark:0xF1C677)
    static let heroStart=adaptive(light:0xFFF5DB,dark:0x382730)
    static var heroEnd:Color {AppTheme.shared.name=="Bordeaux" ? adaptive(light:0xFFC9AB,dark:0x56313E) : AppTheme.shared.colors.soft}
    static func adaptive(light:UInt32,dark:UInt32)->Color {
        Color(UIColor { traits in
            let rgb=traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red:CGFloat(rgb>>16)/255,green:CGFloat((rgb>>8)&255)/255,blue:CGFloat(rgb&255)/255,alpha:1)
        })
    }
    @MainActor static var categories:[Color] { (0..<7).map { HighlightPalette.shared.color($0) } }
    static let categoryNames=["Erreur","Hésitation","Révision","Maîtrise","Remarque","Mémorisation","Méditation"]
}

struct PageDestination:Identifiable { let id:Int;var reference:String?=nil }
@MainActor struct RootView:View {
    @Environment(\.modelContext) private var backupContext
    @Environment(\.scenePhase) private var phase
    @AppStorage("appMode") private var appMode=AppMode.auto
    @State private var tab=0
    @AppStorage("lightHour") private var lightHour=7
    @AppStorage("darkHour") private var darkHour=20
    @AppStorage("scheduledMode") private var scheduled=false
    @State private var hour=Calendar.current.component(.hour,from:Date())
    private var appliedScheme:ColorScheme? {
        scheduled ? (hour>=lightHour && hour<darkHour ? .light : .dark) : appMode.scheme
    }
    @State private var programmeSection = -1
    @State private var destination:PageDestination?
    @State private var previewTafsir:TafsirDestination?
    @State private var openingError:String?
    #if DEBUG
    @State private var studyPreview:String?
    #endif
    var body:some View {
        TabView(selection:$tab) {
            HomeView(open:open,openPosition:openPosition,openTab:{tab=$0},openProgramme:{programmeSection=$0;tab=2}).tabItem { Label("Accueil",systemImage:"house") }.tag(0)
            LibraryView(open:open,openReference:openReference,openPosition:openPosition).tabItem { Label("Coran",systemImage:"book") }.tag(1)
            ProgrammeView(open:open,initialSection:programmeSection,openPosition:openPosition).tabItem { Label("Programme",systemImage:"calendar") }.tag(2)
            ProgressScreen(open:openPosition).tabItem { Label("Progrès",systemImage:"chart.bar") }.tag(3)
        }
        .task(id:LearningProgramStore.shared.archive.results.count){
            try? await Task.sleep(for:.seconds(2))
            if !Task.isCancelled {LocalCopies.schedule(backupContext)}
        }
        .onChange(of:phase){_,next in if next == .active {LocalCopies.schedule(backupContext)}}
         .onOpenURL {url in
            guard url.scheme=="tilawa" else{return}
            switch url.host {
            case "read":open(max(1,min(604,UserDefaults.standard.integer(forKey:"lastPage"))))
            case "plan":tab=2
            case "progress":tab=3
            default:break
            }
        }
        .preferredColorScheme(appliedScheme)
        .tint(Palette.burgundy)
        .fullScreenCover(item:$destination) { destination in
            ReaderView(initialPage:destination.id,initialReference:destination.reference)
        }
        .onReceive(NotificationCenter.default.publisher(for:Notification.Name("TilawaReturnHome"))) {_ in destination=nil;tab=0}
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.didReceiveMemoryWarningNotification)) {_ in Task {await OfficialRecitationEngine.releaseWarmCache()}}
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.didEnterBackgroundNotification)) {_ in Task {await OfficialRecitationEngine.releaseWarmCache()}}
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.didBecomeActiveNotification)) {_ in refreshProgramme()}
        .onReceive(NotificationCenter.default.publisher(for:.NSCalendarDayChanged)) {_ in refreshProgramme()}
        .fullScreenCover(item:$previewTafsir) { target in UnifiedTafsirReader(reference:target.reference,initialAuthor:target.author) }
        .task {
            if CommandLine.arguments.contains("--uitest-reader") { open(520) }
            if CommandLine.arguments.contains("--uitest-fatiha") { open(1) }
            if CommandLine.arguments.contains("--uitest-hizb") { open(518) }
            if CommandLine.arguments.contains("--uitest-dhariyat") { openReference(51,1) }
            if CommandLine.arguments.contains("--uitest-library") { tab=1 }
            if CommandLine.arguments.contains("--uitest-programme") { tab=2 }
            if CommandLine.arguments.contains("--uitest-programme-progress") {tab=2}
            if CommandLine.arguments.contains("--uitest-progress") {tab=3}
            for page in 1...604 where CommandLine.arguments.contains("--uitest-page-\(page)") { open(page) }
            if CommandLine.arguments.contains("--uitest-translation") {openPosition(517,"49:12")}
            if CommandLine.arguments.contains("--uitest-tafsir") { previewTafsir = .init(reference:"1:1",author:42) }
            if CommandLine.arguments.contains("--uitest-sadi-verse") { previewTafsir = .init(reference:"50:36",author:42) }
        }
        #if DEBUG
        .preferredColorScheme(CommandLine.arguments.contains("--uitest-dark") ? .dark : appliedScheme)
        .task(id:scheduled){while scheduled && !Task.isCancelled {hour=Calendar.current.component(.hour,from:Date());try? await Task.sleep(for:.seconds(30))}}
        .sheet(isPresented:Binding(get:{studyPreview != nil},set:{if !$0 {studyPreview=nil}})) {if let studyPreview {StudyPreview(screen:studyPreview)}}
        .task {if let argument=CommandLine.arguments.first(where:{$0.hasPrefix("--uitest-screen-")}) {studyPreview=String(argument.dropFirst("--uitest-screen-".count))}}
        #endif
        .alert("Ouverture du Coran",isPresented:Binding(get:{openingError != nil},set:{if !$0 { openingError=nil }})) { Button("Fermer") {} } message:{ Text(openingError ?? "") }
    }
    private func open(_ page:Int) { destination=PageDestination(id:page) }
    private func refreshProgramme() {
        Task {let store=LearningProgramStore.shared;await store.prepare();store.ensureCurrentDayPlan()}
    }
    private func openPosition(_ page:Int,_ reference:String?) { destination=PageDestination(id:page,reference:reference) }
    private func openReference(_ chapter:Int,_ verse:Int) {
        Task {
            do { let page=try await CorpusRepository.shared.pageForReference(chapter:chapter,verse:verse);destination=PageDestination(id:page,reference:"\(chapter):\(verse)") }
            catch { openingError=error.localizedDescription }
        }
    }
}
