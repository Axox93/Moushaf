import SwiftUI
import AVFoundation

struct MasteryTimeline:View {
    let results:[LearningResult]
    let errors:[LearningPersonalError]
    var body:some View {
        let ranked=results.filter{$0.unrated != true && !$0.wasDeclared}.prefix(8)
        if let latest=ranked.first {
            VStack(alignment:.leading,spacing:10){
                HStack {
                    Text("Évolution de ma maîtrise").font(.subheadline.bold())
                    Spacer()
                    if ranked.count>1,let older=ranked.dropFirst().first {
                        let grades=LearningGrade.allCases
                        let delta=(grades.firstIndex(of:latest.grade) ?? 0)-(grades.firstIndex(of:older.grade) ?? 0)
                        Label(delta>0 ? "En progression":delta==0 ? "Stable":"À consolider",systemImage:delta>0 ? "arrow.up.right":delta==0 ? "arrow.right":"arrow.down.right").font(.caption2).foregroundStyle(Palette.burgundy)
                    }
                }
                ForEach(Array(ranked)){r in
                    let count=errors.flatMap(\.dates).filter{Calendar.current.isDate($0,inSameDayAs:r.completed)}.count
                    Divider()
                    HStack{
                        Text(r.completed.formatted(.dateTime.day().month(.abbreviated))).foregroundStyle(.secondary)
                        Text(r.grade.masteryTitle).fontWeight(.medium)
                        Spacer()
                        Text(count==1 ? "1 erreur":"\(count) erreurs").foregroundStyle(.secondary)
                    }.font(.caption)
                }
                Text("Erreurs confirmées sur la page par jour").font(.caption2).foregroundStyle(.secondary)
            }.studyCard()
        }
    }
}

struct PageTake:Identifiable {
    struct Fault:Identifiable {
        let id:String
        let word:String
        let label:String
        let slice:VoiceSlice?
        var ref:String {word.split(separator:":").prefix(2).joined(separator:":")}
    }
    let take:RecordedTake
    let words:[LearningWord]
    let faults:[Fault]
    let range:Range<Double>
    let whole:Bool
    var id:String {take.filename}
    var title:String {
        guard let a=words.first,let b=words.last else {return "Récitation"}
        if a.chapter != b.chapter {return "\(ChapterNames.name(a.chapter)) \(a.verse) – \(ChapterNames.name(b.chapter)) \(b.verse)"}
        return ChapterNames.name(a.chapter)+(a.verse==b.verse ? " · Verset \(a.verse)":" · Versets \(a.verse) à \(b.verse)")
    }
    static func bounds(_ take:RecordedTake,ids:Set<String>)->Range<Double>? {
        let marks=(take.alignment ?? []).filter{$0.end.isFinite && $0.end>0 && $0.end<=take.seconds+0.12}
        guard let a=marks.firstIndex(where:{ids.contains($0.word)}),let b=marks.lastIndex(where:{ids.contains($0.word)}),
              marks[a...b].allSatisfy({ids.contains($0.word)}) else {return nil}
        let start=a==0 ? 0:marks[a-1].end
        let end=b==marks.count-1 ? take.seconds:min(take.seconds,marks[b].end)
        return end>start ? start..<end:nil
    }
    static func records(archive:LearningArchive,page:[LearningWord],labels:[UUID:String])->[PageTake]{
        let ids=Set(page.map(\.id))
        guard !ids.isEmpty else {return []}
        let reports=Dictionary(grouping:(archive.doubts ?? []).filter{$0.profile==archive.profileID && $0.annotation != nil && ids.contains($0.alert.location.wordID)},by:\.take)
        let legacy=archive.errors.filter{$0.profileID==archive.profileID && $0.recognitionError != true && ids.contains($0.wordID)}
        var seen=Set<String>(),rows=[PageTake]()
        for practice in archive.recitationPractices ?? [] where practice.profileID==archive.profileID {
            guard let t=practice.recording,t.seconds.isFinite,t.seconds>0,!seen.contains(t.filename),let url=RecitationFiles.url(t.filename) else {continue}
            var found=Set(practice.wordIDs)
            found.formUnion((t.alignment ?? []).map(\.word))
            var faults=[Fault]()
            for report in reports[practice.id] ?? [] {
                let w=report.alert.location.wordID
                let label=report.annotation.flatMap{labels[$0]} ?? report.alert.label
                found.insert(w)
                faults.append(.init(id:report.id,word:w,label:label,slice:t.slice(w)))
            }
            for error in legacy where error.recordingFile==t.filename && !faults.contains(where:{$0.word==error.wordID}) {
                found.insert(error.wordID)
                faults.append(.init(id:error.id.uuidString,word:error.wordID,label:error.category,slice:t.slice(error.wordID)))
            }
            guard !found.isDisjoint(with:ids),FileManager.default.fileExists(atPath:url.path) else {continue}
            seen.insert(t.filename)
            let bounds=Self.bounds(t,ids:ids)
            let range=bounds ?? 0..<t.seconds
            let scope=page.filter{found.contains($0.id)}
            faults.sort{($0.slice?.range.lowerBound ?? .infinity)<($1.slice?.range.lowerBound ?? .infinity)}
            rows.append(.init(take:t,words:scope,faults:faults,range:range,whole:bounds==nil && !found.isSubset(of:ids)))
        }
        return rows.sorted{$0.take.created>$1.take.created}
    }
}
private func elapsed(_ s:Double)->String {String(format:"%02d:%02d",Int(s)/60,Int(s)%60)}

