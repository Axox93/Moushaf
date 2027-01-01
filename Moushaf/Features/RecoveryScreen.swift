import SwiftUI

@MainActor struct ReviewRestart:View {
    let store:LearningProgramStore
    @State private var page=1
    @State private var confirm=false
    @State private var message=""
    var body:some View {
        let known=store.learned.subtracting(store.archive.recoveryPlan?.ids ?? [])
        let pages=Set(store.words.filter{known.contains($0.id)}.map(\.page)).sorted()
        if !pages.isEmpty {
            Menu("Redémarrer à partir d’une page") {
                ForEach(pages,id:\.self){p in Button("Page \(p)"){page=p;confirm=true}}
            }.confirmationDialog("Recommencer page \(page) sans effacer l’historique ?",isPresented:$confirm,titleVisibility:.visible) {
                Button("Recommencer le cycle"){do{try store.restartReviews(page:page);message="Cycle relancé page \(page)"}catch{message=error.localizedDescription}}
            }
            if !message.isEmpty {Text(message).font(.caption)}
        }
    }
}

@MainActor struct RecoveryScreen:View {
    let store:LearningProgramStore
    @State private var editing=false
    @State private var target:LearningPassage?
    @State private var message=""
    @State private var selected:LearningPassage?
    @State private var stopping=false
    @State private var expanded=false
    @AppStorage("lastWord") private var last=""
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16){
                if let plan=store.archive.recoveryPlan {
                    let today=plan.schedule(store.words,clock:store.clock)
                    header(plan,today)
                    if !plan.paused {
                        let queue=today.reviews+today.portions
                        let next=queue.first{$0.words.contains{$0.id==last}} ?? queue.first
                        if let next {
                            heading("Prochaine séance")
                            VStack(alignment:.leading,spacing:10) {
                                details(next)
                                HStack{
                                    Button{target=next;selected=next}label:{
                                        Label(next.words.contains{$0.id==last} ? "Reprendre":"Commencer",systemImage:"play.fill")
                                    }.buttonStyle(StudyPrimaryButton())
                                    Button{validate(next)}label:{Image(systemName:"checkmark.circle").font(.title2)}.accessibilityLabel("Valider manuellement")
                                }
                            }.padding().background(Color.orange.opacity(0.09),in:RoundedRectangle(cornerRadius:16))
                        } else {
                            Text(today.all.allSatisfy{$0.words.allSatisfy{plan.restored[$0.id] != nil}} ? "Parcours terminé":"À jour pour aujourd’hui")
                        }
                        list(plan,today,queue)
                        if let focus=selected ?? next ?? today.all.first {timeline(plan,focus)}
                    }
                } else {
                    Text("Retrouve les passages oubliés à ton rythme, indépendamment de tes nouveaux apprentissages.").studyCard()
                    Button("Choisir mes passages"){editing=true}.buttonStyle(StudyPrimaryButton())
                }
                if !message.isEmpty {Text(message).foregroundStyle(.red)}
            }.padding()
        }.background(Palette.ivory).navigationTitle("Réapprentissage").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let plan=store.archive.recoveryPlan {
                Menu{
                    Button(plan.paused ? "Reprendre":"Suspendre"){
                        var updated=plan
                        updated.paused.toggle()
                        do{try store.saveRecovery(updated)}catch{message=error.localizedDescription}
                    }
                    Button("Arrêter",role:.destructive){stopping=true}
                }label:{Image(systemName:"ellipsis.circle")}
            }
        }
        .confirmationDialog("Arrêter le parcours et rétablir les révisions classiques ?",isPresented:$stopping,titleVisibility:.visible){
            Button("Arrêter",role:.destructive){do{try store.stopRecovery();selected=nil}catch{message=error.localizedDescription}}
        }
        .sheet(isPresented:$editing,onDismiss:{selected=nil}){NavigationStack{RecoveryEditor(store:store,plan:store.archive.recoveryPlan ?? RecoveryPlan())}}
        .fullScreenCover(item:$target){passage in
            if let w=passage.words.first {
                NavigationStack {
                    ReaderView(initialPage:w.page,initialReference:passage.words.first(where:{$0.id==last})?.id ?? w.id,studySession:.init(words:passage.words,block:.sabqi,isRecovery:true),recoveryCompletion:{
                        do{try store.validateRecovery(passage)}catch{message=error.localizedDescription}
                        target=nil
                    })
                        .safeAreaInset(edge:.bottom){Button("Retour au réapprentissage"){target=nil}.font(.caption.bold()).padding(8).background(.regularMaterial,in:Capsule())}
                }
            }
        }
    }
    private func validate(_ item:LearningPassage) {
        do{try store.validateRecovery(item);selected=item}catch{message=error.localizedDescription}
    }
    private func heading(_ title:String)->some View {Text(title).font(.system(.title2,design:.serif,weight:.bold)).foregroundStyle(Palette.burgundy)}
    private func header(_ plan:RecoveryPlan,_ day:RecoveryPlan.Today)->some View {
        VStack(alignment:.leading,spacing:10) {
            Button{editing=true}label:{Label(plan.paused ? "En pause":"Mon parcours",systemImage:"pencil").font(.title3.bold())}
            Text("\(day.completed) / \(day.total) \(plan.quota==0 ? "demi-pages":"pages") réapprises")
            ProgressView(value:Double(day.completed),total:Double(max(1,day.total))).tint(.orange)
            if let end=day.finish {Label("Fin prévue le \(end.formatted(date:.long,time:.omitted))",systemImage:"calendar").font(.caption)}
        }.padding().frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(.white).background{ZStack{Palette.brand;ProgrammeOrnament()}}.clipShape(RoundedRectangle(cornerRadius:18))
    }
    @ViewBuilder private func details(_ item:LearningPassage)->some View {
        if let first=item.words.first,let end=item.words.last {
            VStack(alignment:.leading){
                Text(first.chapter==end.chapter ? "\(ChapterNames.name(first.chapter)) · Versets \(first.verse) à \(end.verse)":item.label).font(.subheadline.bold())
                Text("Page \(first.page) · lignes \(first.line) à \(end.line)").font(.caption)
            }
        }
    }
    private func list(_ plan:RecoveryPlan,_ day:RecoveryPlan.Today,_ queue:[LearningPassage])->some View {
        let start=day.all.firstIndex{item in item.words.contains{plan.history[$0.id]==nil}} ?? 0
        let rows=expanded ? day.all:Array(day.all.dropFirst(start).prefix(5))
        return VStack(alignment:.leading,spacing:8) {
            HStack{heading("Passages suivants");Spacer();Button(expanded ? "Réduire":"Voir tout"){expanded.toggle()}.font(.caption)}
            ForEach(Array(rows.enumerated()),id:\.element.id){i,item in
                let chapter=item.words.first?.chapter ?? 1
                let done=item.words.allSatisfy{plan.restored[$0.id] != nil}
                let due=queue.first{$0.words.first?.page==item.words.first?.page && item.words.contains($0.words.first!)}
                if i==0 || rows[i-1].words.first?.chapter != chapter {Text(ChapterNames.name(chapter)).bold()}
                HStack{
                    Button{selected=item}label:{
                        Image(systemName:done ? "checkmark.circle.fill":plan.history[item.words[0].id]==nil ? "circle":"clock")
                            .foregroundStyle(done ? Color.green:Color.orange)
                    }.accessibilityLabel("Afficher la consolidation")
                    Button{selected=item;target=due ?? item}label:{details(item)}
                    Spacer()
                    if let due {Button("Valider"){validate(due)}.font(.caption.bold())}
                }.frame(minHeight:44)
                Divider()
            }
        }.studyCard()
    }
    private func timeline(_ plan:RecoveryPlan,_ item:LearningPassage)->some View {
        let dates=plan.history[item.words.first?.id ?? ""] ?? []
        let clock=store.clock
        return VStack(alignment:.leading,spacing:10) {
            Label("Consolidation",systemImage:"arrow.triangle.2.circlepath").font(.headline)
            details(item)
            HStack {
                ForEach(1..<6,id:\.self){i in
                    let step=RecoveryPlan.steps[i]
                    let overdue=dates.count==i && clock.adding(step,to:dates[0])<clock.day(clock.now())
                    VStack{
                        Image(systemName:dates.count>i ? "checkmark.circle.fill":overdue ? "exclamationmark.circle":dates.count==i ? "clock":"circle")
                            .foregroundStyle(dates.count>i ? Color.green:overdue ? Color.red:dates.count==i ? Color.orange:Color.secondary)
                        Text("J+\(step)").font(.caption)
                    }.frame(maxWidth:.infinity)
                }
            }
            if let first=dates.first,dates.count<6 {
                let due=clock.adding(RecoveryPlan.steps[dates.count],to:first)
                Text((due<clock.day(clock.now()) ? "En retard depuis le ":"Prochaine échéance le ")+due.formatted(date:.abbreviated,time:.omitted)).font(.caption.bold())
            }
            Text("Après J+14, ce passage rejoindra le prochain cycle de révision.").font(.caption).foregroundStyle(.secondary)
        }.studyCard()
    }
}

