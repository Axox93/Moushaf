#if DEBUG
import SwiftUI
@MainActor struct StudyPreview:View {
    let screen:String
    @State private var store=LearningProgramStore.shared
    @State private var seededSession=false
    @State private var checks=RecitationController()
    @State private var planningScope:PlanningScope?
    var body:some View {
        NavigationStack {
            Group {
                switch screen {
                case "Settings":SettingsView()
                case "VerifyClip":VerseVerification(voice:checks,allowed:nil,confirm:nil,settings:{},resume:{})
                case "NotesList":NotesView(reviewOnly:false,open:{_ in})
                case "Appearance":MushafAppearanceView()
                case "Colors":HighlightColorsView()
                case "Voice":VoiceSettingsView()
                case "Errors":ErrorsScreen()
                case "Signal":if let signal=store.archive.errors.first {SignalDetailView(signalID:signal.id,open:{_,_ in})}
                case "PlanningChoices":
                    PlanningCard(store:store,configure:{},show:{planningScope=$0})
                        .sheet(item:$planningScope) {scope in
                            NavigationStack {WeeklyPlanningView(store:store,open:{_ in},scope:scope).toolbar {Button("Fermer"){planningScope=nil}}}
                        }
                case "Planning":WeeklyPlanningView(store:store,open:{_ in})
                case "MemorySetup":MemoryTestSetup(store:store)
                case "Progress":ProgressScreen()
                case "Recordings":RecordingsScreen(store:store)
                case "Bilan-Memorisation":BilanView(initialSection:"Mémorisation")
                case "Bilan-Revisions":BilanView(initialSection:"Révisions")
                default:BilanView()
                }
            }
        }.tint(Palette.burgundy).task {
            if screen=="VerifyClip" {
                checks.alerts=[.init(id:"fixture-1",location:.init(chapter:57,verse:15,word:2),rule:"wrong_word",label:"Mot à vérifier"),.init(id:"fixture-2",location:.init(chapter:57,verse:16,word:1),rule:"short_vowel",label:"Voyelle à vérifier")]
            }
            await store.prepare()
            if (CommandLine.arguments.contains("--uitest-memory-learned") || CommandLine.arguments.contains("--uitest-memory-empty")),!seededSession {
                seededSession=true
                var testProfile=store.archive;testProfile.profileID=UUID();try? store.commit(testProfile)
                if CommandLine.arguments.contains("--uitest-memory-learned") {store.declareAcquired(wordIDs:Set(store.words.filter {$0.chapter==1}.map(\.id)))}
                return
            }
            if CommandLine.arguments.contains("--uitest-planning-session"),!seededSession {
                seededSession=true
                var testProfile=store.archive;testProfile.profileID=UUID();try? store.commit(testProfile)
                var config=LearningConfiguration();config.weekdays=[1,2,3,4,5,6,7];config.chapter=45;config.startPage=499;config.endPage=502;config.startReference="45:1";config.endReference="45:4";config.quantityMode="Versets";config.quantity=4;config.dailyLines=15
                store.configure(config);store.ensureCurrentDayPlan()
                return
            }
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
