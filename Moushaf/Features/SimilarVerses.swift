import SwiftUI
import UniformTypeIdentifiers

struct QULPhrases:Sendable {
    private struct Entry:Decodable {
        let ayah:[String:[[Int]]]
    }
    private var groups=[String:[String]]()
    private var lookup=[String:[String]]()
    var count:Int {groups.count}
    init(){}
    init(data:Data)throws {
        guard data.count<=16_000_000 else {throw CocoaError(.fileReadTooLarge)}
        let nav=try QuranNavigation.bundled()
        let items=try JSONDecoder().decode([String:Entry].self,from:data)
        for (id,item) in items {
            let refs=item.ayah.compactMap{key,ranges -> String? in
                let nums=key.split(separator:":").compactMap{Int($0)}
                guard nums.count==2,key=="\(nums[0]):\(nums[1])",
                      let chapter=nav.chapter(nums[0]),nums[1]>0,nums[1]<=chapter.verseCount,
                      ranges.contains(where:{$0.count==2 && $0[0]>0 && $0[1]>=$0[0]}) else {return nil}
                return key
            }
            guard refs.count>1 else {continue}
            groups[id]=refs
            for key in refs {lookup[key,default:[]].append(id)}
        }
        guard count>0 else {throw CocoaError(.fileReadCorruptFile)}
    }
    func related(_ key:String)->[String] {
        let matches=(lookup[key] ?? []).flatMap{groups[$0] ?? []}
        return Set(matches).subtracting([key]).sorted{$0.localizedStandardCompare($1) == .orderedAscending}
    }
    static var local:URL {URL.applicationSupportDirectory.appendingPathComponent("qul-phrases.json")}
    static func load()->QULPhrases {
        for url in [local,Bundle.main.url(forResource:"phrases",withExtension:"json",subdirectory:"Library")].compactMap({$0}) {
            if let parsed=try? QULPhrases(data:Data(contentsOf:url)),parsed.count>=814 {return parsed}
        }
        return QULPhrases()
    }
}

