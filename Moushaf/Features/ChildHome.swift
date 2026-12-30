import SwiftUI
import AVFoundation

struct LittleIcon:View {
    let index:Int
    let size:CGFloat
    init(_ index:Int,_ size:CGFloat){self.index=index;self.size=size}
    var body:some View {
        Image("LittleIcons").renderingMode(.original).resizable().frame(width:size*3,height:size*3)
            .offset(x: -CGFloat(index%3)*size,y: -CGFloat(index/3)*size)
            .frame(width:size,height:size,alignment:.topLeading).clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
}
struct ChildHome:View {
    @State private var shelf=FamilyShelf.shared
    @State private var warning=false
    var body:some View {
        NavigationStack {
            Group {
                if let i=shelf.profiles.firstIndex(where:{$0.id==shelf.active}){
                    ChildDashboard(child:$shelf.profiles[i])
                }else{Text("Profil indisponible")}
            }.navigationTitle("Tilawa").navigationBarTitleDisplayMode(.inline)
            .toolbar{Button("Parents",systemImage:"lock"){Task{
                if await FamilyShelf.authorize(){shelf.active=nil}else{warning=true}
            }}}
            .alert("Déverrouillage nécessaire",isPresented:$warning){Button("OK"){}}
        }.environment(\.colorScheme,.light).tint(Color(red:0.66,green:0.15,blue:0.39))
    }
}
struct ChildDashboard:View {
    @Binding var child:ChildProfile
    @State private var route:Int?
    @State private var sound=KidSound()
    var body:some View {
        ScrollView{
            VStack(alignment:.leading,spacing:16){
                ChildBanner(child:child)
                let c=child.mission
                VStack(alignment:.leading,spacing:10){
                    Text("🎯 Ma mission du jour").font(.title3.bold())
                    Text("\(ChapterNames.name(c)) · verset \(child.paths[c]?.verse ?? 1) · \(child.minutes) min")
                    Petals(child:child,c:c)
                    Button {route=c} label:{Text("Continuer").frame(minHeight:56).frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent)
                    ProgressView(value:Double(child.chapters.filter{child.paths[$0]?.learned==true}.count),total:Double(max(1,child.chapters.count)))
                }.padding().background(.white,in:RoundedRectangle(cornerRadius:20))
                LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:12){
                    tile("📖","Mes sourates",0)
                    tile("🎮","Mes jeux",-1)
                    tile("🎙️","Je récite",-2)
                    tile(child.symbol,"Mon jardin",-3)
                }
            }.padding()
        }.background(Color(red:1,green:0.975,blue:0.96))
        .navigationDestination(item:$route){n in
            if n>0 {ChildLesson(child:$child,c:n,solo:false)}
            else if n == -1 {
                ScrollView {
                    LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())]){
                        ForEach(child.gamesAvailable(),id:\.self){i in
                            NavigationLink{ChildGame(child:$child,kind:i)} label:{
                                VStack{LittleIcon([4,3,0,4,8,8][i],72);Text(ChildProfile.gamesList[i]).bold()}.frame(maxWidth:.infinity,minHeight:116).background(Color.pink.opacity(0.09),in:RoundedRectangle(cornerRadius:20))
                            }
                        }
                    }
                    Text("Les autres jeux se débloquent avec tes versets et ton niveau de lecture.").font(.caption)
                }.padding().navigationTitle("Mes jeux")
            } else if n == -3 {ChildGarden(child:$child)}
            else {ChildChapters(child:$child,solo:n == -2)}
        }.onAppear{sound.instruction("Mes sourates. Mes jeux. Je récite. Mon jardin.",for:child,automatic:true)}.onDisappear{sound.stop()}
    }
    private func tile(_ icon:String,_ title:String,_ n:Int)->some View {
        Button{route=n} label:{
            VStack{LittleIcon(n==0 ? 3:n == -1 ? 4:n == -2 ? 1:5,78);Text(title).font(.headline).minimumScaleFactor(0.7).lineLimit(1)}
                .frame(maxWidth:.infinity,minHeight:104).background(n%2==0 ? Color.pink.opacity(0.09):Color.indigo.opacity(0.09),in:RoundedRectangle(cornerRadius:20))
        }
    }
}
struct ChildGarden:View {
    @Binding var child:ChildProfile
    var body:some View {
        ScrollView {
            VStack(spacing:18){
                Text("Mes réussites").font(.title.bold())
                Text("⭐ \(child.prizes.count) étoiles · 💧 \(child.drops ?? 0) gouttes")
                if child.flowers>0 {Text("🏅 Première floraison")}
                if child.reviews>=3 {Text("🏆 Champion des révisions")}
                ForEach(child.paths.keys.sorted(),id:\.self){id in
                    if child.paths[id]?.learned==true {Text("📜 Diplôme de \(child.name) · \(ChapterNames.name(id))")}
                }
                Button("Arroser ma fleur"){child.water(child.current)}.disabled((child.drops ?? 0)<1)
                NavigationLink("Continuer"){ChildLesson(child:$child,c:child.mission,solo:false)}.buttonStyle(.borderedProminent)

                Picker("Univers",selection:$child.world){ForEach(0..<4,id:\.self){i in Text(ChildProfile.worlds[i]).tag(i)}}.pickerStyle(.segmented)
                ChildBanner(child:child)
                HStack{
                    ForEach(-6...0,id:\.self){offset in
                        let date=Calendar.current.date(byAdding:.day,value:offset,to:Date()) ?? Date()
                        let active=child.activity.contains{Calendar.current.isDate($0,inSameDayAs:date)}
                        VStack{Text(date.formatted(.dateTime.weekday(.narrow)));Image(systemName:active ? "checkmark.circle.fill":"circle").foregroundStyle(active ? Color.green:Color.gray)}.frame(maxWidth:.infinity)
                    }
                }
                if child.reviews>0 {
                    GeometryReader {g in
                        ZStack {
                            RoundedRectangle(cornerRadius:20).fill(Color.mint.opacity(0.15))
                            ForEach(0..<min(8,child.reviews),id:\.self){i in
                                let point=child.placements[i] ?? CGPoint(x:0.15+CGFloat(i%4)*0.23,y:i<4 ? 0.3:0.7)
                                Text(["🦋","🌟","🐚","🍄"][child.world]).font(.largeTitle).position(x:point.x*g.size.width,y:point.y*g.size.height)
                                    .gesture(DragGesture(coordinateSpace:.named("bed")).onChanged{v in child.placements[i]=CGPoint(x:min(0.92,max(0.08,v.location.x/g.size.width)),y:min(0.86,max(0.14,v.location.y/g.size.height)))})
                            }
                        }.coordinateSpace(name:"bed")
                    }.frame(height:170)
                    Text("Déplace tes décorations avec le doigt.").font(.caption)
                }
                LazyVGrid(columns:[GridItem(.adaptive(minimum:110))]){
                    ForEach(child.chapters,id:\.self){id in
                        let path=child.paths[id]
                        NavigationLink {ChildLesson(child:$child,c:id,solo:false)} label:{
                            VStack{Text(path==nil ? "＋":path?.learned==true ? child.symbol:["🫘","🌱","🌿","🪴"][min(3,path?.stage ?? 0)]).font(.largeTitle);Text(ChapterNames.name(id)).font(.caption.bold());Text("💧 \(child.watering?[id] ?? 0)").font(.caption2)}.padding(8)
                        }
                    }
                }
            }.padding()
        }.navigationTitle("Mon jardin")
    }
}
