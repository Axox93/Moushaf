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
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                if let plan=store.archive.recoveryPlan {
                    let today=plan.schedule(store.words,clock:store.clock)
                    VStack(alignment:.leading,spacing:10) {
                        Label(plan.paused ? "En pause":"Mon parcours",systemImage:"arrow.counterclockwise").font(.title3.bold())
                        Text("\(today.completed) / \(today.total) \(plan.quota==0 ? "demi-pages":"pages") retrouvées")
                        ProgressView(value:Double(today.completed),total:Double(max(1,today.total)))
                        if let end=today.finish {Text("Fin prévue le \(end.formatted(date:.long,time:.omitted))").font(.caption)}
                        HStack {
                            Button(plan.paused ? "Reprendre":"Suspendre"){
                                var updated=plan
                                updated.paused.toggle()
                                do{try store.saveRecovery(updated)}catch{message=error.localizedDescription}
                            }
                            Spacer()
                            Button("Modifier"){editing=true}
                        }
                    }.studyCard()
                    if !plan.paused {
                        group("À retrouver",today.portions)
                        group("À consolider",today.reviews)
                        if today.portions.isEmpty && today.reviews.isEmpty {
                            Label(plan.ids.allSatisfy{plan.restored[$0] != nil} ? "Parcours terminé":"Rien de plus aujourd’hui",systemImage:"checkmark.circle")
                        }
                    }
                } else {
                    Text("Retrouve les passages oubliés à ton rythme, indépendamment de tes nouveaux apprentissages.").studyCard()
                    Button("Choisir mes passages"){editing=true}.buttonStyle(StudyPrimaryButton())
                }
                Text("Consolidation à J+1, J+2, J+4, J+7 et J+14. Les passages consolidés rejoignent le prochain cycle principal.").font(.caption).foregroundStyle(.secondary)
                if !message.isEmpty {Text(message).foregroundStyle(.red)}
            }.padding()
        }.background(Palette.ivory).navigationTitle("Réapprentissage").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented:$editing){NavigationStack{RecoveryEditor(store:store,plan:store.archive.recoveryPlan ?? RecoveryPlan())}}
        .fullScreenCover(item:$target){passage in
            if let w=passage.words.first {
                NavigationStack {
                    ReaderView(initialPage:w.page,initialReference:w.id,studySession:.init(words:passage.words,block:.sabqi),recoveryCompletion:{
                        do{try store.validateRecovery(passage)}catch{message=error.localizedDescription}
                        target=nil
                    })
                        .safeAreaInset(edge:.bottom){Button("Retour au réapprentissage"){target=nil}.font(.caption.bold()).padding(8).background(.regularMaterial,in:Capsule())}
                }
            }
        }
    }
    @ViewBuilder private func group(_ title:String,_ rows:[LearningPassage])->some View {
        if !rows.isEmpty {
            VStack(alignment:.leading,spacing:10) {
                Text(title).font(.headline)
                ForEach(rows){item in
                    HStack {
                        Button{target=item}label:{
                            VStack(alignment:.leading){
                                Text(item.label).font(.subheadline.bold())
                                Text("Page \(item.words.first?.page ?? 1) · lignes \(item.words.first?.line ?? 1)–\(item.words.last?.line ?? 1)").font(.caption)
                            }
                        }
                        Spacer()
                        Button{do{try store.validateRecovery(item)}catch{message=error.localizedDescription}}label:{
                            Image(systemName:"checkmark.circle.fill").font(.title2).frame(width:44,height:44)
                        }.accessibilityLabel("Valider ce passage")
                    }
                }
            }.studyCard()
        }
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