@MainActor @Observable private final class PageAudio {
    var position=0.0
    var playing=false
    var rate:Float=1 {didSet{player?.rate=rate}}
    var error:String?
    var peaks=[CGFloat]()
    private var task:Task<Void,Never>?
    private var player:AVAudioPlayer?
    func stop(){task?.cancel();task=nil;player?.stop();player=nil;playing=false}
    func seek(_ t:Double,_ row:PageTake){
        position=min(max(0,t),max(0,row.range.upperBound-row.range.lowerBound-0.02))
        player?.currentTime=row.range.lowerBound+position
    }
    func toggle(_ row:PageTake){
        if playing {stop();return}
        guard let url=RecitationFiles.url(row.id) else {return}
        stop();playing=true;error=nil
        task=Task {
            AudioPlayer.shared.pause()
            await AudioSessionCoordinator.shared.stopForPlayback()
            guard !Task.isCancelled else {return}
            do {
                let session=AVAudioSession.sharedInstance()
                try session.setCategory(.playback,mode:.spokenAudio)
                try session.setActive(true)
                let p=try AVAudioPlayer(contentsOf:url)
                p.enableRate=true;p.rate=rate;p.currentTime=row.range.lowerBound+position
                player=p
                guard p.play() else {throw CocoaError(.fileReadUnknown)}
                while p.isPlaying && p.currentTime<row.range.upperBound {
                    position=max(0,p.currentTime-row.range.lowerBound)
                    try await Task.sleep(for:.milliseconds(35))
                }
                if !Task.isCancelled {stop();position=0}
            } catch is CancellationError {} catch {self.error="Lecture indisponible";stop()}
        }
    }
    func load(_ row:PageTake)async {
        guard let url=RecitationFiles.url(row.id) else {return}
        let range=row.range
        let samples=await Task.detached(priority:.utility){()->[CGFloat] in
            guard let file=try? AVAudioFile(forReading:url),let buf=AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:2048) else {return []}
            let rate=file.processingFormat.sampleRate
            var values=[CGFloat]()
            for i in 0..<60 {
                let t=range.lowerBound+(range.upperBound-range.lowerBound)*Double(i)/60
                file.framePosition=AVAudioFramePosition(t*rate)
                try? file.read(into:buf,frameCount:2048)
                guard let ch=buf.floatChannelData?[0] else {return []}
                var peak:Float=0
                for n in 0..<Int(buf.frameLength){peak=max(peak,abs(ch[n]))}
                values.append(CGFloat(peak))
            }
            let scale=max(0.001,values.max() ?? 1)
            return values.map{$0/scale}
        }.value
        if !Task.isCancelled {peaks=samples}
    }
}
private struct TimelineWave:View {
    let row:PageTake
    let audio:PageAudio
    let jump:(PageTake.Fault)->Void
    var body:some View {
        let duration=row.range.upperBound-row.range.lowerBound
        GeometryReader {g in
            ZStack(alignment:.leading){
                HStack(spacing:2){
                    ForEach(audio.peaks.indices,id:\.self){i in
                        Capsule().fill(Double(i)/60<audio.position/duration ? Palette.brand:Color.secondary.opacity(0.35)).frame(height:max(2,audio.peaks[i]*g.size.height*0.84))
                    }
                }.frame(maxWidth:.infinity,maxHeight:.infinity).contentShape(Rectangle())
                .onTapGesture {p in audio.seek(duration*p.x/max(1,g.size.width),row)}
                ForEach(row.faults){f in
                    if let s=f.slice {
                        let t=(s.word ?? s.range).lowerBound-row.range.lowerBound
                        Button {jump(f)} label:{Capsule().fill(.red).frame(width:2).frame(width:20).contentShape(Rectangle())}
                            .buttonStyle(.plain).offset(x:max(0,min(1,t/duration))*g.size.width-10).accessibilityLabel("Écouter \(f.ref)")
                    }
                }
            }
        }.task(id:row.id){await audio.load(row)}
    }
}
struct PageRecordings:View {
    let number:Int
    let words:[LearningWord]
    let annotations:[Annotation]
    @State private var store=LearningProgramStore.shared
    @State private var rows=[PageTake]()
    @State private var all=false
    @State private var detail:PageTake?
    @State private var selected:String?
    @State private var deleting:PageTake?
    @State private var error=""
    @State private var active:String?
    @State private var audio=PageAudio()
    private func refresh(){
        let labels=Dictionary(uniqueKeysWithValues:annotations.map{($0.id,$0.note)})
        rows=PageTake.records(archive:store.archive,page:words,labels:labels)
    }
    private func show(_ row:PageTake,_ fault:String?=nil){audio.stop();selected=fault;detail=row}
    var body:some View {
        VStack(alignment:.leading,spacing:10){
            HStack {Text("Mes récitations").font(.headline);Spacer();if rows.count>1 {Button(all ? "Réduire":"Tout voir ›"){all.toggle()}.font(.caption.bold())}}
            if rows.isEmpty {Text("Aucune récitation enregistrée pour cette page.").font(.caption).foregroundStyle(.secondary)}
            ForEach(Array(rows.prefix(all ? rows.count:1))){row in
                VStack(alignment:.leading,spacing:6){
                    HStack {
                        Button {show(row)} label:{VStack(alignment:.leading){
                            Text(row.take.created.formatted(date:.abbreviated,time:.shortened)).font(.subheadline.bold())
                            Text(row.title).font(.caption).foregroundStyle(.secondary)
                        }}.buttonStyle(.plain)
                        Spacer()
                        Menu {Button("Supprimer l’enregistrement",role:.destructive){deleting=row}} label:{Image(systemName:"ellipsis").frame(width:38,height:35)}
                    }
                    if row.whole {Text("Prise entière · plusieurs pages").font(.caption2)}
                    PagePreview(row:row,active:$active,show:{show(row,$0)},audio:audio)
                    Button(row.faults.isEmpty ? "Ouvrir la récitation ›":row.faults.count==1 ? "1 erreur à écouter ›":"\(row.faults.count) erreurs à écouter ›"){show(row)}.font(.caption.bold())
                }.studyCard()
            }
            if !error.isEmpty {Text(error).foregroundStyle(.red)}
        }.task(id:"\(number)-\(store.revision)-\(words.count)"){refresh()}
        .onDisappear{audio.stop()}
        .sheet(item:$detail){row in PageReplay(row:row,page:number,words:words,initial:selected)}
        .alert("Supprimer la prise entière, y compris les autres pages éventuelles ?",isPresented:Binding(get:{deleting != nil},set:{if !$0 {deleting=nil}}),presenting:deleting){r in
            Button("Supprimer",role:.destructive){audio.stop();do {try store.deleteRecording(r.id);refresh()} catch {self.error=error.localizedDescription}}
            Button("Annuler",role:.cancel){}
        } message:{_ in Text("Les statistiques et les erreurs seront conservées.")}
    }
}
private struct PagePreview:View {
    let row:PageTake
    @Binding var active:String?
    let show:(String)->Void
    let audio:PageAudio
    @State private var idle=PageAudio()
    var body:some View {
        HStack {
            Button {
                if active != row.id {audio.stop();audio.position=0;active=row.id}
                audio.toggle(row)
            } label:{Image(systemName:active==row.id && audio.playing ? "pause.fill":"play.fill").foregroundStyle(.white).frame(width:36,height:36).background(Palette.brand,in:Circle())}
            TimelineWave(row:row,audio:active==row.id ? audio:idle,jump:{show($0.id)}).frame(height:38).id(active==row.id)
            Text(elapsed(row.range.upperBound-row.range.lowerBound)).font(.caption.monospacedDigit())
        }
        if active==row.id,let error=audio.error {Text(error).font(.caption)}
    }
}

