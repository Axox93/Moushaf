import SwiftUI

struct ReaderPanel:Identifiable {let word:QuranWord;var id:String {word.id}}
enum PassageAction {case annotate,hide,validate,similar,close}
struct PassagePanel:View {
    let word:QuranWord
    let hidden:Bool
    let action:(PassageAction)->Void
    @State private var details=false
    @State private var tab=0
    @State private var ref=""
    @State private var chosen=""
    @State private var target:BookmarkTarget?
    @State private var deck=ClipDeck()
    @State private var job:Task<Void,Never>?
    @State private var message=""
    @State private var busy=false
    @State private var tafsir=false
    private var reference:String {ref.isEmpty ? word.verseKey:ref}
    private var parts:[Int] {reference.split(separator:":").compactMap {Int($0)}}
    private var chapter:Int {parts.first ?? word.chapter}
    private var verse:Int {parts.last ?? word.verse}
    private var page:Int {(try? QuranNavigation.bundled().pageForReference(chapter:chapter,verse:verse)) ?? word.page}
    private var id:String {chosen.isEmpty ? (word.isMarker ? reference+":1":word.id):chosen}
    private var position:Int {Int(id.split(separator:":").last ?? "") ?? 1}
    private var title:String {"Page \(page) · \(ChapterNames.name(chapter)) · Verset \(verse)"}
    var body:some View {
        ScrollView {VStack(alignment:.leading,spacing:10) {
            if details {
                Picker("Lecture",selection:$tab) {Text("Mot à mot").tag(0);Text("Traduction").tag(1);Text("Tafsir").tag(2)}.pickerStyle(.segmented)
            }
            Text(title).font(.caption).foregroundStyle(.secondary)
            if details && tab==0 {pairs}
            else {ArabicExcerpt(reference:reference,selected:word.isMarker && !details ? []:[id])}
            if !message.isEmpty {Text(message).font(.caption)}
            if busy {ProgressView()}
            if !details {
                VStack(spacing:0) {
                    row(word.isMarker ? "Écouter ce verset":"Écouter ce mot","play"){listen(single:!word.isMarker)}
                    row("Ajouter un signet","bookmark"){target=BookmarkTarget(page:page,word:word.isMarker ? reference:id)}
                    row("Traduction et tafsir","character.book.closed"){details=true}
                    row("Annoter le passage","pencil"){action(.annotate)}
                    row(hidden ? "Réafficher ce verset":"Masquer ce verset","eye.slash"){action(.hide)}
                    row("Valider jusqu’ici","checkmark.circle"){action(.validate)}
                    row("Versets similaires","rectangle.on.rectangle"){action(.similar)}
                }.background(Palette.surface,in:RoundedRectangle(cornerRadius:16))
                Button("Fermer"){action(.close)}.buttonStyle(StudyPrimaryButton())
            } else {
                if tab==1 {Text(FrenchTranslation.verse(reference) ?? "Traduction indisponible").font(.body).studyCard()}
                if tab==2 {UnifiedTafsirReader(reference:reference).id(reference).frame(height:440)}
                HStack {Button("Précédent",systemImage:"chevron.left"){move(-1)};Spacer();Text(reference).font(.headline);Spacer();Button("Suivant",systemImage:"chevron.right"){move(1)}}.labelStyle(.iconOnly)
                Button("Revenir au passage"){chosen="";ref="";details=false;deck.stop();message=""}
            }
        }.padding(16)}.background(Palette.ivory).tint(Palette.burgundy)
        .presentationDetents([.fraction(0.7),.large]).presentationDragIndicator(.visible)
        .sheet(item:$target){BookmarkChooser(target:$0)}
        .onDisappear {job?.cancel();deck.stop()}
    }
    private func row(_ title:String,_ symbol:String,_ run:@escaping ()->Void)->some View {
        Button(action:run) {HStack {Image(systemName:symbol).frame(width:30,height:30).background(Palette.brand.opacity(0.09),in:Circle());Text(title);Spacer();Image(systemName:"chevron.right").font(.caption)}.font(.subheadline).padding(.horizontal,12).frame(height:45).contentShape(Rectangle())}
    }
    private var pairs:some View {
        VStack {
            LazyVGrid(columns:[GridItem(.adaptive(minimum:88))],spacing:9) {
                ForEach(ArabicExcerpt.words(reference),id:\.0) {pair in
                    Button {chosen=pair.0;message="";job?.cancel();deck.stop()} label:{
                        VStack {Text(pair.1).font(.custom("AmiriQuran-Regular",size:25));Text(FrenchTranslation.word(pair.0) ?? "—").font(.caption2).multilineTextAlignment(.center)}
                            .frame(maxWidth:.infinity).padding(5).background(pair.0==id ? Color.orange.opacity(0.25):Color.clear,in:RoundedRectangle(cornerRadius:10))
                    }
                }
            }.environment(\.layoutDirection,.rightToLeft)
            HStack {
                Button("Écouter",systemImage:"play"){listen(single:true)}.labelStyle(.iconOnly)
                VStack(alignment:.leading) {Text(FrenchTranslation.word(id) ?? "—").font(.subheadline.bold());Text("Mot \(position)").font(.caption)}
                Spacer()
                Button("Ajouter un signet",systemImage:"bookmark"){target=BookmarkTarget(page:page,word:id)}.labelStyle(.iconOnly)
            }.studyCard()
            Button("Ajouter au vocabulaire") {
                let key=id,p=page
                Task {
                    if let data=try? await CorpusRepository.shared.page(p),let w=data.words.first(where:{$0.id==key}) {
                        VocabularyStore.shared.add(w);message=VocabularyStore.shared.error ?? "Mot dans le vocabulaire"
                    }
                }
            }.buttonStyle(StudyPrimaryButton())
        }
    }
    private func move(_ step:Int) {
        guard let nav=try? QuranNavigation.bundled() else {return}
        var c=chapter,v=verse+step
        if v<1 {c-=1;v=nav.chapter(c)?.verseCount ?? 0}
        else if v>(nav.chapter(c)?.verseCount ?? 0) {c+=1;v=1}
        guard nav.chapter(c) != nil else {return}
        job?.cancel();deck.stop();message="";busy=false
        ref="\(c):\(v)";chosen=ref+":1"
    }
    private func listen(single:Bool) {
        job?.cancel();deck.stop();message=""
        let c=chapter,v=verse,n=position
        job=Task {
            busy=true
            defer {if !Task.isCancelled {busy=false}}
            do {
                let audio=AudioPlayer.shared
                audio.pause()
                await AudioSessionCoordinator.shared.stopForPlayback()
                var range:Range<Double>?
                if single {
                    guard let cue=audio.reciter.timings(chapter:c,verse:v).first(where:{$0.count==3 && $0[0]==n && $0[2]>$0[1]}) else {message="Ce récitateur ne fournit pas de repère pour ce mot.";return}
                    range=Double(cue[1])/1000..<Double(cue[2])/1000
                }
                let url=try await audio.referenceFile(c,v)
                let clip=try await WaveClip.read(url,range:range)
                try Task.checkCancellation()
                deck.play([(1,clip)])
            } catch {if !Task.isCancelled {message=error.localizedDescription}}
        }
    }
}
