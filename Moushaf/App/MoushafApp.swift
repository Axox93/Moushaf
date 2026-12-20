import SwiftUI
import SwiftData

@main struct MoushafApp: App {
    private let container:ModelContainer?
    private let startupError:String?
    init() {
        do {
            container=try ModelContainer(for:Schema(versionedSchema:PersonalSchemaV2.self),migrationPlan:PersonalMigrationPlan.self,configurations:[ModelConfiguration(cloudKitDatabase:.none)])
            startupError=nil
        } catch { container=nil;startupError=error.localizedDescription }
    }
    var body:some Scene {
        WindowGroup {
            if let container { RootView().modelContainer(container).tint(Palette.burgundy) }
            else { ContentUnavailableView("Données personnelles indisponibles",systemImage:"externaldrive.badge.exclamationmark",description:Text(startupError ?? "Réessayez après avoir libéré de l’espace.")) }
        }
    }
}

enum Palette {
    static let burgundy=Color(red:0.35,green:0.035,blue:0.16)
    static let ivory=Color(red:0.99,green:0.97,blue:0.94)
    static let gold=Color(red:0.73,green:0.48,blue:0.16)
    @MainActor static var categories:[Color] { (0..<7).map { HighlightPalette.shared.color($0) } }
    static let categoryNames=["Erreur","Hésitation","Révision","Maîtrise","Remarque","Mémorisation","Méditation"]
}

struct PageDestination:Identifiable { let id:Int;var reference:String?=nil }
@MainActor struct RootView:View {
    @State private var tab=0
    @State private var destination:PageDestination?
    @State private var previewTafsir:TafsirDestination?
    @State private var openingError:String?
    var body:some View {
        TabView(selection:$tab) {
            HomeView(open:open,openPosition:openPosition).tabItem { Label("Accueil",systemImage:"house") }.tag(0)
            LibraryView(open:open,openReference:openReference,openPosition:openPosition).tabItem { Label("Coran",systemImage:"book") }.tag(1)
            ProgrammeView(open:open).tabItem { Label("Programme",systemImage:"calendar") }.tag(2)
            BookmarksView(open:open,openPosition:openPosition).tabItem { Label("Signets",systemImage:"bookmark") }.tag(3)
            SettingsView().tabItem { Label("Réglages",systemImage:"gearshape") }.tag(4)
        }
        .fullScreenCover(item:$destination) { destination in
            ReaderView(initialPage:destination.id,initialReference:destination.reference)
        }
        .fullScreenCover(item:$previewTafsir) { target in UnifiedTafsirReader(reference:target.reference,initialAuthor:target.author) }
        .task {
            if CommandLine.arguments.contains("--uitest-reader") { open(520) }
            if CommandLine.arguments.contains("--uitest-fatiha") { open(1) }
            if CommandLine.arguments.contains("--uitest-hizb") { open(518) }
            if CommandLine.arguments.contains("--uitest-dhariyat") { openReference(51,1) }
            if CommandLine.arguments.contains("--uitest-library") { tab=1 }
            if CommandLine.arguments.contains("--uitest-programme") { tab=2 }
            for page in [2,3,515,523,604] where CommandLine.arguments.contains("--uitest-page-\(page)") { open(page) }
            if CommandLine.arguments.contains("--uitest-tafsir") { previewTafsir = .init(reference:"1:1",author:42) }
            if CommandLine.arguments.contains("--uitest-qurtubi") { previewTafsir = .init(reference:"1:1",author:20855) }
            if CommandLine.arguments.contains("--uitest-sadi-verse") { previewTafsir = .init(reference:"50:36",author:42) }
            if CommandLine.arguments.contains("--uitest-qurtubi-verse") { previewTafsir = .init(reference:"50:36",author:20855) }
        }
        .alert("Ouverture du Coran",isPresented:Binding(get:{openingError != nil},set:{if !$0 { openingError=nil }})) { Button("Fermer") {} } message:{ Text(openingError ?? "") }
    }
    private func open(_ page:Int) { destination=PageDestination(id:page) }
    private func openPosition(_ page:Int,_ reference:String?) { destination=PageDestination(id:page,reference:reference) }
    private func openReference(_ chapter:Int,_ verse:Int) {
        Task {
            do { let page=try await CorpusRepository.shared.pageForReference(chapter:chapter,verse:verse);destination=PageDestination(id:page,reference:"\(chapter):\(verse)") }
            catch { openingError=error.localizedDescription }
        }
    }
}
