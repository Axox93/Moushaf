import SwiftUI
import UIKit

/// Position the followed phrase after TextKit has received the final panel size.
final class AlignedTranslationTextView:UITextView {
    var pendingRange:NSRange?
    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width>0,bounds.height>0,let range=pendingRange else {return}
        pendingRange=nil
        layoutManager.ensureLayout(for:textContainer)
        if range.location==0 {setContentOffset(.zero,animated:false)}
        else {scrollRangeToVisible(range)}
    }
}
@MainActor struct FrenchWordTranslation:UIViewRepresentable {
    let units:[FrenchTranslation.Unit]
    let activeID:String
    final class Coordinator {var key=""}
    func makeCoordinator()->Coordinator {Coordinator()}
    func makeUIView(context:Context)->AlignedTranslationTextView {
        let view=AlignedTranslationTextView();view.isEditable=false;view.isSelectable=true;view.backgroundColor = .clear
        view.textContainerInset = .init(top:3,left:0,bottom:3,right:0);view.textContainer.lineFragmentPadding=0
        view.accessibilityIdentifier="reader-translation-text"
        return view
    }
    func updateUIView(_ view:AlignedTranslationTextView,context:Context) {
        let font=UIFont.preferredFont(forTextStyle:.body)
        let key="\(units.first?.id ?? "")-\(activeID)-\(font.pointSize)"
        guard context.coordinator.key != key else {return}
        context.coordinator.key=key
        let result=Self.content(units:units,activeID:activeID,font:font)
        view.attributedText=result.text;view.selectedRange=NSRange(location:0,length:0)
        view.pendingRange=result.range ?? NSRange(location:0,length:0)
        view.accessibilityHint=units.first {$0.wordIDs.contains(activeID)}.map {"Mot suivi : \($0.text)"}
        view.setNeedsLayout()
    }
    static func content(units:[FrenchTranslation.Unit],activeID:String,font:UIFont)->(text:NSAttributedString,range:NSRange?) {
        let text=NSMutableAttributedString();var active:NSRange?
        for (index,unit) in units.enumerated() {
            if index>0 {text.append(NSAttributedString(string:" "))}
            let range=NSRange(location:text.length,length:(unit.text as NSString).length)
            text.append(NSAttributedString(string:unit.text,attributes:[.font:font,.foregroundColor:UIColor.label]))
            if unit.wordIDs.contains(activeID) {text.addAttributes([.backgroundColor:UIColor.systemYellow.withAlphaComponent(0.35),.font:UIFont.boldSystemFont(ofSize:font.pointSize)],range:range);active=range}
        }
        return (text,active)
    }
}
