import XCTest
import UIKit
@testable import Moushaf

@MainActor final class TranslationLayoutTests:XCTestCase {
    func testSharedFrenchUnitIsHighlightedAndFollowedPhraseStaysInsideBottomPanel()throws {
        let units:[FrenchTranslation.Unit]=[
            .init(id:"2:181:1",wordIDs:["2:181:1"],text:"Ô"),
            .init(id:"2:181:2",wordIDs:["2:181:2"],text:String(repeating:"un passage à lire ",count:60)),
            .init(id:"2:181:3",wordIDs:["2:181:3","2:181:4"],text:"après que")]
        let result=FrenchWordTranslation.content(units:units,activeID:"2:181:4",font:.systemFont(ofSize:17))
        let range=try XCTUnwrap(result.range)
        XCTAssertEqual((result.text.string as NSString).substring(with:range),"après que")
        XCTAssertNotNil(result.text.attribute(.backgroundColor,at:range.location,effectiveRange:nil))
        let view=AlignedTranslationTextView(frame:CGRect(x:0,y:0,width:300,height:72))
        view.isEditable=false;view.attributedText=result.text;view.pendingRange=range;view.setNeedsLayout();view.layoutIfNeeded()
        let glyphs=view.layoutManager.glyphRange(forCharacterRange:range,actualCharacterRange:nil)
        let rect=view.layoutManager.boundingRect(forGlyphRange:glyphs,in:view.textContainer).offsetBy(dx:view.textContainerInset.left,dy:view.textContainerInset.top)
        XCTAssertTrue(view.bounds.intersects(rect),"The followed French phrase must be visible after layout")
        XCTAssertGreaterThan(view.contentOffset.y,0)
        view.pendingRange=NSRange(location:0,length:1);view.setNeedsLayout();view.layoutIfNeeded()
        XCTAssertEqual(view.contentOffset.y,0,accuracy:0.5,"Selecting the first word must return to the start, even after following a later word")
    }
}
