import SwiftUI
import UniformTypeIdentifiers

@MainActor struct MiniPlayer:View {
    @State private var audio=AudioPlayer.shared
    var body:some View {
        if let track=audio.current {
            HStack {
                Button { audio.playing ? audio.pause() : audio.play() } label:{ Image(systemName:audio.playing ? "pause.circle.fill" : "play.circle.fill").font(.title).frame(width:44,height:44) }.accessibilityLabel(audio.playing ? "Pause" : "Lecture")
                Menu {
                    ForEach(Reciter.all) {q in Button(q.name) {audio.select(q)}}
                    Menu("Vitesse") {ForEach([Float(0.5),0.75,1,1.25,1.5,1.75,2],id:\.self) {speed in Button("\(speed,specifier:"%.2g")×") {audio.setRate(speed)}}}
                    Button(audio.continuous ? "Arrêter après ce verset" : "Continuer la sourate") {
                        audio.continuous.toggle()
                        let key=track.chapter*1000+track.verse
                        audio.allowedReferenceRange=key...(audio.continuous ? track.chapter*1000+((try? QuranNavigation.bundled())?.chapter(track.chapter)?.verseCount ?? track.verse) : key)
                    }
                } label:{
                    VStack(alignment:.leading) {
                        Label(track.reciter,systemImage:"chevron.down").font(.subheadline.bold()).lineLimit(1)
                        Text("\(track.chapter):\(track.verse) · " + (audio.timed ? "mot par mot" : "suivi au verset")).font(.caption)
                    }
                }
                Spacer();Text(String(format:"%02d:%02d",Int(audio.progress)/60,Int(audio.progress)%60)).font(.caption.monospacedDigit())
                Button {audio.close()} label:{Image(systemName:"xmark").font(.system(size:12,weight:.semibold)).frame(width:36,height:36)}.accessibilityLabel("Fermer le lecteur audio").accessibilityIdentifier("close-reciter")
            }.padding(.horizontal,16).background(Palette.ivory)
        }
    }
}

