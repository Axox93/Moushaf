import SwiftUI

struct ChildGame:View {
    @Binding var child:ChildProfile
    let kind:Int
    var chapter:Int?=nil
    @State private var sound=KidSound()
    @State private var prompt=""
    @State private var clue=""
    @State private var choices=[String]()
    @State private var answers=[String]()
    @State private var used=Set<Int>()
    @State private var first:Int?
    @State private var message=""
    @State private var c=1
    @State private var v=1
    @State private var round=""
    @State private var finished=false
    private let letters=Array("ابتثجحخدذرزسشصضطظعغفقكلمنهوي").map{String($0)}
    private func verse(_ i:Int)->String {ArabicExcerpt.words("\(c):\(i)").map{$0.1}.joined(separator:" ")}
    private func read(){
        if kind==2 {sound.play(c,v)}
        else if kind==4,let a=answers.first {sound.say(a,arabic:true)}
        else {sound.say(kind==6 ? clue+". "+prompt:prompt)}
    }
    private func next(){
        sound.stop();finished=false;used=[];first=nil;message="";clue="";choices=[];answers=[]
        c=chapter ?? child.chapters.randomElement() ?? child.mission
        let n=ChildProfile.catalog.first{$0.id==c}?.verseCount ?? 0
        guard n>=3 else {prompt="Sourate indisponible";return}
        let k=child.level==0 ? 2:3
        v=Int.random(in:1...max(1,n-k+1))
        let words=ArabicExcerpt.words("\(c):\(v)")
        guard !words.isEmpty else {prompt="Texte indisponible";return}
        switch kind {
        case 0:
            prompt="Quel mot manque ?"
            let i=Int.random(in:words.indices)
            clue=words.indices.map{$0==i ? " … ":words[$0].1}.joined(separator:" ")
            let a=words[i].1
            answers=[a]
            let pool=Set((1...min(5,n)).flatMap{j in ArabicExcerpt.words("\(c):\(j)").map{$0.1}}).subtracting([a])
            choices=([a]+Array(pool.shuffled().prefix(k))).shuffled()
        case 1:
            prompt="Touche les versets dans l’ordre"
            answers=(v..<(v+k)).map{verse($0)}
            choices=answers.shuffled()
        case 2:
            prompt="Quelle sourate entends-tu ?"
            let others=ChildProfile.catalog.filter{$0.id != c}.shuffled().prefix(k).map{$0.name}
            let a=ChildProfile.catalog.first{$0.id==c}?.name ?? ChapterNames.name(c)
            answers=[a];choices=([a]+others).shuffled()
        case 3:
            prompt="Choisis le verset suivant"
            clue=verse(v);answers=[verse(v+1)]
            choices=Array(Set([verse(v+1),verse(v==1 ? n:v-1),verse(v+2<=n ? v+2:1)])).shuffled()
        case 4:
            prompt="Quelle lettre entends-tu ?"
            choices=Array(letters.shuffled().prefix(k+1));answers=[choices[0]];choices.shuffle()
        case 5:
            prompt="Retrouve les paires de lettres"
            let cards=Array(letters.shuffled().prefix(k+1));choices=(cards+cards).shuffled()
        default:
            prompt="Quel est le sens du premier verset ?"
            v=1
            let a=FrenchTranslation.verse("\(c):1") ?? ""
            let b=FrenchTranslation.verse("\(c):2") ?? ""
            guard !a.isEmpty,!b.isEmpty else {prompt="Traduction indisponible";return}
            clue="Dans \(ChapterNames.name(c)), le premier verset signifie, selon la traduction de Hamidullah : \(a)"
            switch c {
            case 112:
                clue="Cette sourate nous apprend qu’Allah est unique et que personne ne Lui est égal. (112, versets 1 et 4)"
                prompt="Que nous apprend Al-Ikhlas ?"
                answers=["Allah est unique"];choices=answers+["Elle raconte un voyage"]
            case 113:
                clue="Dans Al-Falaq, nous demandons au Seigneur de l’aube de nous protéger du mal, notamment de l’envie. (113, versets 1 et 5)"
                prompt="Que demandons-nous dans Al-Falaq ?"
                answers=["La protection"];choices=answers+["Un trésor"]
            case 114:
                clue="Dans An-Nas, nous demandons au Seigneur des hommes de nous protéger des mauvais conseils. (114, versets 1 à 5)"
                prompt="Auprès de qui cherchons-nous protection ?"
                answers=["Du Seigneur des hommes"];choices=answers+["D’un roi de la terre"]
            default:
                answers=[a];choices=[a,b]
            }
            choices.shuffle()
        }
        round="game-\(kind)-\(c)-\(v)-"+(answers.first ?? choices.first ?? "")
        if child.spoken || kind==2 || kind==4 {read()}
    }
    private func pick(_ i:Int){
        guard !finished,!used.contains(i) else{return}
        if kind==5 {
            guard let j=first else{first=i;return}
            first=nil
            guard i != j,choices[i]==choices[j] else {message="Essaie encore";return}
            used.insert(i);used.insert(j)
            if used.count<choices.count {message="Une paire !";return}
        }else{
            guard choices[i]==answers.first else {message="Essaie encore";return}
            used.insert(i);answers.removeFirst()
            if !answers.isEmpty {message="Continue !";return}
        }
        finished=true;message="Bravo !";child.prizes.insert(round);sound.stop()
    }
    var body:some View {
        ScrollView{
            VStack(spacing:16){
                ChildBanner(child:child)
                Text(prompt).font(.title3.bold())
                Button("Réécouter",systemImage:"speaker.wave.2"){read()}
                if !clue.isEmpty {Text(clue).font(kind==6 ? .body:.title2)}
                LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:kind==5 ? 2:1)){
                    ForEach(choices.indices,id:\.self){i in
                        Button{pick(i)} label:{Text(choices[i]).font(kind==6 ? .body:.title2).frame(maxWidth:.infinity,minHeight:50)}
                            .buttonStyle(.bordered).tint(first==i ? .orange:.indigo).disabled(used.contains(i) || finished)
                    }
                }
                Text(message).font(.headline)
                Button(finished ? "Encore !":"Passer"){next()}.buttonStyle(.borderedProminent)
            }.padding()
        }.navigationTitle(kind==6 ? "Je comprends":ChildProfile.gamesList[kind]).onAppear{next()}.onDisappear{sound.stop()}
    }
}
