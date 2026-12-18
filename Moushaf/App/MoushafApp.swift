import SwiftUI
import SwiftData

@main struct MoushafApp: App {
    private let container:ModelContainer?
    private let startupError:String?
    init() {
        do {
            container=try ModelContainer(for:Schema(versionedSchema:PersonalSchemaV1.self),migrationPlan:PersonalMigrationPlan.self,configurations:[ModelConfiguration(cloudKitDatabase:.none)])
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
    static let categories:[Color]=[.red,.orange,.yellow,.green,.blue,.purple,.pink]
    static let categoryNames=["Erreur","Hésitation","Révision","Maîtrise","Remarque","Mémorisation","Méditation"]
}

struct PageDestination:Identifiable { let id:Int }
@MainActor struct RootView:View {
    @State private var tab=0
    @State private var destination:PageDestination?
    var body:some View {
        TabView(selection:$tab) {
            HomeView(open:open).tabItem { Label("Accueil",systemImage:"house") }.tag(0)
            LibraryView(open:open).tabItem { Label("Coran",systemImage:"book") }.tag(1)
            AudioView().tabItem { Label("Audio",systemImage:"headphones") }.tag(2)
            BookmarksView(open:open).tabItem { Label("Signets",systemImage:"bookmark") }.tag(3)
            SettingsView().tabItem { Label("Réglages",systemImage:"gearshape") }.tag(4)
        }
        .fullScreenCover(item:$destination) { ReaderView(initialPage:$0.id) }
    }
    private func open(_ page:Int) { destination=PageDestination(id:page) }
}