private struct PageReplay:View {
    let row:PageTake
    let page:Int
    let words:[LearningWord]
    let initial:String?
    @Environment(\.dismiss) private var dismiss
    @State private var audio=PageAudio()
    @State private var deck=ClipDeck()
    @State private var job:Task<Void,Never>?
    @State private var expanded:String?
    @State private var practice=false
    @State private var loading=false
    private var scope:[LearningWord]{
        let refs=Set(row.faults.map(\.ref))
        let targets=refs.isEmpty ? Set(row.words.map{"\($0.chapter):\($0.verse)"}):refs
        return words.filter{targets.contains("\($0.chapter):\($0.verse)")}
    }
    private func stop(){job?.cancel();deck.stop();audio.stop();loading=false}
    private func play(_ faults:[PageTake.Fault],compare:Bool=false){
        stop()
        loading=true
        audio.error=nil
        job=Task {
            AudioPlayer.shared.pause()
            await AudioSessionCoordinator.shared.stopForPlayback()
            do {
                var clips=[(Int,WaveClip)]()
                var seen=Set<Range<Double>>()
                for f in faults {
                    try Task.checkCancellation()
                    guard let s=f.slice,seen.insert(s.range).inserted else {continue}
                    let own=try await WaveClip.read(s.url,range:s.range)
                    clips.append((1,own))
                    if compare {
                        let p=f.ref.split(separator:":").compactMap{Int($0)}
                        guard p.count==2 else {throw CocoaError(.fileReadCorruptFile)}
                        let url=try await AudioPlayer.shared.referenceFile(p[0],p[1])
                        clips.append((2,try await WaveClip.read(url)))
                    }
                }
                try Task.checkCancellation()
                loading=false
                deck.rate=audio.rate
                deck.play(clips)
            } catch {
                if !Task.isCancelled {loading=false;audio.error="Extrait ou référence indisponible."}
            }
        }
    }
    private var controls:some View {
        VStack(spacing:12){
            Text(row.title).font(.headline)
            Text("Page \(page) · \(row.take.created.formatted(date:.abbreviated,time:.shortened))").font(.caption)
            if row.whole {Text("Prise entière · plusieurs pages").font(.caption)}
            TimelineWave(row:row,audio:audio,jump:{f in expanded=f.id;play([f])}).frame(height:65)
            HStack {Text(elapsed(audio.position));Spacer();Text(elapsed(row.range.upperBound-row.range.lowerBound))}.font(.caption.monospacedDigit())
            HStack(spacing:22){
                Button {audio.seek(audio.position-5,row)} label:{Image(systemName:"gobackward.5")}
                Button {job?.cancel();loading=false;deck.stop();audio.toggle(row)} label:{Image(systemName:audio.playing ? "pause.circle.fill":"play.circle.fill").font(.largeTitle)}
                Button {audio.seek(audio.position+5,row)} label:{Image(systemName:"goforward.5")}
                Menu(String(format:"%.2g×",audio.rate)){
                    ForEach([Float(0.5),0.75,1,1.25,1.5,2],id:\.self){r in
                        Button(String(format:"%g×",r)){audio.rate=r;deck.rate=r}
                    }
                }
            }.font(.title3)
            if loading || deck.playing != 0 {
                HStack{
                    if loading {ProgressView()} else {
                        Button(deck.paused ? "Reprendre":"Pause"){deck.togglePause()}
                        Text(deck.playing==1 ? "Mon extrait":"Référence")
                    }
                    Spacer()
                    Button("Arrêter"){stop()}
                }.font(.caption)
            }
            if let error=audio.error ?? deck.error {Text(error).font(.caption).foregroundStyle(.red)}
            if let m=row.take.alignment?.first(where:{$0.end>row.range.lowerBound+audio.position}){
                ArabicExcerpt(reference:m.ref,selected:[m.word])
            }
        }.studyCard()
    }
    private func fault(_ f:PageTake.Fault)->some View {
        VStack(alignment:.leading,spacing:9){
            Button {expanded=expanded==f.id ? nil:f.id} label:{
                HStack{
                    Text(f.ref).bold()
                    Text(f.label)
                    Spacer()
                    if let s=f.slice {Text(elapsed(max(0,(s.word ?? s.range).lowerBound-row.range.lowerBound)))}
                    Image(systemName:expanded==f.id ? "chevron.up":"chevron.down")
                }.font(.subheadline)
            }
            if expanded==f.id {
                ArabicExcerpt(reference:f.ref,selected:[f.word],tint:.red)
                if let s=f.slice {
                    if s.word==nil {Text("Repère au début du verset").foregroundStyle(.secondary)}
                    Button("Réécouter l’extrait",systemImage:"play.fill"){play([f])}
                    Button("Comparer au récitateur",systemImage:"headphones"){play([f],compare:true)}
                } else {Text("Aucun repère audio disponible.")}
            }
        }.font(.caption).studyCard()
    }
    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:12){
                    controls
                    Text("Erreurs de cette récitation (\(row.faults.count))").font(.headline)
                    ForEach(row.faults){f in fault(f)}
                    if row.faults.contains(where:{$0.slice != nil}){
                        Button("Écouter uniquement mes erreurs",systemImage:"headphones"){play(row.faults)}
                        Text("Un extrait par verset avec repère audio.").font(.caption).foregroundStyle(.secondary)
                    }
                }.padding()
            }.background(Palette.ivory)
            .navigationTitle("Ma récitation").navigationBarTitleDisplayMode(.inline)
            .toolbar{Button("Fermer"){stop();dismiss()}}
            .safeAreaInset(edge:.bottom){
                Button {stop();practice=true} label:{Label("Réciter à nouveau",systemImage:"mic").frame(maxWidth:.infinity).padding(7)}.buttonStyle(.borderedProminent).disabled(scope.isEmpty).padding().background(.bar)
            }
            .fullScreenCover(isPresented:$practice){VersePracticeSession(words:scope,title:"Page \(page)")}
            .onAppear{if expanded==nil,let f=row.faults.first(where:{$0.id==initial}){expanded=f.id;play([f])}}
            .onDisappear{stop()}
        }.tint(Palette.brand)
    }
}
