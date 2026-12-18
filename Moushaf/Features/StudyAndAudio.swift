import SwiftUI
import UniformTypeIdentifiers

@MainActor struct TafsirLibrary:View {
    var verse:String? = nil
    var body:some View {
        NavigationStack { List {
            if let verse { Section { Text("Verset \(verse)").font(.headline);Text("Le passage exact n’est pas disponible localement. Les liens ouvrent les fiches officielles des ouvrages.").foregroundStyle(.secondary) } }
            Section("Bibliothèque française · Kutub") {
                Link(destination:URL(string:"https://kutub.io/fr/book/42")!) { Label("Consulter l’ouvrage As-Sa’di sur Kutub",systemImage:"books.vertical") }
                Link(destination:URL(string:"https://kutub.io/fr/book/7798")!) { Label("Consulter l’ouvrage At-Tabari sur Kutub",systemImage:"books.vertical") }
            }
            Section("Sources") {
                Text("Aucun commentaire n’est reproduit. L’import du texte, les favoris de passages et la synthèse vocale attendent la confirmation des droits, des auteurs et du statut de traduction française.").font(.callout)
                Link("Conditions Kutub",destination:URL(string:"https://kutub.io/fr/legal/terms")!)
            }
        }.navigationTitle("Tafsirs") }
    }
}

@MainActor struct MiniPlayer:View {
    @State private var audio=AudioPlayer.shared
    var body:some View {
        if let track=audio.current {
            HStack {
                Button { audio.playing ? audio.pause() : audio.play() } label:{ Image(systemName:audio.playing ? "pause.circle.fill" : "play.circle.fill").font(.title).frame(width:44,height:44) }.accessibilityLabel(audio.playing ? "Pause" : "Lecture")
                VStack(alignment:.leading) { Text(track.reciter).font(.subheadline.bold());Text("\(track.chapter):\(track.verse) · suivi au verset").font(.caption) }
                Spacer();Text(String(format:"%02d:%02d",Int(audio.progress)/60,Int(audio.progress)%60)).font(.caption.monospacedDigit())
            }.padding(.horizontal,16).background(Palette.ivory)
        }
    }
}

@MainActor struct AudioView:View {
    @State private var audio=AudioPlayer.shared
    @State private var importing=false
    @State private var importError:String?
    var body:some View {
        NavigationStack { List {
            Section {
                SunsetMosque().frame(height:180).clipShape(RoundedRectangle(cornerRadius:20))
                if let track=audio.current {
                    Text(ChapterNames.name(track.chapter)).font(.title.bold()).foregroundStyle(Palette.burgundy)
                    Text("\(track.reciter) · verset \(track.verse)")
                    Slider(value:Binding(get:{min(audio.progress,max(audio.duration,1))},set:{audio.seek($0)}),in:0...max(audio.duration,1)).accessibilityLabel("Position de lecture")
                    HStack { Button { audio.next(-1) } label:{ Image(systemName:"backward.end.fill").frame(width:44,height:44) };Spacer();Button { audio.playing ? audio.pause() : audio.play() } label:{ Image(systemName:audio.playing ? "pause.circle.fill" : "play.circle.fill").font(.system(size:56)) }.accessibilityLabel(audio.playing ? "Pause" : "Lecture");Spacer();Button { audio.next(1) } label:{ Image(systemName:"forward.end.fill").frame(width:44,height:44) } }
                    Picker("Vitesse",selection:Binding(get:{audio.rate},set:{audio.setRate($0)})) { ForEach([Float(0.75),1,1.25,1.5],id:\.self) { Text("\($0,specifier:"%.2g")×").tag($0) } }
                    Stepper("Répéter \(audio.repeatCount) fois",value:$audio.repeatCount,in:1...20)
                    Toggle("En boucle",isOn:$audio.loop)
                    Stepper("Silence : \(Int(audio.silence)) s",value:$audio.silence,in:0...30)
                } else { Text("Écouter le Coran").font(.title.bold());Text("Commencez par importer un enregistrement autorisé d’Al-Husary.").foregroundStyle(.secondary) }
            }
            Section("Récitations locales") {
                if audio.tracks.isEmpty { Text("Aucun téléchargement. Importez un dossier contenant manifest.json et les fichiers audio. Le format est documenté dans le projet.").font(.callout).foregroundStyle(.secondary) }
                ForEach(audio.tracks) { track in Button { audio.load(track);audio.play() } label:{ VStack(alignment:.leading) { Text("\(track.chapter):\(track.verse) · \(track.reciter)");Text(track.license).font(.caption).foregroundStyle(.secondary) } } }
                Button("Importer un dossier audio",systemImage:"square.and.arrow.down") { importing=true }
            }
            Section { Text("Synchronisation au verset uniquement, à condition d’importer un fichier par verset. Aucun repère de mot ni alignement français n’est inventé.").font(.caption).foregroundStyle(.secondary) }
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
        try manifest.write(to:target.appending(path:"manifest.json"),options:.atomic)
    }
}
