import XCTest

final class ReaderJourneyTests:XCTestCase {
    func testProgrammeProgressRemainsResponsiveWithKnownAmma() {
        let app=XCUIApplication();app.launchArguments=["--uitest-programme-progress"];app.launch()
        XCTAssertTrue(app.staticTexts["programme-learned-lines"].waitForExistence(timeout:20))
        app.buttons["Configurer mon programme"].tap()
        XCTAssertTrue(app.buttons["programme-continue"].waitForExistence(timeout:8))
        app.buttons["Fermer le programme"].tap()
        app.buttons["Accueil"].tap()
        XCTAssertTrue(app.buttons["Réglages"].waitForExistence(timeout:5))
    }
    func testProgressQuizRecordsACompletedAttempt() {
        let app=XCUIApplication();app.launchArguments=["--uitest-progress"];app.launch()
        XCTAssertTrue(app.navigationBars["Progrès"].waitForExistence(timeout:20))
        let quiz=app.buttons["progress-start-quiz"]
        for _ in 0..<5 {if quiz.isHittable {break};app.swipeUp()}
        XCTAssertTrue(quiz.isHittable);quiz.tap()
        for _ in 0..<5 {
            let option=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","quiz-option-")).firstMatch
            XCTAssertTrue(option.waitForExistence(timeout:10));option.tap()
            let next=app.buttons["quiz-next"]
            for _ in 0..<3 {if next.isHittable {break};app.swipeUp()}
            XCTAssertTrue(next.isHittable);next.tap()
        }
        XCTAssertTrue(app.staticTexts["progress-quiz-result"].waitForExistence(timeout:5))
        app.buttons["Terminer"].tap()
    }
    func testProgressPeriodsAndJuzDetailsRemainResponsive() {
        let app=XCUIApplication();app.launchArguments=["--uitest-progress"];app.launch()
        XCTAssertTrue(app.navigationBars["Progrès"].waitForExistence(timeout:20))
        app.segmentedControls["progress-period"].buttons["Total"].tap()
        let grid=app.buttons["progress-juz-grid"]
        for _ in 0..<4 {if grid.isHittable {break};app.swipeUp()}
        XCTAssertTrue(grid.isHittable);grid.tap()
        let cell=app.buttons["juz-cell-30"]
        for _ in 0..<4 {if cell.isHittable {break};app.swipeUp()}
        XCTAssertTrue(cell.isHittable);cell.tap()
        let open=app.buttons["juz-open-mushaf"]
        for _ in 0..<5 {if open.isHittable {break};app.swipeUp()}
        XCTAssertTrue(open.isHittable);open.tap()
        XCTAssertTrue(app.buttons["Menu de lecture"].waitForExistence(timeout:15))
    }
    func testHomeShortcutsAndProgrammeSummaryKeepExistingToolsAccessible() {
        let app=XCUIApplication();app.launch()
        XCTAssertTrue(app.staticTexts["Aujourd’hui"].waitForExistence(timeout:15))
        XCTAssertTrue(app.buttons["Réglages"].exists)
        app.buttons["Voir la semaine"].tap()
        XCTAssertTrue(app.navigationBars["Mon planning"].waitForExistence(timeout:8))
        app.buttons["Accueil"].tap()
        app.buttons["Signets"].tap()
        XCTAssertTrue(app.navigationBars["Mes signets"].waitForExistence(timeout:8))
    }
    func testIntensiveWizardUsesPagesAndMicrophoneStaysAvailable() {
        let app=XCUIApplication();app.launchArguments=["--uitest-programme"];app.launch()
        let configure=app.buttons["Configurer mon programme"]
        XCTAssertTrue(configure.waitForExistence(timeout:15));configure.tap()
        let next=app.buttons["programme-continue"]
        XCTAssertTrue(next.waitForExistence(timeout:10))
        app.buttons["knowledge-chapter-1"].tap()
        let verse=app.switches["known-verse-1:1"]
        XCTAssertTrue(verse.waitForExistence(timeout:5))
        if (verse.value as? String) != "1" {verse.coordinate(withNormalizedOffset:CGVector(dx:0.93,dy:0.5)).tap()}
        XCTAssertEqual(verse.value as? String,"1")
        app.buttons["Terminer"].tap()
        let known=app.staticTexts["programme-known-verse-count"]
        XCTAssertTrue(known.waitForExistence(timeout:5));XCTAssertTrue(known.label.hasPrefix("1 /"),known.label)
        next.tap();next.tap()
        let intensive=app.buttons["rhythm-Intensif"]
        XCTAssertTrue(intensive.waitForExistence(timeout:5));intensive.tap()
        XCTAssertTrue(app.staticTexts["Intensif est toujours calculé en pages réelles du moushaf."].exists)
        next.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label CONTAINS %@","page par séance")).firstMatch.waitForExistence(timeout:5))
        next.tap()
        XCTAssertTrue(configure.waitForExistence(timeout:5))
        let acquired=app.staticTexts["programme-acquired-summary"]
        XCTAssertTrue(acquired.waitForExistence(timeout:5));XCTAssertTrue(acquired.label.hasPrefix("1 /"),acquired.label)
        app.terminate();app.launchArguments=["--uitest-page-2","--uitest-deny-microphone"];app.launch()
        let mic=app.buttons["reader-microphone"]
        XCTAssertTrue(mic.waitForExistence(timeout:10));app.buttons["reader-toggle-controls"].tap();XCTAssertTrue(app.buttons["Menu de lecture"].exists)
        mic.tap()
        XCTAssertFalse(app.buttons["Commencer sur cet iPhone"].exists)
        XCTAssertTrue(app.buttons["Menu de lecture"].exists)
        app.buttons["reader-toggle-controls"].tap()
        XCTAssertTrue(app.buttons["Menu de lecture"].exists)
    }
    func testDirectSadiTafsirUsesRequestedVerse() {
        for flag in ["--uitest-sadi-verse"] {
            let app=XCUIApplication();app.launchArguments=[flag];app.launch()
            XCTAssertTrue(app.staticTexts["Qaf · 36"].waitForExistence(timeout:15))
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label BEGINSWITH %@","Verset 36 ·")).firstMatch.waitForExistence(timeout:10))
            XCTAssertFalse(app.staticTexts["Al-Fatihah · 1"].exists)
            app.terminate()
        }
    }
    func testCompletingLearningSessionKeepsResultVisibleUntilDismissed() {
        let app=XCUIApplication();app.launchArguments=["--uitest-programme","--uitest-learning-bilan"];app.launch()
        let complete=app.buttons.containing(NSPredicate(format:"label CONTAINS %@","Terminer la séance")).firstMatch
        XCTAssertTrue(complete.waitForExistence(timeout:20));complete.tap()
        XCTAssertTrue(app.staticTexts["Séance terminée"].waitForExistence(timeout:10))
        let attachment=XCTAttachment(screenshot:app.screenshot());attachment.name="Bilan-seance";attachment.lifetime = .keepAlways;add(attachment)
        let back=app.buttons["Retour au programme"]
        XCTAssertTrue(back.exists);back.tap()
        XCTAssertTrue(app.navigationBars["Mon programme"].waitForExistence(timeout:5))
    }
    func testLongPressOpensVerseTafsirAndReturnsToSameZoom() {
        let app=XCUIApplication();app.launchArguments=["--uitest-page-2"];app.launch()
        let word=app.buttons["quran-word-2:3:1"]
        XCTAssertTrue(word.waitForExistence(timeout:15))
        let scroll=app.scrollViews["mushaf-scroll"]
        if scroll.exists { scroll.pinch(withScale:1.15,velocity:1) }
        let before=word.frame
        word.press(forDuration:0.6)
        let tafsir=app.buttons["Lire le Tafsir"]
        XCTAssertTrue(tafsir.waitForExistence(timeout:5));tafsir.tap()
        let back=app.buttons["Revenir au moushaf"]
        XCTAssertTrue(back.waitForExistence(timeout:10))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label BEGINSWITH %@","Verset 3 ·")).firstMatch.waitForExistence(timeout:10))
        back.tap()
        let cancel=app.buttons["Annuler"].firstMatch
        if cancel.waitForExistence(timeout:5) { cancel.tap() }
        XCTAssertTrue(word.waitForExistence(timeout:5))
        XCTAssertEqual(word.frame.width,before.width,accuracy:3,"Tafsir must preserve the reader’s zoom")
        let attachment=XCTAttachment(screenshot:app.screenshot());attachment.name="Retour-du-Tafsir";attachment.lifetime = .keepAlways;add(attachment)
    }
    func testShortTapShowsRealTranslationInsteadOfAnnotationPalette() {
        let app=XCUIApplication();app.launchArguments=["--uitest-page-523"];app.launch()
        let word=app.buttons["quran-word-52:1:1"]
        XCTAssertTrue(word.waitForExistence(timeout:15));word.tap()
        XCTAssertTrue(app.staticTexts["52:1"].waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["Lire le Tafsir"].exists,"Short tap must not trigger the annotation editor")
        XCTAssertTrue(app.buttons["Tafsir"].exists)
    }
    func testRemovingHighlightThenSavingAndRelaunchingKeepsItRemoved() {
        let app=XCUIApplication();app.launchArguments=["--uitest-page-2"];app.launch()
        let word=app.buttons["quran-word-2:3:1"]
        XCTAssertTrue(word.waitForExistence(timeout:15));word.press(forDuration:0.6)
        let note=app.textViews["Ma note"]
        let expectedNote="Note conservée après suppression"
        for _ in 0..<4 {if note.isHittable {break};app.swipeUp()}
        XCTAssertTrue(note.waitForExistence(timeout:5));note.tap();note.typeText(expectedNote)
        assertNoteText(note,expectedNote,stage:"Before saving")
        app.buttons["Enregistrer"].tap()
        XCTAssertTrue(word.waitForExistence(timeout:5));XCTAssertEqual(word.value as? String,"Surlignage personnel")
        word.press(forDuration:0.6)
        XCTAssertTrue(note.waitForExistence(timeout:5))
        assertNoteText(note,expectedNote,stage:"After the first save, before erasing")
        let erase=app.buttons["Retirer le surlignage"]
        for _ in 0..<4 {if erase.isHittable {break};app.swipeUp()}
        XCTAssertTrue(erase.isHittable);erase.tap();app.buttons["Enregistrer"].tap()
        XCTAssertTrue(word.waitForExistence(timeout:5));XCTAssertEqual(word.value as? String,"Sans surlignage personnel")
        app.terminate();app.launch()
        XCTAssertTrue(word.waitForExistence(timeout:15));XCTAssertEqual(word.value as? String,"Sans surlignage personnel")
        word.press(forDuration:0.6)
        XCTAssertTrue(note.waitForExistence(timeout:5))
        assertNoteText(note,expectedNote,stage:"After highlight removal and relaunch")
        app.buttons["Annuler"].firstMatch.tap()
    }
    func testTranslationIconOpensBottomPanelAndCrossesPageBoundary() {
        let app=XCUIApplication();app.launchArguments=["--uitest-page-517"];app.launch()
        let icon=app.buttons["reader-show-translation"]
        XCTAssertTrue(icon.waitForExistence(timeout:15));icon.tap()
        let reference=app.staticTexts["49:12"]
        let close=app.buttons["Fermer la traduction"]
        XCTAssertTrue(reference.waitForExistence(timeout:5))
        XCTAssertTrue(close.exists)
        XCTAssertGreaterThan(reference.frame.minY,app.frame.height*0.70)
        XCTAssertGreaterThan(close.frame.minY,app.frame.height*0.70)
        app.buttons["Verset précédent"].tap()
        XCTAssertTrue(app.staticTexts["49:11"].waitForExistence(timeout:8))
        app.buttons["Verset suivant"].tap()
        XCTAssertTrue(app.staticTexts["49:12"].waitForExistence(timeout:8))
        app.buttons["Fermer la traduction"].tap()
        XCTAssertTrue(app.buttons["reader-microphone"].waitForExistence(timeout:5))
    }
    func testManualValidationWorksWithoutMicrophoneAndReturnsHome() {
        let app=XCUIApplication();app.launchArguments=["--uitest-page-523","--uitest-deny-microphone"];app.launch()
        let menu=app.buttons["Menu de lecture"]
        XCTAssertTrue(app.buttons["quran-word-51:52:1"].waitForExistence(timeout:15))
        app.buttons["quran-word-51:55:1"].tap()
        XCTAssertTrue(app.staticTexts["51:55"].waitForExistence(timeout:5))
        let translationImage=XCTAttachment(screenshot:app.screenshot());translationImage.name="Traduction-mot";translationImage.lifetime = .keepAlways;add(translationImage)
        XCTAssertTrue(menu.isHittable);menu.tap()
        XCTAssertFalse(app.buttons["Valider la page"].exists)
        let menuImage=XCTAttachment(screenshot:app.screenshot());menuImage.name="Menu-lecture";menuImage.lifetime = .keepAlways;add(menuImage)
        app.buttons["Valider mon apprentissage"].tap()
        XCTAssertTrue(app.segmentedControls["manual-scope"].waitForExistence(timeout:8))
        app.segmentedControls["manual-scope"].buttons["Versets"].tap()
        XCTAssertTrue(app.buttons["manual-verse-51:1"].waitForExistence(timeout:5))
        let scopeImage=XCTAttachment(screenshot:app.screenshot());scopeImage.name="Validation-versets";scopeImage.lifetime = .keepAlways;add(scopeImage)
        app.segmentedControls["manual-scope"].buttons["Une page"].tap()
        let save=app.buttons["manual-validation-save"]
        for _ in 0..<8 {if save.isHittable {break};app.swipeUp()}
        XCTAssertTrue(save.isHittable);save.tap()
        XCTAssertTrue(menu.waitForExistence(timeout:8));menu.tap();app.buttons["Revenir à l’accueil"].tap()
        XCTAssertTrue(app.buttons["Réglages"].waitForExistence(timeout:8))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label CONTAINS %@","Verset 55 · p. 523")).firstMatch.waitForExistence(timeout:5))
    }
    func testEyeHidesWordsButKeepsMarkersAndHeader() {
        let app=XCUIApplication();app.launchArguments=["--uitest-page-2"];app.launch()
        let word=app.buttons["quran-word-2:3:1"]
        XCTAssertTrue(word.waitForExistence(timeout:15));app.buttons["reader-toggle-controls"].tap()
        XCTAssertTrue(word.label.hasPrefix("Mot masqué"))
        XCTAssertTrue(app.buttons["Menu de lecture"].exists)
        app.buttons["reader-toggle-controls"].tap()
        XCTAssertFalse(word.label.hasPrefix("Mot masqué"))
    }
    private func assertNoteText(_ note:XCUIElement,_ expected:String,stage:String,file:StaticString=#filePath,line:UInt=#line) {
        // SwiftUI can expose the editor before its restored binding reaches AX.
        // Wait for the complete value, not just for the control to exist.
        let value=XCTNSPredicateExpectation(predicate:NSPredicate { object,_ in
            guard let actual=(object as? XCUIElement)?.value as? String else {return false}
            return actual.precomposedStringWithCanonicalMapping == expected.precomposedStringWithCanonicalMapping
        },object:note)
        let result=XCTWaiter.wait(for:[value],timeout:5)
        if result != .completed {let attachment=XCTAttachment(screenshot:XCUIApplication().screenshot());attachment.name="Note-\(stage)";attachment.lifetime = .keepAlways;add(attachment)}
        let scalars=(note.value as? String)?.unicodeScalars.map {String($0.value,radix:16)} ?? []
        XCTAssertEqual(result,.completed,"\(stage): expected \(expected), actual \(String(describing:note.value)); scalars \(scalars)",file:file,line:line)
    }
}
