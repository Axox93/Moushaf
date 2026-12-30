import SwiftUI
import UIKit

struct MushafBookPage {
    let page:QuranPage
    let vectors:PageVectors
}

enum MushafBookOrder {
    static func before(_ page:Int)->Int? {page<604 ? page+1 : nil}
    static func after(_ page:Int)->Int? {page>1 ? page-1 : nil}
    static func direction(from:Int,to:Int)->UIPageViewController.NavigationDirection {to>from ? .reverse : .forward}
}

/// Each leaf is the real interactive QPC page, not a screenshot or a reflowed verse.
@MainActor struct MushafBookView:UIViewControllerRepresentable {
    let page:QuranPage
    let requestedPage:Int
    let pages:[Int:MushafBookPage]
    let bismillah:[QuranWord]
    let bismillahVectors:PageVectors?
    let headings:[Int:String]
    let selectedID:String?
    var trackingID:String?=nil
    var maskedIDs:Set<String>=[]
    var letterID:String?=nil
    var visibleWordIDs:Set<String>?=nil
    var errorWordIDs:Set<String>=[]
    let annotations:[String:WordHighlight]
    let monochrome:Bool
    var dark=false
    var sepia=false
    let mode:RenderMode
    let onWord:(QuranWord,Bool)->Void
    let onBlank:()->Void
    let onPage:(Int)->Void
    var onPageTap:(()->Void)?
    var highlightsForPage:((QuranPage)->[String:WordHighlight])?=nil
    var maskForPage:((QuranPage)->Set<String>)?=nil
    var allowedPages:Set<Int>?=nil
    var paper:Color = .white
    var allowsPaging=true
    @AppStorage("bookCurl") private var curl=false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeCoordinator()->Coordinator {Coordinator(self)}
    func makeUIViewController(context:Context)->UIPageViewController {
        let book=UIPageViewController(transitionStyle:curl && !reduceMotion ? .pageCurl : .scroll,navigationOrientation:.horizontal,options:curl && !reduceMotion ? [.spineLocation:UIPageViewController.SpineLocation.max.rawValue] : nil)
        book.isDoubleSided=false;book.view.backgroundColor=UIColor(background)
        book.view.semanticContentAttribute = .forceLeftToRight
        book.view.accessibilityIdentifier="mushaf-book"
        context.coordinator.book=book;book.dataSource=context.coordinator;book.delegate=context.coordinator
        context.coordinator.update(self)
        return book
    }
    func updateUIViewController(_ book:UIPageViewController,context:Context) {context.coordinator.update(self)}
    static func dismantleUIViewController(_ book:UIPageViewController,coordinator:Coordinator) {book.dataSource=nil;book.delegate=nil;coordinator.controllers.removeAll()}
    private var background:Color {paper}
    @MainActor final class Leaf:UIHostingController<ZoomableMushaf> {
        let number:Int
        init(number:Int,root:ZoomableMushaf) {self.number=number;super.init(rootView:root)}
        @available(*,unavailable) required dynamic init?(coder:NSCoder) {fatalError()}
    }
    @MainActor final class Coordinator:NSObject,UIPageViewControllerDataSource,UIPageViewControllerDelegate {
        var parent:MushafBookView
        weak var book:UIPageViewController?
        var controllers:[Int:Leaf]=[:]
        var turning=false
        var missingNeighbors=Set<Int>()
        var zoom:CGFloat=1
        init(_ parent:MushafBookView) {self.parent=parent}
        func leaf(_ number:Int)->Leaf? {
            guard parent.allowedPages?.contains(number) ?? true else {return nil}
            guard let data=parent.pages[number] else {missingNeighbors.insert(number);return nil}
            let content=ZoomableMushaf(page:data.page,vectors:data.vectors,bismillah:parent.bismillah,bismillahVectors:parent.bismillahVectors,headings:parent.headings,selectedID:parent.selectedID,trackingID:parent.trackingID,maskedIDs:parent.maskForPage?(data.page) ?? parent.maskedIDs,letterID:parent.letterID,visibleWordIDs:parent.visibleWordIDs,errorWordIDs:parent.errorWordIDs,annotations:parent.highlightsForPage?(data.page) ?? (number==parent.page.id ? parent.annotations : [:]),monochrome:parent.monochrome,dark:parent.dark,sepia:parent.sepia,mode:parent.mode,onWord:parent.onWord,onBlank:parent.onBlank,onPage:parent.onPage,onPageTap:parent.onPageTap,bookPaging:true,onZoomChanged:{[weak self] value in self?.zoom=value;self?.gestures()})
            if let existing=controllers[number] {existing.rootView=content;existing.view.backgroundColor=UIColor(parent.background);return existing}
            let value=Leaf(number:number,root:content);value.view.backgroundColor=UIColor(parent.background);controllers[number]=value;return value
        }
        func update(_ value:MushafBookView) {
            parent=value
            guard let book,!turning else {return}
            book.view.backgroundColor=UIColor(value.background)
            let visible=(book.viewControllers?.first as? Leaf)?.number
            if visible==value.requestedPage {
                _=leaf(value.requestedPage)
                // UIKit caches nil neighbors. Refresh only after the missing page is ready.
                if !missingNeighbors.isDisjoint(with:value.pages.keys),
                   !book.gestureRecognizers.contains(where:{$0.state == .began || $0.state == .changed}) {
                    missingNeighbors.removeAll()
                    book.dataSource=nil;book.dataSource=self
                }
            }
            else if let destination=leaf(value.requestedPage) {
                let animate=visible.map {abs($0-value.requestedPage)==1} ?? false
                turning=true;zoom=1
                book.setViewControllers([destination],direction:MushafBookOrder.direction(from:visible ?? value.requestedPage,to:value.requestedPage),animated:animate && !value.reduceMotion) {[weak self] _ in
                    guard let self else {return};self.turning=false;self.trim();self.gestures()
                    // A newer requested page may have arrived during the native animation.
                    self.update(self.parent)
                }
            }
            gestures()
        }
        func gestures() {
            guard !turning else {return}
            let enabled = parent.allowsPaging && zoom<=1.01 && parent.page.id==parent.requestedPage && (book?.viewControllers?.first as? Leaf)?.number==parent.requestedPage
            for gesture in book?.gestureRecognizers ?? [] {
                if let pan=gesture as? UIPanGestureRecognizer {
                    guard pan.state != .began && pan.state != .changed else {continue}
                    pan.maximumNumberOfTouches=1
                    if pan.isEnabled != enabled {pan.isEnabled=enabled}
                }
                else if gesture is UITapGestureRecognizer {gesture.isEnabled=false} // taps belong to Quran words
            }
        }
        func trim() {guard let number=(book?.viewControllers?.first as? Leaf)?.number else {return};controllers=controllers.filter {$0.key==number || parent.pages[$0.key] != nil}}
        func adjacent(_ number:Int,before:Bool)->Int? {
            if let allowed=parent.allowedPages {
                let pages=allowed.sorted();guard let index=pages.firstIndex(of:number) else {return nil}
                let target=index+(before ? 1 : -1);return pages.indices.contains(target) ? pages[target] : nil
            }
            return before ? MushafBookOrder.before(number) : MushafBookOrder.after(number)
        }
        func pageViewController(_ pageViewController:UIPageViewController,viewControllerBefore viewController:UIViewController)->UIViewController? {
            guard zoom<=1.01,let page=viewController as? Leaf,let next=adjacent(page.number,before:true) else {return nil};return leaf(next)
        }
        func pageViewController(_ pageViewController:UIPageViewController,viewControllerAfter viewController:UIViewController)->UIViewController? {
            guard zoom<=1.01,let page=viewController as? Leaf,let previous=adjacent(page.number,before:false) else {return nil};return leaf(previous)
        }
        func pageViewController(_ pageViewController:UIPageViewController,willTransitionTo pendingViewControllers:[UIViewController]) {turning=true}
        func pageViewController(_ pageViewController:UIPageViewController,spineLocationFor orientation:UIInterfaceOrientation)->UIPageViewController.SpineLocation {.max}
        func pageViewController(_ pageViewController:UIPageViewController,didFinishAnimating finished:Bool,previousViewControllers:[UIViewController],transitionCompleted completed:Bool) {
            turning=false
            if completed,let page=(pageViewController.viewControllers?.first as? Leaf)?.number {zoom=1;let delta=page-parent.requestedPage;parent.onPage(parent.allowedPages==nil ? delta : delta.signum())}
            trim()
            if !completed {gestures()}
            if !completed,(pageViewController.viewControllers?.first as? Leaf)?.number != parent.requestedPage {update(parent)}
        }
    }
}
