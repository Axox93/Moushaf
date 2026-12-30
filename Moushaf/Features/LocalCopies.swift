import SwiftUI
import SwiftData

@MainActor enum LocalCopies{
    static var folder:URL{URL.applicationSupportDirectory.appendingPathComponent("TilawaCopies",isDirectory:true)}
    static func list()->[URL]{
        let items=(try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:[.creationDateKey])) ?? []
        return items.filter{$0.pathExtension=="json"}.sorted{
            let a=try? $0.resourceValues(forKeys:[.creationDateKey]).creationDate
            let b=try? $1.resourceValues(forKeys:[.creationDateKey]).creationDate
            return (a ?? .distantPast) > (b ?? .distantPast)
        }
    }
    static func create(_ context:ModelContext,kind:String)throws{
        let fm=FileManager.default
        try fm.createDirectory(at:folder,withIntermediateDirectories:true)
        let data=try PersonalArchive.export(from:context,includeAudio:UserDefaults.standard.bool(forKey:"backup.audio"))
        guard data.count<256_000_000 else{throw CocoaError(.fileReadTooLarge)}
        let url=folder.appendingPathComponent(kind+"_"+UUID().uuidString+".json")
        try data.write(to:url,options:[.atomic,.completeFileProtection])
        guard try Data(contentsOf:url)==data else{throw CocoaError(.fileReadCorruptFile)}
        _=try JSONDecoder().decode(PersonalArchive.self,from:data)
        if kind=="Auto" {
            var days=Set<Date>(),weeks=Set<Date>(),months=Set<Date>()
            let cal=Calendar.current
            for file in list() where file.lastPathComponent.hasPrefix("Auto_"){
                guard let date=try file.resourceValues(forKeys:[.creationDateKey]).creationDate else{continue}
                let day=cal.startOfDay(for:date)
                let week=cal.dateInterval(of:.weekOfYear,for:day)?.start ?? day
                let month=cal.dateInterval(of:.month,for:day)?.start ?? day
                let d=days.insert(day).inserted && days.count<=7
                let w=weeks.insert(week).inserted && weeks.count<=4
                let m=months.insert(month).inserted && months.count<=3
                if !d && !w && !m && file != url {try fm.removeItem(at:file)}
            }
        }
    }
    static func schedule(_ context:ModelContext){
        let prefs=UserDefaults.standard
        let frequency=prefs.integer(forKey:"backup.interval")
        guard frequency != 0,LearningProgramStore.shared.error==nil else{return}
        let latest=LearningProgramStore.shared.archive.results.map(\.completed).max() ?? .distantPast
        let last=prefs.object(forKey:"backup.date") as? Date ?? .distantPast
        let days=Calendar.current.dateComponents([.day],from:Calendar.current.startOfDay(for:last),to:Date()).day ?? 0
        guard frequency<0 ? latest>last:days>=frequency else{return}
        do{try create(context,kind:"Auto");prefs.set(Date(),forKey:"backup.date");prefs.removeObject(forKey:"backup.error")}
        catch{prefs.set(error.localizedDescription,forKey:"backup.error")}
    }
}
