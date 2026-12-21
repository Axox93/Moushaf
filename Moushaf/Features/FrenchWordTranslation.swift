import SwiftUI
import UIKit

/// The ranges belong to the author's word edition, never inferred from another translation.
struct FrenchWordTranslation:UIViewRepresentable {
    let units:[FrenchTranslation.Unit]
    let activeID:String
    func makeUIView(context:Context)->UITextView {let view=UITextView();view.isEditable=false;view.isSelectable=true;view.backgroundColor = .clear;view.textContainerInset = .init(top:3,left:0,bottom:3,right:0);view.accessibilityIdentifier="reader-translation-text";return view}
    func updateUIView(_ view:UITextView,context:Context) {
        let text=NSMutableAttributedString(),font=UIFont.preferredFont(forTextStyle:.body)
        var active:NSRange?
        for (index,unit) in units.enumerated() {
            if index>0 {text.append(NSAttributedString(string:" "))}
            let range=NSRange(location:text.length,length:(unit.text as NSString).length)
            text.append(NSAttributedString(string:unit.text,attributes:[.font:font,.foregroundColor:UIColor.label]))
            if unit.wordIDs.contains(activeID) {text.addAttributes([.backgroundColor:UIColor.systemYellow.withAlphaComponent(0.35),.font:UIFont.boldSystemFont(ofSize:font.pointSize)],range:range);active=range}
        }
        view.attributedText=text
        if let active {view.scrollRangeToVisible(active)}
    }
}
