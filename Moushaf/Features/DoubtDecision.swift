import SwiftUI

extension LearningProgramStore {
    var voiceReports:[VoiceDoubt] {(archive.doubts ?? []).filter{$0.profile==archive.profileID}}
    func addRevision(_ refs:Set<String>,event:String?=nil)throws {
        ensureCurrentDayPlan()
        guard let plan=currentDayPlan,var plans=archive.dailyPlans,let i=plans.firstIndex(where:{$0.id==plan.id}) else {throw CorpusError.database("Configure ton programme avant cet ajout.")}
        let previous=Set(plan.recent+plan.acquired)
        plans[i].recent += words.filter{refs.contains($0.verseRef) && !previous.contains($0.id)}.map(\.id)
        var next=archive
        next.dailyPlans=plans
        if let event,let j=next.doubts?.firstIndex(where:{$0.id==event}) {next.doubts?[j].resolved=true}
        try commit(next)
    }
    func decideDoubt(_ item:RecitationAlert,take:String?,annotation:UUID?=nil,page:Int=0,type:String="",other:String?=nil)throws {
        var next=archive
        var rows=next.doubts ?? []
        guard !rows.contains(where:{$0.id==item.id && $0.resolved}),next.confirmedVoiceEvents?.contains(item.id) != true else {throw CorpusError.database("Signalement déjà traité.")}
        rows.removeAll{$0.id==item.id}
        rows.append(VoiceDoubt(profile:next.profileID,alert:item,take:take ?? "",annotation:annotation,other:other,resolved:true))
        next.doubts=rows
        if let annotation {
            var file:String?
            if let i=next.recitationPractices?.firstIndex(where:{$0.id==take && $0.profileID==archive.profileID}),var recording=next.recitationPractices?[i].recording {
                var links=recording.annotationEvents ?? [:]
                links[annotation.uuidString]=item.id
                recording.annotationEvents=links
                file=recording.filename
                next.recitationPractices?[i].recording=recording
            }
            next.confirmedVoiceEvents=(next.confirmedVoiceEvents ?? [])+[item.id]
            let id=item.location.wordID
            if let i=next.errors.firstIndex(where:{$0.wordID==id && $0.profileID==archive.profileID && $0.category==type}){
                next.errors[i].dates.append(clock.now())
                next.errors[i].corrected=false
                next.errors[i].recognitionError=false
                next.errors[i].successfulReads=0
                next.errors[i].manualCorrection=false
                next.errors[i].successfulVerse=false
            } else {next.errors.append(.init(profileID:archive.profileID,wordID:id,page:page,category:type,dates:[clock.now()]))}
            if let file,let i=next.errors.firstIndex(where:{$0.wordID==id && $0.profileID==archive.profileID && $0.category==type}) {next.errors[i].recordingFile=file}
        }
        try commit(next)
    }
}
struct QualifyDoubt:View {
    let item:RecitationAlert
    let submit:(String,String?)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var section=0
    @State private var choice:Int?
    @State private var ref=""
    let groups=["Mot","Verset","Prononciation"]
    let options=[["Oubli","Ajout","Remplacement","Inversion","Répétition"],["Oubli","Ajout","Inversion","Répétition","Confusion avec un verset similaire"],["Voyelle","Tajwid","Prononciation","Prolongation","Hésitation prolongée"]]
    private var paired:Bool {section==1 && choice==4}
    private var valid:Bool {ref != item.location.reference && VerifiedVoiceWords.words[ref+":1"] != nil}
    var body:some View {
        NavigationStack {
            Form {
                Section(item.location.reference){ArabicExcerpt(reference:item.location.reference,selected:[item.location.wordID])}
                Picker("Type",selection:$section){ForEach(groups.indices,id:\.self){i in Text(groups[i]).tag(i)}}.pickerStyle(.segmented).onChange(of:section){choice=nil}
                ForEach(options[section].indices,id:\.self){i in
                    Button {choice=i} label:{Label(options[section][i],systemImage:choice==i ? "checkmark.circle.fill":"circle")}
                }
                if paired {
                    TextField("Autre verset (ex. 7:161)",text:$ref)
                    if valid {ArabicExcerpt(reference:ref,selected:[])}
                }
                Button("Confirmer et annoter"){
                    if let choice {submit(groups[section]+" · "+options[section][choice]+(paired ? " ↔ "+ref:""),paired ? ref:nil)}
                }.buttonStyle(.borderedProminent).disabled(choice==nil || (paired && !valid))
            }.navigationTitle("Qualifier l’erreur").navigationBarTitleDisplayMode(.inline).toolbar {Button("Annuler"){dismiss()}}
        }.tint(Palette.burgundy)
    }
}