@MainActor private struct RecoveryEditor:View {
    let store:LearningProgramStore
    @State var plan:RecoveryPlan
    @Environment(\.dismiss) private var dismiss
    @State private var message=""
    var body:some View {
        Form {
            Section("Passages oubliés"){
                Picker("Sélection",selection:$plan.scope){
                    ForEach(RecoveryPlan.Scope.allCases,id:\.self){Text($0.rawValue)}
                }.onChange(of:plan.scope){_,_ in plan.from=1;plan.to=1;plan.verse=1;plan.endVerse=1}
                bounds
                Toggle("Des dernières sourates aux premières",isOn:$plan.reverse)
            }
            Section("Mon rythme"){
                Stepper(plan.quota==0 ? "½ page par jour":"\(plan.quota) p. par jour",value:$plan.quota,in:0...604)
                HStack {
                    ForEach([2,3,4,5,6,7,1],id:\.self){i in
                        Button {
                            if !plan.weekdays.insert(i).inserted {plan.weekdays.remove(i)}
                        } label:{
                            Text(Calendar.current.veryShortWeekdaySymbols[i-1]).frame(maxWidth:.infinity,minHeight:34)
                                .background(Palette.burgundy.opacity(plan.weekdays.contains(i) ? 0.22:0.03),in:Circle())
                        }.buttonStyle(.plain)
                    }
                }
            }
            let chosen=plan.selection(store.words)
            if let first=chosen.first,let last=chosen.last {
                Text("\(ChapterNames.name(first.chapter)) \(first.verse) → \(ChapterNames.name(last.chapter)) \(last.verse) · \(Set(chosen.map(\.page)).count) pages").font(.caption)
            }
            if !message.isEmpty {Text(message).foregroundStyle(.red)}
            Button("Enregistrer"){
                plan.ids=chosen.map(\.id)
                do{try store.saveRecovery(plan);dismiss()}catch{message=error.localizedDescription}
            }.disabled(chosen.isEmpty || plan.weekdays.isEmpty)
        }.navigationTitle("Mon parcours").navigationBarTitleDisplayMode(.inline).toolbar{Button("Fermer"){dismiss()}}
    }
    @ViewBuilder var bounds:some View {
        if plan.scope.quarters>0 {
            Picker(plan.scope.rawValue,selection:$plan.from) {
                ForEach(1...(240/max(1,plan.scope.quarters)),id:\.self){i in
                    let code=ExamDivision.range(i,quarters:plan.scope.quarters).lowerBound
                    Text("\(i) · \(ChapterNames.name(code/1000)) \(code%1000)").tag(i)
                }
            }
        } else if plan.scope == .custom {
            TextField("Pages séparées par des virgules",text:$plan.custom)
        } else if plan.scope == .pages {
            Picker("De la page",selection:$plan.from){ForEach(1...604,id:\.self){Text("\($0)")}}
            Picker("À la page",selection:$plan.to){ForEach(1...604,id:\.self){Text("\($0)")}}
        } else {
            chapter("De", $plan.from,$plan.verse)
            chapter("À", $plan.to,$plan.endVerse)
        }
    }
    @ViewBuilder func chapter(_ title:String,_ number:Binding<Int>,_ verse:Binding<Int>)->some View {
        Picker(title,selection:number){ForEach(1...114,id:\.self){Text(ChapterNames.name($0))}}
            .onChange(of:number.wrappedValue){_,_ in verse.wrappedValue=1}
        if plan.scope == .verses {
            let count=store.words.last(where:{$0.chapter==number.wrappedValue})?.verse ?? 1
            Stepper("Verset \(verse.wrappedValue)",value:verse,in:1...max(1,count))
        }
    }
}
