import SwiftUI

@MainActor struct RecordingsScreen:View {
    @Bindable var store:LearningProgramStore
    @StateObject private var playback=PersonalRecitationPlayback()
    @AppStorage("voiceSaveTakes.v1") private var saveTakes=false
    @State private var recordings:[SavedRecitation]=[]
    @State private var selecting=false
    @State private var chosen=Set<String>()
    @State private var pending=Set<String>()
    @State private var confirmDeletion=false
    @State private var error:String?
    var body:some View {
        List {
            Section {
                Toggle("Conserver mes prochaines récitations",isOn:$saveTakes).font(.subheadline)
                Text("Tes enregistrements restent sur cet iPhone. Les désactiver ne supprime pas ceux déjà conservés.").font(.caption).foregroundStyle(.secondary)
            }
            if recordings.isEmpty {ContentUnavailableView("Aucune récitation enregistrée",systemImage:"waveform",description:Text("Active l’enregistrement puis récite avec le microphone."))}
            Section {
                ForEach(recordings) {item in
                    HStack {
                    if selecting {Image(systemName:chosen.contains(item.id) ? "checkmark.circle.fill":"circle").font(.title2).foregroundStyle(Palette.brand)}
                    VStack(alignment:.leading,spacing:9) {
                        HStack {Image(systemName:"waveform");Text(item.title).font(.subheadline.bold());Spacer();if item.take.seconds>0 {Text(Duration.seconds(item.take.seconds).formatted(.time(pattern:.minuteSecond))).font(.caption.monospacedDigit())}}
                        HStack {Text(item.take.created,format:.dateTime.day().month().year().hour().minute());Spacer();Text(item.passage)}.font(.caption).foregroundStyle(.secondary)
                        if selecting {EmptyView()} else if item.available {
                            HStack {Button("Écouter",systemImage:"play.circle") {Task {await playback.play(item.id)}};Spacer();Button("Arrêter",systemImage:"stop.circle") {playback.stop()}}.font(.caption).buttonStyle(.borderless)
                        } else {Text("Fichier indisponible sur cet iPhone").font(.caption).foregroundStyle(.secondary)}
                    }.padding(.vertical,6)
                    }.contentShape(Rectangle()).overlay{
                        if selecting {
                            Button {if !chosen.insert(item.id).inserted {chosen.remove(item.id)}} label:{Color.clear.contentShape(Rectangle())}
                            .buttonStyle(.plain).accessibilityLabel(item.title).accessibilityValue(chosen.contains(item.id) ? "Sélectionné":"")
                        }
                    }.swipeActions {if !selecting {Button("Supprimer",role:.destructive) {pending=[item.id];confirmDeletion=true}}}
                }
            } header:{if !recordings.isEmpty {Text("\(recordings.count) enregistrement(s)")}}
            if let message=error ?? playback.error {Text(message).font(.caption).foregroundStyle(.red)}
        }.scrollContentBackground(.hidden).background(Palette.ivory).tint(Palette.burgundy).navigationTitle("Mes récitations enregistrées").navigationBarTitleDisplayMode(.inline)
        .task(id:store.revision) {refresh()}
        .refreshable {refresh()}
        .toolbar {
            if !recordings.isEmpty {
                Button(selecting ? "Annuler":"Sélectionner"){playback.stop();selecting.toggle();chosen=[]}
            }
        }
        .safeAreaInset(edge:.bottom){
            if selecting {
                HStack{
                    Button(chosen.count==recordings.count ? "Désélectionner":"Tout sélectionner"){
                        chosen=chosen.count==recordings.count ? []:Set(recordings.map(\.id))
                    }
                    Spacer()
                    Button("Supprimer (\(chosen.count))",role:.destructive){pending=chosen;confirmDeletion=true}.disabled(chosen.isEmpty)
                }.font(.subheadline.bold()).padding().background(.bar)
            }
        }
        .confirmationDialog(pending.count==1 ? "Supprimer cet enregistrement de l’iPhone ?":"Supprimer ces \(pending.count) enregistrements de l’iPhone ?",isPresented:$confirmDeletion,titleVisibility:.visible) {
            Button("Supprimer",role:.destructive) {
                playback.stop();error=nil
                for id in pending {
                    do {try store.deleteRecording(id);chosen.remove(id)}
                    catch {self.error="Suppression incomplète. "+error.localizedDescription;break}
                }
                pending=[];refresh();selecting = !chosen.isEmpty
            }
            Button("Annuler",role:.cancel) {pending=[]}
        } message:{Text("Tes statistiques et l’historique des signalements seront conservés.")}
        .onDisappear {playback.stop()}
    }
    private func refresh() {recordings=RecitationLibrary.entries(archive:store.archive);chosen.formIntersection(recordings.map(\.id));if recordings.isEmpty {selecting=false}}
}
