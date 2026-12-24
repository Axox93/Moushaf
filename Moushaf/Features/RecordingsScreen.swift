import SwiftUI

@MainActor struct RecordingsScreen:View {
    @Bindable var store:LearningProgramStore
    @StateObject private var playback=PersonalRecitationPlayback()
    @AppStorage("voiceSaveTakes.v1") private var saveTakes=false
    @State private var recordings:[SavedRecitation]=[]
    @State private var deleting:SavedRecitation?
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
                    VStack(alignment:.leading,spacing:9) {
                        HStack {Image(systemName:"waveform");Text(item.title).font(.subheadline.bold());Spacer();if item.take.seconds>0 {Text(Duration.seconds(item.take.seconds).formatted(.time(pattern:.minuteSecond))).font(.caption.monospacedDigit())}}
                        HStack {Text(item.take.created,format:.dateTime.day().month().year().hour().minute());Spacer();Text(item.passage)}.font(.caption).foregroundStyle(.secondary)
                        if item.available {
                            HStack {Button("Écouter",systemImage:"play.circle") {Task {await playback.play(item.id)}};Spacer();Button("Arrêter",systemImage:"stop.circle") {playback.stop()}}.font(.caption).buttonStyle(.borderless)
                        } else {Text("Fichier indisponible sur cet iPhone").font(.caption).foregroundStyle(.secondary)}
                    }.padding(.vertical,6).swipeActions {Button("Supprimer",role:.destructive) {deleting=item;confirmDeletion=true}}
                }
            } header:{if !recordings.isEmpty {Text("\(recordings.count) enregistrement(s)")}}
            if let message=error ?? playback.error {Text(message).font(.caption).foregroundStyle(.red)}
        }.scrollContentBackground(.hidden).background(Palette.ivory).tint(Palette.burgundy).navigationTitle("Mes récitations enregistrées").navigationBarTitleDisplayMode(.inline)
        .task(id:store.revision) {refresh()}
        .refreshable {refresh()}
        .confirmationDialog("Supprimer cet enregistrement de l’iPhone ?",isPresented:$confirmDeletion,titleVisibility:.visible) {
            Button("Supprimer l’enregistrement",role:.destructive) {if let item=deleting {playback.stop();do {try store.deleteRecording(item.id);error=nil} catch {self.error=error.localizedDescription};deleting=nil;refresh()}}
            Button("Annuler",role:.cancel) {deleting=nil}
        } message:{Text("Tes statistiques et l’historique des signalements seront conservés.")}
        .onDisappear {playback.stop()}
    }
    private func refresh() {recordings=RecitationLibrary.entries(archive:store.archive)}
}
