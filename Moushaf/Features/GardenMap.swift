import SwiftUI
import AVFoundation
import Lottie

struct GardenMotion:UIViewRepresentable {
    let slow:Bool
    func makeUIView(context:Context)->LottieAnimationView{
        let view=LottieAnimationView(name:"GardenMotion",bundle:.main,subdirectory:"Library")
        view.contentMode = .scaleToFill
        view.loopMode = .loop;view.backgroundBehavior = .pauseAndRestore
        view.animationSpeed=slow ? 0.26:1;view.play()
        return view
    }
    func updateUIView(_ uiView:LottieAnimationView,context:Context){}
    func sizeThatFits(_ proposal:ProposedViewSize,uiView:LottieAnimationView,context:Context)->CGSize?{proposal.replacingUnspecifiedDimensions()}
}
struct GardenLandscape:View {
    let world:Int
    let moving:Bool
    var slow=false
    private static let image=Bundle.main.url(forResource:"GardenWorlds",withExtension:"png",subdirectory:"Library").flatMap{UIImage(contentsOfFile:$0.path)}
    var body:some View {
        GeometryReader{g in
            let w=g.size.width,h=g.size.height
            ZStack(alignment:.topLeading){
                if let image=Self.image {
                    Image(uiImage:image).resizable().frame(width:w*3,height:h*2)
                        .offset(x: -CGFloat(world%3)*w,y: -CGFloat(world/3)*h)
                }
                if moving {GardenMotion(slow:slow).frame(width:w,height:h)}
            }.frame(width:w,height:h,alignment:.topLeading).clipped()
        }.allowsHitTesting(false)
    }
}
@MainActor final class GardenAmbience {
    var player:AVAudioPlayer?
    func start(){
        guard player==nil,let url=Bundle.main.url(forResource:"Birds517913",withExtension:"wav",subdirectory:"Library") else{return}
        do{
            let session=AVAudioSession.sharedInstance()
            try session.setCategory(.ambient,mode:.default);try session.setActive(true)
            let p=try AVAudioPlayer(contentsOf:url);p.numberOfLoops = -1;p.volume=0
            if p.play(){player=p;p.setVolume(0.2,fadeDuration:2)}
        }catch{stop()}
    }
    func stop(){player?.stop();player=nil}
}
private struct GardenVisit:Identifiable {let id:Int}
struct GardenMap:View{
    @Binding var child:ChildProfile
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var visit:GardenVisit?
    @State private var more=false
    @State private var ambience=GardenAmbience()
    @State private var here=false
    @State private var entering=false
    @State private var visible:Int?
    @State private var unlocking:Int?
    @State private var reviewing=false
    private var active:Int{GardenProgress.route.firstIndex(of:child.journey.next ?? 2) ?? 113}
    private var world:Int{(visible ?? active)/10%6}
    private var enabled:Bool{!child.journey.muted.contains(world)}
    private var audible:Bool{enabled && here && !entering && visit==nil && !more && phase == .active}
    private var motion:Bool{child.still != true && !reduce}
    var body:some View{
        ZStack{
            GardenLandscape(world:world,moving:motion).ignoresSafeArea()
            ScrollViewReader{proxy in
                ScrollView(showsIndicators:false){
                    LazyVStack(spacing:0){
                        ForEach((0..<114).reversed(),id:\.self){i in
                            GardenNode(child:child,step:i,unlock:unlocking==i,moving:motion){c in enter(c)}.id(i)
                        }
                    }.scrollTargetLayout().padding(.vertical,55)
                }.defaultScrollAnchor(.bottom).scrollPosition(id:$visible,anchor:.center)
                .onAppear{proxy.scrollTo(active,anchor:.center)}
                .onChange(of:visit?.id){old,new in
                    guard !reviewing,let c=old,new==nil,child.journey.complete.contains(c),let previous=GardenProgress.route.firstIndex(of:c),previous+1==active else{return}
                    unlocking=active
                    withAnimation(motion ? .easeInOut(duration:0.8):nil){proxy.scrollTo(active,anchor:.center)}
                    Task{try? await Task.sleep(for:.seconds(1));withAnimation{unlocking=nil}}
                }
            }
        }.navigationTitle("Mon jardin")
        .toolbar{
            ToolbarItem(placement:.topBarLeading){Button("Activités",systemImage:"square.grid.2x2"){ambience.stop();more=true}}
            ToolbarItem(placement:.topBarTrailing){Button(enabled ? "Couper le son":"Activer le son",systemImage:enabled ? "speaker.wave.2.fill":"speaker.slash.fill"){
                if enabled {child.journey.muted.insert(world)}else{child.journey.muted.remove(world)}
            }}
        }.navigationDestination(isPresented:$more){ChildDashboard(child:$child)}
        .fullScreenCover(item:$visit){v in GardenLesson(child:$child,c:v.id)}
        .onAppear{here=true}.onDisappear{here=false;ambience.stop()}
        .onChange(of:audible,initial:true){_,value in
            if value {ambience.start()}else if !entering || phase != .active {ambience.stop()}
        }.onChange(of:phase){_,value in if value != .active {ambience.stop()}}
    }
    func enter(_ c:Int){
        guard !entering,child.journey.open(c) else{return}
        reviewing=child.journey.complete.contains(c)
        entering=true;ambience.player?.setVolume(0,fadeDuration:0.28)
        Task{
            try? await Task.sleep(for:.milliseconds(300));ambience.stop()
            if here && phase == .active && !more {visit=GardenVisit(id:c)}
            entering=false
        }
    }
}
private struct GardenNode:View {
    let child:ChildProfile
    let step:Int
    let unlock:Bool
    let moving:Bool
    let enter:(Int)->Void
    @State private var glow=false
    private var c:Int{GardenProgress.route[step]}
    private var done:Bool{child.journey.complete.contains(c)}
    private var current:Bool{child.journey.next==c && !unlock}
    private var left:Bool{step%2==0}
    var body:some View{
        GeometryReader{g in
            let x=g.size.width*(left ? 0.22:0.78)
            let path=Path{p in
                p.move(to:CGPoint(x:g.size.width/2,y:0))
                p.addCurve(to:CGPoint(x:g.size.width/2,y:132),control1:CGPoint(x:left ? 0:g.size.width,y:40),control2:CGPoint(x:left ? 0:g.size.width,y:92))
            }
            ZStack{
                path.stroke(Color.brown.opacity(0.7),lineWidth:48)
                path.stroke(Color(red:1,green:0.89,blue:0.72),lineWidth:43)
                path.stroke(.white.opacity(0.34),style:StrokeStyle(lineWidth:38,dash:[2,12]))
                Button{enter(c)}label:{
                    HStack(spacing:4){
                        if left {disc}
                        VStack(spacing:3){
                            Text(ChapterNames.name(c)).font(.system(size:18,weight:.heavy,design:.rounded)).foregroundStyle(Color(red:0.42,green:0.02,blue:0.22)).lineLimit(1).minimumScaleFactor(0.65)
                            if current || done {
                                Label(done ? "Réviser":child.journey.resume && child.journey.chapter==c ? "Reprendre":"Commencer",systemImage:"play.fill")
                                    .font(.caption.bold()).padding(.horizontal,12).padding(.vertical,6).background(Color(red:0.07,green:0.49,blue:0.21),in:Capsule()).foregroundStyle(.white)
                            }
                        }.padding(9).background(Color(red:1,green:0.96,blue:0.84),in:RoundedRectangle(cornerRadius:20)).overlay(RoundedRectangle(cornerRadius:20).stroke(.orange.opacity(0.7),lineWidth:2))
                        if !left {disc}
                    }.frame(maxWidth:g.size.width*0.85,alignment:left ? .leading:.trailing)
                }.buttonStyle(.plain).disabled(!current && !done)
            }.frame(width:g.size.width,height:132)
        }.frame(height:132)
        .onAppear{if moving {withAnimation(.easeInOut(duration:1.2).repeatForever()){glow=true}}}
    }
    private var disc:some View{
        ZStack{
            Circle().fill((current ? Color.green:Color.purple.opacity(0.6)).gradient)
                .overlay(Circle().stroke(.yellow,lineWidth:3)).shadow(color:current ? .yellow:.brown,radius:current && glow ? 17:4,y:4)
            Text("\(step+1)").font(.system(size:29,weight:.heavy,design:.rounded)).foregroundStyle(.white)
            Image(systemName:done ? "star.fill":current ? "sparkles":"lock.fill").contentTransition(.symbolEffect(.replace)).foregroundStyle(.yellow).shadow(radius:2).offset(y:32)
            if done {Text("🌸").offset(x:30,y: -26)}
        }.frame(width:74,height:74)
    }
}