enum SimilarIndex {
    // Références contrôlées dans voice-word-map.json (voir MOUTACHABIHAT.md).
    static let words:[String:String]={
        var all=VerifiedVoiceWords.words
        if let url=Bundle.main.url(forResource:"comparison-words",withExtension:"json",subdirectory:"Library"),
           let data=try? Data(contentsOf:url),let extra=try? JSONDecoder().decode([String:String].self,from:data){
            all.merge(extra){original,_ in original}
        }
        return all
    }()
    static func tokens(_ ref:String)->[(String,String)]{
        var row=[(String,String)]()
        while let value=words[ref+":\(row.count+1)"] {
            row.append((ref+":\(row.count+1)",value))
        }
        return row
    }
    static let pairs=["2:35|7:19","2:48|2:123","2:58|7:161","2:136|3:84","6:151|17:31"]
    static func match(_ ref:String)->String? {
        for key in pairs {
            let parts=key.components(separatedBy:"|")
            if parts.contains(ref) {return parts.first{$0 != ref}}
        }
        return nil
    }
    static func normalize(_ s:String)->String {
        String(s.unicodeScalars.filter{(0x621...0x64A).contains($0.value) || $0.value==0x671}.map{ "أإآٱ".unicodeScalars.contains($0) ? "ا":String($0)}.joined())
    }
    static func differences(_ a:[String],_ b:[String])->Set<Int>{
        let rhs=b.map(normalize)
        let lhs=a.map(normalize)
        let diff=lhs.difference(from:rhs)
        return Set(diff.insertions.compactMap{if case let .insert(i,_,_)=$0 {return i};return nil})
    }
    static let index:[String:[String]]={
        var result=[String:[String]]()
        for (k,_) in SimilarIndex.words {
            let ref=k.split(separator:":").prefix(2).joined(separator:":")
            guard k==ref+":1" else {continue}
            var i=1
            while let token=SimilarIndex.words[ref+":\(i)"] {
                result[ref,default:[]].append(normalize(token));i+=1
            }
        }
        return result
    }()
    static func suggestions(_ ref:String,_ query:String)->[String]{
        let keys=Set(index[ref] ?? [])
        let q=normalize(query)
        var scores=[(String,Double)]()
        for (key,tokens) in index where key != ref {
            if key==match(ref) {continue}
            if !query.isEmpty && !key.hasPrefix(query) && (q.isEmpty || !tokens.joined().contains(q)) {continue}
            let words=Set(tokens)
            let score=Double(keys.intersection(words).count)/Double(max(1,keys.union(words).count))
            if score>0 || !query.isEmpty {scores.append((key,score))}
        }
        return scores.sorted{$0.1==$1.1 ? $0.0<$1.0:$0.1>$1.1}.prefix(15).map{$0.0}
    }
}
private struct VerseInk:UIViewRepresentable {
    let page:QuranPage
    let selected:Set<String>
    @Environment(\.colorScheme) var scheme
    func makeUIView(context:Context)->MushafCanvas {MushafCanvas(frame:.zero)}
    func updateUIView(_ canvas:MushafCanvas,context:Context){
        canvas.backgroundColor = .clear
        canvas.dark=scheme == .dark
        canvas.page=page
        canvas.vectors=try? FontStore.shared.vectors(page.id)
        canvas.annotations=Dictionary(uniqueKeysWithValues:selected.map{($0,WordHighlight(category:1,opacity:0.3))})
        canvas.setNeedsDisplay()
    }
}
private struct PairText:View {
    let ref:String
    let other:String
    let page:Int
    @State private var excerpt:QuranPage?
    var body:some View {
        let a=SimilarIndex.tokens(ref)
        let delta=SimilarIndex.differences(a.map{$0.1},SimilarIndex.tokens(other).map{$0.1})
        let ids=Set(delta.map{a[$0].0})
        Group {
            if let excerpt {VerseInk(page:excerpt,selected:ids).frame(height:CGFloat(excerpt.lines.count)*49).id(ref)}
            else {ArabicExcerpt(reference:ref,selected:ids)}
        }.task(id:ref){
            excerpt=nil
            guard let p=try? await CorpusRepository.shared.page(page),!Task.isCancelled else {return}
            var lines=[QuranLine]()
            for l in p.lines {
                let w=l.words.filter{$0.verseKey==ref}
                if !w.isEmpty {lines.append(.init(number:lines.count+1,kind:l.kind,centered:true,chapter:l.chapter,words:w))}
            }
            if !lines.isEmpty {excerpt=QuranPage(id:page,lines:lines)}
        }
    }
}
struct SimilarVerses:View {
    let initial:String
    let open:(Int,String?)->Void
    @State private var store=LearningProgramStore.shared
    @State private var tab=0
    @State private var first=""
    @State private var second=""
    @State private var query=""
    @State private var qul=QULPhrases()
    @State private var importing=false
    @State private var preferred=[String]()
    @State private var reverse=false
    @State private var rounds=1
    @State private var results=[String]()
    @State private var deck=ClipDeck()
    @State private var job:Task<Void,Never>?
    @State private var message=""
    @State private var answer=""
    @State private var practice=false
    @State private var show=false
    @AppStorage("similarStars") private var stars=""
    private var pair:String {[first,second].sorted().joined(separator:"|")}
    private var favorites:[String]{stars.split(separator:",").map(String.init)}
    private var counts:[String:Int]{
        var c=[String:Int]()
        for r in store.voiceReports {if let o=r.other {c[[r.alert.location.reference,o].sorted().joined(separator:"|"),default:0]+=1}}
        return c
    }
    var body:some View {
        ScrollView {
            VStack(spacing:14){
                Picker("Mode",selection:$tab){Text("Comparer").tag(0);Text("Mes confusions").tag(1);Text("Exercices").tag(2)}.pickerStyle(.segmented)
                if tab==0 {
                    TextField("Texte arabe ou 2:58",text:$query).textFieldStyle(.roundedBorder)
                    if !preferred.isEmpty {
                        DisclosureGroup("Priorité à mes acquis"){
                            ForEach(preferred,id:\.self){key in pick(key)}
                        }
                    }
                    qulPanel
                    DisclosureGroup("Paires vérifiées dans le texte local"){
                        ForEach(SimilarIndex.pairs,id:\.self){key in pick(key)}
                    }
                    DisclosureGroup("Suggestions automatiques"){
                        ForEach(results,id:\.self){r in
                            Button {second=r;stop()} label:{Text(r+" · "+SimilarIndex.tokens(r).prefix(4).map{$0.1}.joined(separator:" ")).padding(5)}
                        }
                    }
                    if !favorites.isEmpty {DisclosureGroup("Favoris"){ForEach(favorites,id:\.self){key in pick(key)}}}
                    if !second.isEmpty {
                        Text(qul.related(first).contains(second) ? "Mutashabihat · QUL":SimilarIndex.match(first)==second ? "Paire vérifiée dans le texte local":counts[pair] != nil ? "Confusion personnelle":"Suggestion automatique").font(.caption.bold())
                        card(first,second)
                        card(second,first)
                        HStack {
                            Button("Écoute alternée",systemImage:"play"){listen(reverse ? [second,first]:[first,second])}
                            Button("Arrêter"){stop()}
                            Button(favorites.contains(pair) ? "Retirer":"Favori",systemImage:"star"){
                                stars=(favorites.contains(pair) ? favorites.filter{$0 != pair}:favorites+[pair]).joined(separator:",")
                            }
                        }.font(.caption.bold())
                        PairMemo(key:"pairMemo."+store.archive.profileID.uuidString+"."+pair).id(pair)
                        Toggle("Commencer par le second passage",isOn:$reverse)
                        Stepper("Tours · \(rounds)",value:$rounds,in:1...10)
                        Toggle("Répéter",isOn:Binding(get:{deck.loop},set:{deck.loop=$0}))
                        Button("Ajouter à réviser"){do {try store.addRevision([first,second]);message="Ajouté au programme du jour"} catch {message=error.localizedDescription}}
                    }
                    Text("QUL · Tarteel et contributeurs · CC BY 4.0. Les suggestions automatiques utilisent le vocabulaire commun.").font(.caption).foregroundStyle(.secondary)
                } else if tab==1 {
                    if counts.isEmpty {Text("Aucune confusion confirmée.")}
                    ForEach(counts.keys.sorted(by:{(counts[$0] ?? 0) > (counts[$1] ?? 0)}),id:\.self){key in HStack {pick(key);Spacer();Text("\(counts[key] ?? 0) fois")}.studyCard()}
                } else {exercises}
                Text(message).font(.caption)
            }.padding()
        }.background(Palette.ivory).navigationTitle("Versets similaires").navigationBarTitleDisplayMode(.inline)
        .onAppear{if first.isEmpty {first=initial}}
        .fileImporter(isPresented:$importing,allowedContentTypes:[.json]){result in
            guard case .success(let url)=result else {return}
            Task {
                do {
                    let parsed=try await Task.detached{
                        let granted=url.startAccessingSecurityScopedResource()
                        defer {if granted {url.stopAccessingSecurityScopedResource()}}
                        let data=try Data(contentsOf:url,options:.mappedIfSafe)
                        let parsed=try QULPhrases(data:data)
                        guard parsed.count>=814 else {throw CocoaError(.fileReadCorruptFile)}
                        try FileManager.default.createDirectory(at:URL.applicationSupportDirectory,withIntermediateDirectories:true)
                        try data.write(to:QULPhrases.local,options:.atomic)
                        return parsed
                    }.value
                    qul=parsed
                    if let match=parsed.related(first).first {second=match}
                    message="\(parsed.count) groupes QUL chargés"
                } catch {message="Import impossible. Choisis le fichier phrases.json extrait de QUL."}
            }
        }
        .task(id:first+"|"+query){
            let a=first,q=query
            guard !a.isEmpty else {return}
            try? await Task.sleep(for:.milliseconds(180))
            guard !Task.isCancelled else {return}
            let library=qul.count>0 ? qul : await Task.detached{QULPhrases.load()}.value
            guard !Task.isCancelled else {return}
            qul=library
            await store.prepare()
            guard !Task.isCancelled else{return}
            let known=store.learned
            let today=store.currentDayPlan
            let study=Set(today?.learning ?? [])
            let review=Set((today?.recent ?? [])+(today?.acquired ?? []))
            let verses=Dictionary(grouping:store.words,by:\.verseRef)
            var scores=[String:Int]()
            for (ref,words) in verses {
                if words.contains(where:{study.contains($0.id)}) {scores[ref]=300}
                else if words.contains(where:{review.contains($0.id)}) {scores[ref]=200}
                else if words.allSatisfy({known.contains($0.id)}) {scores[ref]=100}
            }
            let history=counts
            var ranking=[String:Int]()
            for (ref,score) in scores {
                for other in library.related(ref) where scores[other] != nil && ref != other {
                    let key=[ref,other].sorted().joined(separator:"|")
                    ranking[key]=max(score,scores[other] ?? 0)+1000*min(99,history[key] ?? 0)
                }
            }
            let ranked=ranking.sorted { lhs,rhs in
                if lhs.value==rhs.value {return lhs.key<rhs.key}
                return lhs.value>rhs.value
            }
            preferred=ranked.prefix(15).map{$0.key}
            let list=await Task.detached{SimilarIndex.suggestions(a,q)}.value
            if !Task.isCancelled {results=list;if second.isEmpty {let options=library.related(a)
                let best=options.max{(scores[$0] ?? 0)<(scores[$1] ?? 0)}
                second=best ?? SimilarIndex.match(a) ?? list.first ?? ""}}
        }.onChange(of:tab){stop()}.onChange(of:first){show=false;answer=""}.onDisappear{stop()}
    }
    private var qulPanel:some View {
        let refs=qul.related(first)
        return DisclosureGroup("QUL · \(refs.count) versets liés"){
            Text("\(qul.count) groupes · Mutashabihat ul Quran").font(.caption)
            ForEach(refs,id:\.self){r in
                Button {stop();second=r} label:{Text(r+" · "+SimilarIndex.tokens(r).prefix(4).map{$0.1}.joined(separator:" ")).padding(5)}
            }
            Button("Importer phrases.json"){importing=true}
        }
    }
    private func pick(_ key:String)->some View {
        Button(key.replacingOccurrences(of:"|",with:" ↔ ")){stop();let p=key.components(separatedBy:"|");if p.count==2 {first=p[0];second=p[1];tab=0}}
    }
    @ViewBuilder private func card(_ ref:String,_ other:String)->some View {
        if let w=store.words.first(where:{$0.verseRef==ref}) {
            VStack {
                HStack {Button("\(ChapterNames.name(w.chapter)) · \(ref) · p. \(w.page)"){open(w.page,ref)};Spacer();Button("Écouter",systemImage:"play.circle"){listen([ref])}.labelStyle(.iconOnly)}.font(.subheadline.bold())
                PairText(ref:ref,other:other,page:w.page)
            }.studyCard()
        }
    }
    private var exercises:some View {
        let words=SimilarIndex.tokens(first).map{$0.1}
        let n=words.count/2
        let scope=store.words.filter{$0.verseRef==first}
        return VStack(spacing:16){
            Text("Continue le verset · "+first)
            ArabicWordFlow(spacing:4){ForEach(Array(VerseCorpus.words(first).prefix(n)),id:\.id){w in TajwidWord(id:w.id)}}
            Button("Vérifier la suite"){show.toggle()}
            if show {ArabicWordFlow(spacing:4){ForEach(Array(VerseCorpus.words(first).dropFirst(n)),id:\.id){w in TajwidWord(id:w.id)}}}
            if words.indices.contains(n){
                TextField("Retrouver le mot suivant",text:$answer).textFieldStyle(.roundedBorder)
                if !answer.isEmpty {Text(SimilarIndex.normalize(answer)==SimilarIndex.normalize(words[n]) ? "Correct":"Réessaie")}
            }
            Button("Réciter la suite au micro"){practice=true}.buttonStyle(StudyPrimaryButton()).disabled(scope.isEmpty)
        }.studyCard().fullScreenCover(isPresented:$practice){VersePracticeSession(words:Array(scope.dropFirst(n)),title:first)}
    }
    private func stop(){job?.cancel();deck.stop()}
    private func listen(_ refs:[String]){
        stop()
        job=Task {
            do {
                var clips=[(Int,WaveClip)]()
                for r in refs {
                    let p=r.split(separator:":").compactMap{Int($0)}
                    guard p.count==2 else {return}
                    let url=try await AudioPlayer.shared.referenceFile(p[0],p[1])
                    clips.append((clips.count+1,try await WaveClip.read(url)))
                }
                try Task.checkCancellation()
                deck.play(refs.count==2 ? Array(repeating:clips,count:rounds).flatMap{$0}:clips)
            } catch {if !Task.isCancelled {message=error.localizedDescription}}
        }
    }
}

private struct PairMemo:View {
    @AppStorage var memo:String
    init(key:String){_memo=AppStorage(wrappedValue:"",key)}
    var body:some View {TextField("Mon repère",text:$memo,axis:.vertical).textFieldStyle(.roundedBorder)}
}
