#if DEBUG
import SwiftUI
@MainActor struct StudyPreview:View {
    let screen:String
    @State private var store=LearningProgramStore.shared
    var body:some View {
        NavigationStack {
            Group {
                switch screen {
                case "Settings":SettingsView()
                case "Appearance":MushafAppearanceView()
                case "Colors":HighlightColorsView()
                case "Voice":VoiceSettingsView()
                case "Errors":ErrorsScreen()
                case "Signal":if let signal=store.archive.errors.first {SignalDetailView(signalID:signal.id,open:{_,_ in})}
                case "Planning":WeeklyPlanningView(store:store,open:{_ in})
                case "Bilan-Memorisation":BilanView(initialSection:"Mémorisation")
                case "Bilan-Revisions":BilanView(initialSection:"Révisions")
                default:BilanView()
                }
            }
        }.tint(Palette.burgundy).task {
            await store.prepare()
            if CommandLine.arguments.contains("--uitest-demo-data") && store.archive.errors.isEmpty {
                store.configure(.init())
                store.declareAcquired(wordIDs:Set(store.words.filter {$0.chapter==1}.map(\.id)))
                store.confirmError(wordID:"49:13:1",page:517,category:"Mot différent détecté",eventID:"preview-only")
                store.ensureCurrentDayPlan()
            }
        }
    }
}
#endif