@MainActor struct AudioView:View {
    @State private var audio=AudioPlayer.shared
    @State private var chapter=1
    @State private var importing=false
    @State private var importError:String?
    var body:some View {
        NavigationStack { List {
            Section("Réciteur") {
                Picker("Voix",selection:Binding(get:{audio.reciter},set:{audio.select($0)})) {
                    ForEach(Reciter.all) {q in Text(q.name).tag(q)}
                }
                Picker("Arrêt dans le Moushaf",selection:Binding(get:{audio.stopRule},set:{audio.updateStop($0)})) {ForEach(ListeningStop.allCases,id:\.self) {Text($0.rawValue).tag($0)}}
                Picker("Sourate",selection:$chapter) {
                    ForEach(1...114,id:\.self) {n in Text("\(n) · \(ChapterNames.name(n))").tag(n)}
                }
                Button("Télécharger la sourate",systemImage:"arrow.down.circle") {audio.downloadChapter(chapter)}.disabled(audio.batchTask != nil)
                if audio.batchTask != nil {Button("Interrompre") {audio.batchTask?.cancel()}}
                if !audio.batchStatus.isEmpty {Text(audio.batchStatus).font(.caption)}
            }
            Section {
                SunsetMosque().frame(height:180).clipShape(RoundedRectangle(cornerRadius:20))
                if let track=audio.current {
                    Text(ChapterNames.name(track.chapter)).font(.title.bold()).foregroundStyle(Palette.burgundy)
                    Text("\(track.reciter) · verset \(track.verse)")
                    Slider(value:Binding(get:{min(audio.progress,max(audio.duration,1))},set:{audio.seek($0)}),in:0...max(audio.duration,1)).accessibilityLabel("Position de lecture")
                    HStack { Button { audio.next(-1) } label:{ Image(systemName:"backward.end.fill").frame(width:44,height:44) };Spacer();Button { audio.playing ? audio.pause() : audio.play() } label:{ Image(systemName:audio.playing ? "pause.circle.fill" : "play.circle.fill").font(.system(size:56)) }.accessibilityLabel(audio.playing ? "Pause" : "Lecture");Spacer();Button { audio.next(1) } label:{ Image(systemName:"forward.end.fill").frame(width:44,height:44) } }
                    Picker("Vitesse",selection:Binding(get:{audio.rate},set:{audio.setRate($0)})) { ForEach([Float(0.5),0.75,1,1.25,1.5,1.75,2],id:\.self) { Text("\($0,specifier:"%.2g")×").tag($0) } }
                    Stepper("Répéter \(audio.repeatCount) fois",value:$audio.repeatCount,in:1...20)
                    Toggle("En boucle",isOn:$audio.loop)
                    Stepper("Silence : \(Int(audio.silence)) s",value:$audio.silence,in:0...30)
                } else { Text("Écouter le Coran").font(.title.bold());Text("Sélectionne un verset dans le Moushaf ou une récitation locale.").foregroundStyle(.secondary) }
            }
            Section("Récitations locales") {
                if audio.tracks.isEmpty { Text("Aucun téléchargement. Importez un dossier contenant manifest.json et les fichiers audio. Le format est documenté dans le projet.").font(.callout).foregroundStyle(.secondary) }
                ForEach(audio.tracks) { track in Button { audio.allowedReferenceRange=nil;audio.load(track);audio.play() } label:{ VStack(alignment:.leading) { Text("\(track.chapter):\(track.verse) · \(track.reciter)");Text(track.license).font(.caption).foregroundStyle(.secondary) } } }
                Button("Importer un dossier audio",systemImage:"square.and.arrow.down") { importing=true }
            }
            Section { Text("Le suivi mot par mot dépend des minutages disponibles pour chaque verset. Les autres passages et les imports personnels sont suivis au verset.").font(.caption).foregroundStyle(.secondary) }
            if let error=audio.error ?? importError { Text(error).foregroundStyle(.red) }
        }.navigationTitle("Écoute")
            .fileImporter(isPresented:$importing,allowedContentTypes:[.folder]) { result in
                do { let url=try result.get();let access=url.startAccessingSecurityScopedResource();defer { if access { url.stopAccessingSecurityScopedResource() } };try importFolder(url);audio.reload() } catch { importError=error.localizedDescription }
            }
        }
    }
    private func importFolder(_ source:URL) throws {
        let manifest=try Data(contentsOf:source.appending(path:"manifest.json"))
        let tracks=try JSONDecoder().decode([AudioTrack].self,from:manifest)
        guard !tracks.isEmpty,tracks.count<=10_000,Set(tracks.map(\.id)).count==tracks.count,
              tracks.allSatisfy({AudioPlayer.validFilename($0.filename) && !$0.source.isEmpty && !$0.license.isEmpty && (1...114).contains($0.chapter) && $0.verse>0 && (1...604).contains($0.page)}) else { throw CocoaError(.fileReadCorruptFile) }
        let manager=FileManager.default
        for track in tracks {
            let file=source.appending(path:track.filename)
            let resource=try file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey])
            guard resource.isRegularFile==true,resource.isSymbolicLink != true else { throw CocoaError(.fileReadCorruptFile) }
        }
        let target=URL.documentsDirectory.appending(path:"Audio",directoryHint:.isDirectory)
        try manager.createDirectory(at:target,withIntermediateDirectories:true)
        // Stage each file before replacing. The manifest is committed last.
        for filename in Set(tracks.map(\.filename)) {
            let data=try Data(contentsOf:source.appending(path:filename),options:.mappedIfSafe)
            try data.write(to:target.appending(path:filename),options:.atomic)
        }
        let currentURL=target.appending(path:"manifest.json")
        let existing=(try? JSONDecoder().decode([AudioTrack].self,from:Data(contentsOf:currentURL))) ?? []
        var merged=Dictionary(existing.map {($0.id,$0)},uniquingKeysWith:{$1})
        for track in tracks { merged[track.id]=track }
        try JSONEncoder().encode(merged.values.sorted {($0.reciter,$0.chapter,$0.verse)<($1.reciter,$1.chapter,$1.verse)}).write(to:currentURL,options:.atomic)
    }
}
