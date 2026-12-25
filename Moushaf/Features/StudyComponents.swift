import SwiftUI
import Charts

extension View {
    func studyCard()->some View {padding(14).background(Palette.surface,in:RoundedRectangle(cornerRadius:18)).overlay(RoundedRectangle(cornerRadius:18).stroke(Palette.burgundy.opacity(0.055)))}
    func studyHeading()->some View {font(.system(size:22,weight:.bold,design:.serif)).foregroundStyle(Palette.burgundy)}
}
struct StudyPrimaryButton:ButtonStyle {
    func makeBody(configuration:Configuration)->some View {configuration.label.font(.headline).foregroundStyle(.white).frame(maxWidth:.infinity,minHeight:24).padding(14).background(Palette.brand.opacity(configuration.isPressed ? 0.8 : 1),in:RoundedRectangle(cornerRadius:15))}
}
extension JuzStudyStatus {
    var color:Color {switch self {case .memorized:.green;case .learning:.yellow;case .fragile:.red;case .unstarted:.gray}}
}
struct StudyMetricsBar:View {
    let values:[(String,String)]
    var body:some View {
        HStack(alignment:.top,spacing:0) {ForEach(Array(values.enumerated()),id:\.offset) {i,value in
            if i>0 {Rectangle().fill(.white.opacity(0.2)).frame(width:1,height:43).padding(.horizontal,10)}
            VStack(spacing:5) {Text(value.0).font(.system(size:23,weight:.bold)).foregroundStyle(Color(red:1,green:0.77,blue:0.43)).minimumScaleFactor(0.7).lineLimit(1);Text(value.1).font(.caption).multilineTextAlignment(.center)}.frame(maxWidth:.infinity)
        }}.padding(18).foregroundStyle(.white).background(Palette.brand,in:RoundedRectangle(cornerRadius:18))
    }
}
struct StudyActivityChart:View {
    let buckets:[ProgressBucket]
    let title:String
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            Text(title).font(.system(size:18,weight:.bold,design:.serif))
            HStack(spacing:12) {Label("Nouveaux versets",systemImage:"circle.fill").foregroundStyle(Palette.burgundy);Label("Révisions",systemImage:"circle.fill").foregroundStyle(Palette.gold)}.font(.system(size:10))
            Chart(buckets) {bucket in
                BarMark(x:.value("Date",bucket.date),y:.value("Versets appris",bucket.learned)).foregroundStyle(Palette.burgundy).position(by:.value("Type","Apprentissage"))
                BarMark(x:.value("Date",bucket.date),y:.value("Séances de révision",bucket.reviews)).foregroundStyle(Palette.gold).position(by:.value("Type","Révisions"))
            }.chartLegend(.hidden).chartYScale(domain:0...max(1,(buckets.map {max($0.learned,$0.reviews)}.max() ?? 1))).chartXAxis {AxisMarks(values:.automatic(desiredCount:7))}.frame(height:135).accessibilityIdentifier("progress-activity-chart")
            if buckets.allSatisfy({$0.learned==0 && $0.reviews==0}) {Text("Aucune validation sur cette période").font(.caption).foregroundStyle(.secondary)}
        }.studyCard()
    }
}
struct ArabicWordFlow:Layout {
    var spacing:CGFloat=8
    var rightToLeft=true
    func sizeThatFits(proposal:ProposedViewSize,subviews:Subviews,cache:inout ())->CGSize {let width=proposal.width ?? 340;return layout(subviews,width:width).size}
    func placeSubviews(in bounds:CGRect,proposal:ProposedViewSize,subviews:Subviews,cache:inout ()) {let result=layout(subviews,width:bounds.width);for (index,p) in result.points.enumerated() {let size=subviews[index].sizeThatFits(.init(width:bounds.width,height:nil));let x=rightToLeft ? bounds.maxX-p.x-size.width : bounds.minX+p.x;subviews[index].place(at:.init(x:x,y:bounds.minY+p.y),proposal:.init(width:min(size.width,bounds.width),height:size.height))}}
    private func layout(_ views:Subviews,width:CGFloat)->(points:[CGPoint],size:CGSize) {var x:CGFloat=0,y:CGFloat=0,h:CGFloat=0,points:[CGPoint]=[];for view in views {let s=view.sizeThatFits(.init(width:width,height:nil));if x>0 && x+s.width>width {x=0;y+=h+spacing;h=0};points.append(.init(x:x,y:y));x+=min(width,s.width)+spacing;h=max(h,s.height)};return(points,.init(width:width,height:y+h))}
}
