import SwiftUI

enum ListeningStop:String,CaseIterable {
    case verse="Fin du verset",page="Fin de la page",chapter="Fin de la sourate",book="Ne pas s’arrêter"

    func end(_ c:Int,_ v:Int,in nav:QuranNavigation)->Int {
        let key=c*1000+v
        switch self {
        case .verse:return key
        case .chapter:return c*1000+(nav.chapter(c)?.verseCount ?? v)
        case .page:
            if let next=nav.pageStarts.first(where:{$0.chapter*1000+$0.verse>key}) {
                if next.verse>1 {return next.chapter*1000+next.verse-1}
                let previous=next.chapter-1
                return max(key,previous*1000+(nav.chapter(previous)?.verseCount ?? 0))
            }
            fallthrough
        case .book:return 114000+(nav.chapter(114)?.verseCount ?? 6)
        }
    }
}

@MainActor struct ReadingAudioBar:View {
    @State private var audio=AudioPlayer.shared
    @State private var options=false
    var body:some View {
        HStack(spacing:0) {
            if let t=audio.current {
                Button {audio.playing ? audio.pause() : audio.play()} label:{
                    Image(systemName:audio.playing ? "pause.fill" : "play.fill")
                        .font(.system(size:12)).foregroundStyle(.white)
                        .frame(width:32,height:32).background(Palette.brand,in:Circle()).frame(width:44,height:44)
                }.accessibilityLabel(audio.playing ? "Pause" : "Lecture").disabled(audio.downloading)
                HStack(spacing:0) {
                    VStack(alignment:.leading,spacing:2) {
                        Text(t.reciter).font(.system(size:14,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                        Text("Verset \(t.verse) · "+String(format:"%02d:%02d",Int(audio.progress)/60,Int(audio.progress)%60))
                            .font(.system(size:11)).monospacedDigit().foregroundStyle(.secondary)
                    }.padding(.leading,8).frame(maxWidth:.infinity,alignment:.leading)
                    Button {
                        guard let nav=try? QuranNavigation.bundled(),let chapter=nav.chapter(t.chapter) else {return}
                        let more=t.verse<chapter.verseCount
                        Task {await audio.listen(more ? t.chapter : t.chapter+1,more ? t.verse+1 : 1)}
                    } label:{Image(systemName:"forward.end").frame(width:42,height:44)}
                    .accessibilityLabel("Verset suivant").disabled(audio.downloading || (t.chapter==114 && t.verse==6))
                    Button {options=true} label:{Image(systemName:"ellipsis").frame(width:42,height:44)}
                        .accessibilityLabel("Options d’écoute").accessibilityIdentifier("reader-audio-options")
                }.overlay(alignment:.top) {
                    ProgressView(value:min(audio.progress,max(1,audio.duration)),total:max(1,audio.duration))
                        .tint(Palette.burgundy).scaleEffect(x:1,y:0.52).padding(.leading,8)
                }
            } else {
                ProgressView().padding(.horizontal,10)
                Text(audio.reciter.name).font(.subheadline)
                Spacer()
            }
            Button {audio.close()} label:{Image(systemName:"xmark").frame(width:42,height:44)}
                .accessibilityLabel("Fermer le lecteur audio").accessibilityIdentifier("close-reciter")
        }.font(.system(size:17)).buttonStyle(.plain).padding(.horizontal,8)
        .frame(height:62).background(Palette.ivory).sheet(isPresented:$options) {
            ListeningOptions(audio:audio)
                .presentationDetents([.height(275),.medium,.large])
                .presentationDragIndicator(.visible).presentationBackground(Palette.ivory)
        }
    }
}

@MainActor private struct ListeningOptions:View {
    @Bindable var audio:AudioPlayer
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        VStack(spacing:0) {
            Text("Options d’écoute").font(.system(size:20,weight:.bold,design:.serif))
                .frame(maxWidth:.infinity).frame(height:50)
                .overlay(alignment:.trailing) {
                    Button {dismiss()} label:{Image(systemName:"xmark").frame(width:44,height:44)}.accessibilityLabel("Fermer")
                }
            ScrollView {
                VStack(spacing:0) {
                    row("Récitateur","person",audio.reciter.name) {
                        ForEach(Reciter.all) {q in Button(q.name) {audio.select(q)}}
                    }
                    row("Vitesse","speedometer",speed(audio.rate)) {
                        ForEach([Float(0.5),0.75,1,1.25,1.5,1.75,2],id:\.self) {v in Button(speed(v)) {audio.setRate(v)}}
                    }
                    row("Répétition","repeat",audio.loop ? "En boucle" : audio.repeatCount==1 ? "Aucune" : "\(audio.repeatCount) fois") {
                        Button("Aucune") {audio.loop=false;audio.repeatCount=1}
                        ForEach(2...20,id:\.self) {n in Button("\(n) fois") {audio.loop=false;audio.repeatCount=n}}
                        Button("En boucle") {audio.loop=true}
                    }
                    row("Arrêt","power",audio.stopRule.rawValue) {
                        ForEach(ListeningStop.allCases,id:\.self) {rule in Button(rule.rawValue) {audio.updateStop(rule)}}
                    }
                }
            }
        }.padding(.horizontal,20).padding(.top,12).tint(Palette.burgundy)
    }
    private func speed(_ value:Float)->String {value.formatted()+"×"}
    private func row<Content:View>(_ title:String,_ symbol:String,_ value:String,@ViewBuilder choices:()->Content)->some View {
        VStack(spacing:0) {
            Menu(content:choices) {
                HStack(spacing:10) {
                    Image(systemName:symbol).foregroundStyle(Palette.burgundy).frame(width:24)
                    Text(title).font(.system(size:16))
                    Spacer(minLength:4)
                    Text(value).font(.system(size:14)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
                    Image(systemName:"chevron.right").font(.system(size:13,weight:.semibold))
                }.foregroundStyle(Color.primary).frame(minHeight:49).contentShape(Rectangle())
            }
            Divider()
        }
    }
}
