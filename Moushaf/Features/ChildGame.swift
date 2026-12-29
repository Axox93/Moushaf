import SwiftUI

struct ChildGame:View {
    @Binding var child:ChildProfile
    let kind:Int
    var chapter:Int?=nil
    @State private var sound=KidSound()
    @State private var prompt=""
    @State private var c=1
    @State private var v=1
    @State private var choices=[String]()
    @State private var answer=""
    @State private var selected:String?
    @State private var ordered=[String]()
    @State private var heard=Set<String>()
    @State private var message=""
    @State private var attempts=0
    @State private var finished=false
    @State private var showHint=false
    @State private var round=""
    private var letters:Bool {kind==4 || kind==5}
    private var ref:String {"\(c):\(v)"}
    private let sounds=["ألف","باء","تاء","ثاء","جيم","حاء","خاء","دال","ذال","راء","زاي","سين","شين","صاد","ضاد","طاء","ظاء","عين","غين","فاء","قاف","كاف","لام","ميم","نون","هاء","واو","ياء"]
    private let alphabet=Array("ابتثجحخدذرزسشصضطظعغفقكلمنهوي")
    private func sample(_ key:String,complete:Bool=false){
        sound.stop()
        if letters,let i=Int(key),sounds.indices.contains(i){
            sound.say(sounds[i],arabic:true)
            if complete {heard.insert(key)}
        }else{
            let p=key.split(separator:":").compactMap{Int($0)}
            guard p.count>=2 else{return}
            sound.play(p[0],p[1],word:p.count==3 ? p[2]:nil){if complete {heard.insert(key)}}
        }
    }
    private func model(){
        if kind==6 {sound.say(child.explanation(c))}
        else if letters || kind==2 {sample(answer)}
        else {sample(ref,complete:kind==1)}
    }
    private func next(){
        sound.stop();answersReset()
        if letters {
            choices=sounds.indices.shuffled().prefix(2).map{String($0)}
            answer=choices[0];prompt=kind==5 ? "Retrouve le même son":"Quelle lettre entends-tu ?"
        }else if kind==6 {
            guard let chapter,child.approved?.contains(chapter)==true else{return}
            c=chapter;v=1;prompt="Quel est le nom de cette sourate ?"
            answer=ChapterNames.name(c)
            choices=[answer,ChapterNames.name(c==1 ? 2:1)]
        }else{
            let chapters=child.chapters.filter{child.knownVerses($0)>=(kind==1 ? 2:kind==3 ? 3:1)}.shuffled()
            guard let first=chapters.first else{return}
            c=first
            let count=child.knownVerses(c)
            let length=kind==1 ? min(count,child.skill==2 ? 3:2):kind==3 ? 2:1
            v=Int.random(in:1...max(1,count-length+1))
            switch kind{
            case 0:
                prompt=child.skill==0 ? "Quel son as-tu entendu ?":"Quel mot manque ?"
                for i in ([v]+Array(1...count)){
                    let timed=Set(AudioPlayer.shared.reciter.timings(chapter:c,verse:i).filter{$0.count==3 && $0[2]>$0[1]}.map{$0[0]})
                    let pool=VerseCorpus.words("\(c):\(i)").filter{timed.contains($0.position)}.shuffled()
                    if let a=pool.first,let b=pool.first(where:{VerseCorpus.label($0) != VerseCorpus.label(a)}) {
                        v=i;answer=a.id;choices=[a.id,b.id];break
                    }
                }
            case 1:
                prompt="Écoute chaque verset et remets-les dans l’ordre."
                ordered=(v..<(v+length)).map{"\(c):\($0)"}
                choices=ordered;answer=ordered[0]
            case 2:
                guard chapters.count>1 else{return}
                prompt="Sourate mystère"
                answer=ref;choices=[ref,"\(chapters[1]):1"]
            default:
                prompt="Quelle est la suite ?"
                answer="\(c):\(v+1)"
                let pool=(1...count).filter{$0 != v && $0 != v+1}
                if let other=pool.randomElement(){choices=[answer,"\(c):\(other)"]}
            }
            guard !VerseCorpus.words(ref).isEmpty else{choices=[];return}
            if kind==1 || kind==3 || kind==2 {
                let values=choices.map{key in VerseCorpus.words(key).map{VerseCorpus.label($0).replacingOccurrences(of:"ـ",with:"")}.joined(separator:" ")}
                if values.contains("") || Set(values).count != values.count {choices=[];return}
            }
        }
        choices.shuffle()
        round="game-\(kind)-\(answer)"
        if child.guidance==0 {sound.instruction(prompt,for:child,automatic:true)}
    }
    private func answersReset(){
        choices=[];ordered=[];heard=[];finished=false;selected=nil;attempts=0;message="";showHint=false
    }
    private func check(){
        guard let selected,!finished else{return}
        if selected != answer {
            attempts+=1;message="Réécoute et essaie encore.";model();return
        }
        if kind==1 {
            ordered.removeFirst();choices.removeAll{$0==selected};self.selected=nil
            if let a=ordered.first {answer=a;message="Continue !";return}
        }
        sound.stop();finished=true;message="Tu as trouvé !"
        if child.prizes.insert(round).inserted {child.drops=(child.drops ?? 0)+1}
        sound.instruction(message,for:child,automatic:true)
    }
    @ViewBuilder private func card(_ key:String,_ n:Int)->some View {
        Button{
            selected=key
            if kind != 6 {sample(key,complete:true)}
        }label:{
            VStack{
                if kind==6 {Text(key)}
                else if kind==4,let i=Int(key){Text(String(alphabet[i])).font(.largeTitle)}
                else if kind==2,let a=Int(key.split(separator:":")[0]){Text(ChapterNames.name(a))}
                else if kind==1 {ArabicExcerpt(reference:key,selected:[],size:27)}
                else if kind==0 && child.skill>0 {TajwidWord(id:key,size:33)}
                if kind != 6 {Label("\(n+1)",systemImage:"speaker.wave.2.fill").font(.title2)}
            }.frame(maxWidth:.infinity,minHeight:84).padding(6).background(n%2==0 ? Color.mint.opacity(0.17):Color.purple.opacity(0.13),in:RoundedRectangle(cornerRadius:20))
                .overlay(RoundedRectangle(cornerRadius:20).stroke(selected==key ? Color.pink:Color.clear,lineWidth:3))
        }.buttonStyle(.plain).accessibilityLabel("Choix \(n+1)")
    }
    var body:some View {
        ScrollView{
            VStack(spacing:16){
                ChildBanner(child:child)
                Text(prompt).font(.title3.bold())
                if finished {
                    Text("🌷").font(.system(size:72))
                    Button("Encore !"){next()}.buttonStyle(.borderedProminent).controlSize(.large)
                }else if choices.isEmpty {
                    Text("Extrait indisponible. Essaie un autre passage ou un jeu de sons.")
                    Button("Réessayer"){next()}
                    if !letters {NavigationLink("Sons jumeaux"){ChildGame(child:$child,kind:5)}}
                }else{
                    if kind==6 {Text(child.explanation(c))}
                    if kind==0 && child.skill>0 {ArabicExcerpt(reference:ref,selected:[],hidden:answer)}
                    if kind==3 {ArabicExcerpt(reference:ref,selected:[])}
                    Button{model()}label:{VStack{Image(systemName:"headphones").font(.system(size:58));Text("Écouter")}.frame(maxWidth:.infinity,minHeight:96)}.buttonStyle(.bordered)
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:kind==1 ? 1:2)){
                        ForEach(Array(choices.enumerated()),id:\.element){n,key in card(key,n)}
                    }
                    Button("Je choisis"){check()}.buttonStyle(.borderedProminent).controlSize(.large)
                        .disabled(selected==nil || (kind != 6 && !heard.contains(selected ?? "")) || (kind==1 && !Set(choices).isSubset(of:heard)))
                    Button("💡 Un indice"){if kind==0 {sample(answer)}else{model()}}.frame(minHeight:56)
                    if attempts>=2 {Button("Voir la réponse"){selected=answer;showHint=true;if kind != 6 {sample(answer,complete:true)}}}
                    if showHint {Text("La bonne réponse est entourée de rose.")}
                    Button("Passer"){next()}
                }
                Text(message+sound.message).font(.headline)
            }.padding()
        }.navigationTitle(kind==6 ? "Je comprends":ChildProfile.gamesList[kind])
        .toolbar{if child.guidance != 2 {Button{sound.instruction(prompt,for:child)}label:{Text("🌸").frame(width:56,height:56)}.accessibilityLabel("Consigne")}}
        .onAppear{next()}.onDisappear{sound.stop()}
    }
}
