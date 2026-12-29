import XCTest

final class ReaderJourneyTests:XCTestCase {
    func testVerificationActionsAndNotesScreen() {
        let app=XCUIApplication()
        app.launchArguments=["--uitest-screen-VerifyClip"]
        app.launch()
        let later=app.buttons["Vérifier plus tard"]
        XCTAssertTrue(later.waitForExistence(timeout:35))
        for _ in 0..<3 {if later.isHittable {break};app.swipeUp()}
        let view=XCTAttachment(screenshot:app.screenshot());view.name="Tilawa-Verification";view.lifetime = .keepAlways;add(view)
        later.tap()
        XCTAssertTrue(app.staticTexts["Doute 1 sur 1"].waitForExistence(timeout:12))
        app.buttons["Confirmer l’erreur"].tap()
        XCTAssertTrue(app.buttons["Oubli"].waitForExistence(timeout:8))
        app.buttons["Oubli"].tap()
        app.buttons["Confirmer et annoter"].tap()
        XCTAssertTrue(app.buttons["Reprendre ma récitation"].exists)
        app.terminate()
        app.launchArguments=["--uitest-screen-NotesList"]
        app.launch()
        XCTAssertTrue(app.navigationBars["Mes annotations"].waitForExistence(timeout:25))
        let review=app.buttons.matching(NSPredicate(format:"label CONTAINS %@", "Réviser mes erreurs")).firstMatch
        XCTAssertTrue(review.waitForExistence(timeout:15))
        let notes=XCTAttachment(screenshot:app.screenshot());notes.name="Tilawa-Notes";notes.lifetime = .keepAlways;add(notes)
    }
    func testMadina282OriginalAndRefinedComparison() {
        for refined in [false,true] {
            let app=XCUIApplication();app.launchArguments=["--uitest-page-282","-madina1405","YES","-madinaLightInk.v1",refined ? "YES" : "NO"];app.launch()
            XCTAssertTrue(app.buttons["quran-word-17:1:1"].waitForExistence(timeout:20))
            let screenshot=XCTAttachment(screenshot:app.screenshot());screenshot.name=refined ? "Madina282-affinee" : "Madina282-originale";screenshot.lifetime = .keepAlways;add(screenshot)
            app.terminate()
        }
    }
    func testPlanningChoicesStaySeparate() {
        let app=XCUIApplication();app.launchArguments=["--uitest-screen-PlanningChoices","--uitest-planning-session"];app.launch()
        for (button,title,other) in [("open-learning","Apprendre","Réviser"),("open-review","Réviser","Apprendre")] {
            let item=app.buttons[button]
            XCTAssertTrue(item.waitForExistence(timeout:30));item.tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout:10))
            XCTAssertTrue(app.descendants(matching:.any)[title=="Réviser" ? "daily-revision-card" : "heading-Apprendre"].firstMatch.waitForExistence(timeout:15))
            XCTAssertFalse(app.descendants(matching:.any)[other=="Réviser" ? "daily-revision-card" : "heading-Apprendre"].firstMatch.exists)
            app.buttons["Fermer"].tap()
            XCTAssertTrue(app.navigationBars[title].waitForNonExistence(timeout:10))
        }
    }
    func testPlanningReaderShowsTodaysLearningDate() {
        let app=XCUIApplication();app.launchArguments=["--uitest-screen-Planning","--uitest-planning-session"];app.launch()
        let recite=app.buttons["planning-recite-learning"]
        XCTAssertTrue(recite.waitForExistence(timeout:25));for _ in 0..<4 {if recite.isHittable {break};app.swipeUp()};recite.tap()
        let status=app.staticTexts["page-study-status"]
        XCTAssertTrue(status.waitForExistence(timeout:20))
        let today=XCTNSPredicateExpectation(predicate:NSPredicate(format:"label CONTAINS %@ AND label CONTAINS %@", "aujourd", "hui"),object:status)
        XCTAssertEqual(XCTWaiter.wait(for:[today],timeout:30),.completed,status.debugDescription)
        let screenshot=XCTAttachment(screenshot:app.screenshot());screenshot.name="Lecture-date-du-planning";screenshot.lifetime = .keepAlways;add(screenshot)
    }
    func testIbnKathirDoesNotPretendAnEditionIsBundled() {
        let app=XCUIApplication();app.launchArguments=["--uitest-tafsir"];app.launch()
        let author=app.buttons["tafsir-author-menu"]
        XCTAssertTrue(author.waitForExistence(timeout:20));author.tap()
        app.buttons["Ibn Kathir · édition française importée"].tap()
        XCTAssertTrue(app.buttons["ibn-kathir-import"].waitForExistence(timeout:10))
        XCTAssertFalse(app.staticTexts["imported-tafsir-text"].exists)
        let screenshot=XCTAttachment(screenshot:app.screenshot());screenshot.name="Ibn-Kathir-import-local";screenshot.lifetime = .keepAlways;add(screenshot)
    }
    func testDarkPlanningAndSettingsHaveSemanticSurfaces() {
        for screen in ["Planning","Settings","Progress"] {
            let app=XCUIApplication();app.launchArguments=["--uitest-dark","--uitest-screen-\(screen)","--uitest-demo-data"];app.launch()
            let title=screen=="Planning" ? "Mon planning" : screen=="Settings" ? "Réglages" : "Progrès"
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout:20))
            let screenshot=XCTAttachment(screenshot:app.screenshot());screenshot.name="Sombre-\(screen)";screenshot.lifetime = .keepAlways;add(screenshot)
            app.terminate()
        }
    }
    func testMadina1405TajweedPageTwoUsesCorrectedInk() {
        let app=XCUIApplication();app.launchArguments=["--uitest-page-2","-madina1405","YES"];app.launch()
        XCTAssertTrue(app.buttons["quran-word-2:4:2"].waitForExistence(timeout:20))
        let screenshot=XCTAttachment(screenshot:app.screenshot());screenshot.name="Madina1405-p2-palette-corrigee";screenshot.lifetime = .keepAlways;add(screenshot)
    }
    func testMemoryConfigurationDoesNotOfferTestWithoutLearnedContinuation() {
        let app=XCUIApplication();app.launchArguments=["--uitest-screen-Planning","--uitest-memory-empty"];app.launch()
        let entry=app.buttons["memory-test-entry"]
        XCTAssertTrue(entry.waitForExistence(timeout:20));entry.tap()
        XCTAssertTrue(app.navigationBars["Test de mémorisation"].waitForExistence(timeout:8))
        XCTAssertTrue(app.segmentedControls["memory-question-count"].exists)
        app.segmentedControls["memory-question-count"].buttons["5"].tap()
        let start=app.buttons["memory-test-start"]
        for _ in 0..<4 {if start.isHittable {break};app.swipeUp()}
        XCTAssertTrue(start.exists);XCTAssertFalse(start.isEnabled)
        let screenshot=XCTAttachment(screenshot:app.screenshot());screenshot.name="Test-memorisation-configuration";screenshot.lifetime = .keepAlways;add(screenshot)
    }
    func testMemoryMicrophoneDenialNeverProducesSuccessfulScore() {
        let app=XCUIApplication();app.launchArguments=["--uitest-screen-MemorySetup","--uitest-memory-learned","--uitest-deny-microphone"];app.launch()
        let count=app.segmentedControls["memory-question-count"]
        XCTAssertTrue(count.waitForExistence(timeout:20));count.buttons["5"].tap()
        let start=app.buttons["memory-test-start"]
        for _ in 0..<4 {if start.isHittable {break};app.swipeUp()}
        let enabled=XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:start)
        XCTAssertEqual(XCTWaiter.wait(for:[enabled],timeout:15),.completed);start.tap()
        XCTAssertTrue(app.staticTexts["Prêt à réciter ?"].waitForExistence(timeout:5))
        let countdown=XCTAttachment(screenshot:app.screenshot());countdown.name="Tilawa-Countdown";countdown.lifetime = .keepAlways;add(countdown)
        let microphone=app.buttons["memory-microphone"]
        XCTAssertTrue(microphone.waitForExistence(timeout:15))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label CONTAINS %@","microphone est désactivé")).firstMatch.waitForExistence(timeout:25))
        let screenshot=XCTAttachment(screenshot:app.screenshot());screenshot.name="Test-memorisation-microphone-indisponible";screenshot.lifetime = .keepAlways;add(screenshot)
        for _ in 0..<5 {
            let verify=app.buttons["memory-finish"]
            for _ in 0..<3 {if verify.isHittable {break};app.swipeUp()}
            XCTAssertTrue(verify.waitForExistence(timeout:8));verify.tap()
            let next=app.buttons["Continuer"]
            XCTAssertTrue(next.waitForExistence(timeout:8));next.tap()
        }
        XCTAssertTrue(app.navigationBars["Résultat du test"].waitForExistence(timeout:10))
        XCTAssertTrue(app.staticTexts["5 question(s) à vérifier, exclue(s) du score."].exists)
        XCTAssertFalse(app.staticTexts["100 %"].exists)
    }
    func testLongPressSelectsTouchedWordAndPickerOnlyShowsItsVerse() {
        let app=XCUIApplication();app.launchArguments=["--uitest-page-2"];app.launch()
        let word=app.buttons["quran-word-2:4:2"]
        XCTAssertTrue(word.waitForExistence(timeout:20));word.press(forDuration:0.6)
        let count=app.staticTexts["annotation-selected-count"]
        XCTAssertTrue(count.waitForExistence(timeout:8));XCTAssertEqual(count.label,"1 mot sélectionné")
        app.buttons["Modifier"].tap()
        XCTAssertTrue(app.navigationBars["Mots du verset 2:4"].waitForExistence(timeout:5))
        let picked=app.buttons["annotation-word-2:4:2"],neighbor=app.buttons["annotation-word-2:4:1"]
        XCTAssertEqual(picked.value as? String,"Sélectionné");XCTAssertEqual(neighbor.value as? String,"Non sélectionné")
        XCTAssertFalse(app.buttons["annotation-word-2:3:1"].exists);XCTAssertFalse(app.buttons["annotation-word-2:5:1"].exists)
        neighbor.tap();app.buttons["Terminer"].tap()
        XCTAssertTrue(count.waitForExistence(timeout:5));XCTAssertEqual(count.label,"2 mots sélectionnés")
        app.buttons["Modifier"].tap();neighbor.tap();app.navigationBars["Mots du verset 2:4"].buttons["Annuler"].tap()
        XCTAssertTrue(count.waitForExistence(timeout:5));XCTAssertEqual(count.label,"2 mots sélectionnés","Cancelling the picker must preserve the selection")
        let screen=XCTAttachment(screenshot:app.screenshot());screen.name="Annotation-mots-du-verset";screen.lifetime = .keepAlways;add(screen)
        app.buttons["Annuler"].firstMatch.tap()
    }
    func testVoiceTurnsPagesAfterManualBrowsingAndWithoutWordHighlights() {
        let app=XCUIApplication();app.launchArguments=["--uitest-page-520","--uitest-voice-pagination"];app.launch()
        XCTAssertTrue(app.buttons["quran-word-50:36:1"].waitForExistence(timeout:20))
        turnBook(app,forward:true)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label BEGINSWITH %@","Page 521 ·")).firstMatch.waitForExistence(timeout:8))
        turnBook(app,forward:false)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label BEGINSWITH %@","Page 520 ·")).firstMatch.waitForExistence(timeout:8))
        let next=app.buttons["debug-voice-next-position"]
        next.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label BEGINSWITH %@","Page 521 ·")).firstMatch.waitForExistence(timeout:8))
        XCTAssertTrue(app.buttons["quran-word-51:7:2"].waitForExistence(timeout:8))
        next.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label BEGINSWITH %@","Page 522 ·")).firstMatch.waitForExistence(timeout:8))
        let highlights=app.buttons["debug-voice-highlights"]
        highlights.tap();let disabled=XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@","0"),object:highlights);XCTAssertEqual(XCTWaiter.wait(for:[disabled],timeout:5),.completed)
        next.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label BEGINSWITH %@","Page 523 ·")).firstMatch.waitForExistence(timeout:8))
        XCTAssertTrue(app.buttons["quran-word-51:52:2"].waitForExistence(timeout:8))
        XCTAssertEqual(app.buttons["reader-microphone"].label,"Mettre le micro en pause")
        highlights.tap()
        let screen=XCTAttachment(screenshot:app.screenshot());screen.name="Pagination-suivi-vocal-523";screen.lifetime = .keepAlways;add(screen)
    }
    func testPlanningRecitationOpensEntireQPCPageAndValidatesOnlyScheduledPassage() {
        let app=XCUIApplication();app.launchArguments=["--uitest-screen-Planning","--uitest-planning-session","--uitest-deny-microphone"];app.launch()
        let recite=app.buttons["planning-recite-learning"]
        XCTAssertTrue(recite.waitForExistence(timeout:20));recite.tap()
        XCTAssertTrue(app.buttons["Menu de lecture"].waitForExistence(timeout:20))
        XCTAssertTrue(app.buttons["reader-validation"].exists)
        XCTAssertTrue(app.buttons["quran-word-45:1:1"].waitForExistence(timeout:30))
        XCTAssertTrue(app.buttons["quran-word-45:13:1"].exists,"The full page must include verses outside the four-verse assignment")
        XCTAssertTrue(app.buttons["quran-word-45:13:1"].isHittable)
        XCTAssertFalse(app.buttons["Passer au verset suivant"].exists)
        let screen=XCTAttachment(screenshot:app.screenshot());screen.name="Séance-page-entière-499";screen.lifetime = .keepAlways;add(screen)
        app.buttons["reader-validation"].tap()
        XCTAssertTrue(app.buttons["validation-choose-learning"].waitForExistence(timeout:8));app.buttons["validation-choose-learning"].tap()
        let save=app.buttons["study-session-save"]
        XCTAssertTrue(save.waitForExistence(timeout:8))
        for _ in 0..<4 {if save.isHittable {break};app.swipeUp()}
        save.tap()
        XCTAssertTrue(app.buttons["reader-validation"].waitForExistence(timeout:8))
        app.buttons["Menu de lecture"].tap();app.buttons["Revenir au programme"].tap()
        XCTAssertTrue(app.navigationBars["Mon planning"].waitForExistence(timeout:8))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label BEGINSWITH %@","4 / 4 versets")).firstMatch.waitForExistence(timeout:8))
    }
    func testPlanningDirectValidationAndUndo() {
        let app=XCUIApplication()
        app.launchArguments=["--uitest-screen-Planning","--uitest-planning-session","--uitest-deny-microphone"]
        app.launch()
        let validation=app.buttons["planning-validate-Sabaq-45:1:1"]
        XCTAssertTrue(validation.waitForExistence(timeout:25))
        validation.tap()
        let grade=app.buttons["Bien maîtrisée"]
        XCTAssertTrue(grade.waitForExistence(timeout:8));grade.tap()
        XCTAssertTrue(app.staticTexts["Apprentissage terminé"].waitForExistence(timeout:8))
        let screen=XCTAttachment(screenshot:app.screenshot())
        screen.name="Planning-validation-directe";screen.lifetime = .keepAlways;add(screen)
        validation.tap()
        let undo=app.buttons.matching(NSPredicate(format:"label == %@ AND NOT identifier BEGINSWITH %@", "Annuler la validation","planning-validate-")).firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout:8))
        undo.tap()
        XCTAssertTrue(app.staticTexts["Validation annulée"].firstMatch.waitForExistence(timeout:8))
    }
    func testConsecutivePageTurnsAfterNeighborRefresh() {
        let app=XCUIApplication();app.launchArguments=["--uitest-page-520"];app.launch()
        XCTAssertTrue(app.buttons["quran-word-50:36:1"].waitForExistence(timeout:20))
        var previous=520
        for n in [521,522,523,522,521,520] {
            turnBook(app,forward:n>previous)
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label BEGINSWITH %@","Page \(n) ·")).firstMatch.waitForExistence(timeout:8))
            previous=n
        }
    }
    func testNativeBookCurlMovesInArabicDirectionAndPreservesWordSelectionAndZoom() {
        let app=XCUIApplication();app.launchArguments=["--uitest-page-520"];app.launch()
        XCTAssertTrue(app.buttons["quran-word-50:36:1"].waitForExistence(timeout:20))
        turnBook(app,forward:true)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label BEGINSWITH %@","Page 521 ·")).firstMatch.waitForExistence(timeout:8))
        XCTAssertTrue(app.buttons["quran-word-51:7:1"].waitForExistence(timeout:8))
        turnBook(app,forward:false)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label BEGINSWITH %@","Page 520 ·")).firstMatch.waitForExistence(timeout:8))
        XCTAssertTrue(app.buttons["quran-word-50:36:1"].waitForExistence(timeout:8))
        let scroll=app.scrollViews["mushaf-scroll"].firstMatch
        scroll.pinch(withScale:2,velocity:1)
        scroll.swipeRight()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label BEGINSWITH %@","Page 520 ·")).firstMatch.exists,"Zoomed panning must not turn a page")
        scroll.pinch(withScale:0.5,velocity:-1)
        turnBook(app,forward:true)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label BEGINSWITH %@","Page 521 ·")).firstMatch.waitForExistence(timeout:8))
        let word=app.buttons["quran-word-51:7:1"]
        XCTAssertTrue(word.waitForExistence(timeout:8));word.doubleTap()
        XCTAssertTrue(app.staticTexts["51:7"].waitForExistence(timeout:5))
        let image=XCTAttachment(screenshot:app.screenshot());image.name="Page-tournée-et-traduction";image.lifetime = .keepAlways;add(image)
    }
    private func turnBook(_ app:XCUIApplication,forward:Bool) {
        let left=app.coordinate(withNormalizedOffset:CGVector(dx:0.15,dy:0.45)),right=app.coordinate(withNormalizedOffset:CGVector(dx:0.85,dy:0.45))
        (forward ? left : right).press(forDuration:0.05,thenDragTo:forward ? right : left,withVelocity:.slow,thenHoldForDuration:0.1)
    }
    func testProgrammeProgressRemainsResponsiveWithKnownAmma() {
        let app=XCUIApplication();app.launchArguments=["--uitest-programme-progress"];app.launch()
        XCTAssertTrue(app.staticTexts["programme-learned-lines"].waitForExistence(timeout:20))
        app.buttons["Configurer mon programme"].tap()
        XCTAssertTrue(app.buttons["programme-continue"].waitForExistence(timeout:8))
        app.buttons["Fermer le programme"].tap()
        app.buttons["Accueil"].tap()
        XCTAssertTrue(app.buttons["Réglages"].waitForExistence(timeout:5))
    }
    func testProgressSimplificationAndRecordingsLibrary() {
        let app=XCUIApplication();app.launchArguments=["--uitest-progress"];app.launch()
        XCTAssertTrue(app.navigationBars["Progrès"].waitForExistence(timeout:20))
        let recordings=app.buttons["progress-recordings"]
        for _ in 0..<5 {if recordings.isHittable {break};app.swipeUp()}
        XCTAssertFalse(app.staticTexts["Quiz"].exists)
        XCTAssertFalse(app.staticTexts["Activité · semaine"].exists)
        XCTAssertTrue(recordings.isHittable);recordings.tap()
        XCTAssertTrue(app.navigationBars["Mes récitations enregistrées"].waitForExistence(timeout:8))
        XCTAssertTrue(app.switches["Conserver mes prochaines récitations"].exists)
        let image=XCTAttachment(screenshot:app.screenshot());image.name="Mes-recitations-enregistrees";image.lifetime = .keepAlways;add(image)
    }
    func testMemoryUsesRealMushafAndOnlyRevealsNextVerseOnHint() {
        let app=XCUIApplication();app.launchArguments=["--uitest-screen-MemorySetup","--uitest-memory-learned","--uitest-deny-microphone"];app.launch()
        let start=app.buttons["memory-test-start"]
        XCTAssertTrue(start.waitForExistence(timeout:20))
        for _ in 0..<4 {if start.isHittable {break};app.swipeUp()}
        XCTAssertTrue(start.isEnabled);start.tap()
        XCTAssertTrue(app.buttons["memory-hint"].waitForExistence(timeout:20))
        func visibleVerses()->Set<String> {Set(app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","quran-word-")).allElementsBoundByIndex.map {$0.identifier.split(separator:":").prefix(2).joined(separator:":")})}
        let single=XCTNSPredicateExpectation(predicate:NSPredicate {_ ,_ in visibleVerses().count==1},object:app)
        XCTAssertEqual(XCTWaiter.wait(for:[single],timeout:15),.completed)
        let before=XCTAttachment(screenshot:app.screenshot());before.name="Test-page-reelle-depart";before.lifetime = .keepAlways;add(before)
        app.buttons["memory-hint"].tap()
        let revealed=XCTNSPredicateExpectation(predicate:NSPredicate {_ ,_ in visibleVerses().count==2},object:app)
        XCTAssertEqual(XCTWaiter.wait(for:[revealed],timeout:8),.completed)
        let after=XCTAttachment(screenshot:app.screenshot());after.name="Test-page-reelle-indice";after.lifetime = .keepAlways;add(after)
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
        let complete=app.buttons["learning-session-complete"]
        for _ in 0..<4 {if complete.isHittable {break};app.swipeUp()}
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
    func testFullScreenToggleAndTranslation() {
        let app=XCUIApplication();app.launchArguments=["--uitest-page-523"];app.launch()
        let word=app.buttons["quran-word-52:1:1"]
        XCTAssertTrue(word.waitForExistence(timeout:15))
        let dock=app.buttons["reader-microphone"]
        XCTAssertTrue(dock.waitForExistence(timeout:5))
        let originalFrame=word.frame
        let original=XCTAttachment(screenshot:app.screenshot());original.name="Tilawa-Dock";original.lifetime = .keepAlways;add(original)
        word.tap()
        let hidden=XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:dock)
        XCTAssertEqual(XCTWaiter.wait(for:[hidden],timeout:20),.completed)
        XCTAssertFalse(app.buttons["Menu de lecture"].exists)
        XCTAssertEqual(word.frame.minY,originalFrame.minY,accuracy:0.5)
        XCTAssertEqual(word.frame.height,originalFrame.height,accuracy:0.5)
        let full=XCTAttachment(screenshot:app.screenshot());full.name="Tilawa-Immersive";full.lifetime = .keepAlways;add(full)
        word.tap()
        XCTAssertTrue(dock.waitForExistence(timeout:5))
        word.doubleTap()
        XCTAssertTrue(app.staticTexts["52:1"].waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["Lire le Tafsir"].exists,"Double tap must not trigger the annotation editor")
        XCTAssertTrue(app.buttons["Tafsir"].exists)
    }
    func testRemovingHighlightThenSavingAndRelaunchingKeepsItRemoved() {
        let app=XCUIApplication();app.launchArguments=["--uitest-page-2"];app.launch()
        let word=app.buttons["quran-word-2:3:1"]
        XCTAssertTrue(word.waitForExistence(timeout:15));word.press(forDuration:0.6)
        XCTAssertTrue(app.buttons["Annoter le passage"].waitForExistence(timeout:6));app.buttons["Annoter le passage"].tap()
        let note=app.textViews["Ma note"]
        let expectedNote="Note conservée après suppression"
        for _ in 0..<4 {if note.isHittable {break};app.swipeUp()}
        XCTAssertTrue(note.waitForExistence(timeout:5));note.tap();note.typeText(expectedNote)
        assertNoteText(note,expectedNote,stage:"Before saving")
        app.buttons["Enregistrer"].tap()
        XCTAssertTrue(word.waitForExistence(timeout:5));XCTAssertEqual(word.value as? String,"Surlignage personnel")
        word.press(forDuration:0.6)
        XCTAssertTrue(app.buttons["Annoter le passage"].waitForExistence(timeout:6));app.buttons["Annoter le passage"].tap()
        XCTAssertTrue(note.waitForExistence(timeout:5))
        assertNoteText(note,expectedNote,stage:"After the first save, before erasing")
        let erase=app.buttons["Retirer le surlignage"]
        for _ in 0..<4 {if erase.isHittable {break};app.swipeUp()}
        XCTAssertTrue(erase.isHittable);erase.tap();app.buttons["Enregistrer"].tap()
        XCTAssertTrue(word.waitForExistence(timeout:5));XCTAssertEqual(word.value as? String,"Sans surlignage personnel")
        app.terminate();app.launch()
        XCTAssertTrue(word.waitForExistence(timeout:15));XCTAssertEqual(word.value as? String,"Sans surlignage personnel")
        word.press(forDuration:0.6)
        XCTAssertTrue(app.buttons["Annoter le passage"].waitForExistence(timeout:6));app.buttons["Annoter le passage"].tap()
        XCTAssertTrue(note.waitForExistence(timeout:5))
        assertNoteText(note,expectedNote,stage:"After highlight removal and relaunch")
        app.buttons["Annuler"].firstMatch.tap()
    }
    func testTranslationIconOpensBottomPanelAndCrossesPageBoundary() {
        let app=XCUIApplication();app.launchArguments=["--uitest-page-517"];app.launch()
        XCTAssertTrue(app.buttons["reader-listen"].waitForExistence(timeout:8))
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
        app.buttons["quran-word-51:55:1"].doubleTap()
        XCTAssertTrue(app.staticTexts["51:55"].waitForExistence(timeout:5))
        let translationImage=XCTAttachment(screenshot:app.screenshot());translationImage.name="Traduction-mot";translationImage.lifetime = .keepAlways;add(translationImage)
        XCTAssertTrue(menu.isHittable);menu.tap()
        XCTAssertFalse(app.buttons["Valider la page"].exists)
        let menuImage=XCTAttachment(screenshot:app.screenshot());menuImage.name="Menu-lecture";menuImage.lifetime = .keepAlways;add(menuImage)
        XCTAssertFalse(app.buttons["Valider mon apprentissage"].exists)
        XCTAssertFalse(app.buttons["Valider ma révision"].exists)
        menu.tap();app.buttons["Fermer la traduction"].tap()
        app.buttons["reader-validation"].tap()
        XCTAssertTrue(app.buttons["validation-choose-learning"].waitForExistence(timeout:8));app.buttons["validation-choose-learning"].tap()
        XCTAssertTrue(app.buttons["mastery-Correct"].waitForExistence(timeout:8))
        app.swipeUp();app.buttons["Modifier le passage"].tap()
        XCTAssertTrue(app.segmentedControls["manual-scope"].waitForExistence(timeout:8))
        tapValidationScope("Versets",app:app)
        XCTAssertTrue(app.buttons["manual-verse-51:1"].waitForExistence(timeout:5))
        let scopeImage=XCTAttachment(screenshot:app.screenshot());scopeImage.name="Validation-versets";scopeImage.lifetime = .keepAlways;add(scopeImage)
        tapValidationScope("Une page",app:app)
        let save=app.buttons["manual-validation-save"]
        for _ in 0..<8 {if save.isHittable {break};app.swipeUp()}
        XCTAssertTrue(save.isHittable);save.tap()
        XCTAssertTrue(menu.waitForExistence(timeout:8));menu.tap();app.buttons["Revenir à l’accueil"].tap()
        XCTAssertTrue(app.buttons["Réglages"].waitForExistence(timeout:8))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label CONTAINS %@","Verset 55 · p. 523")).firstMatch.waitForExistence(timeout:5))
    }
    func testValidationUpdatesPageGridAndMonthlySessionHistory() {
        let app=XCUIApplication();app.launchArguments=["--uitest-page-1","--uitest-deny-microphone"];app.launch()
        let check=app.buttons["reader-validation"]
        XCTAssertTrue(check.waitForExistence(timeout:20));check.tap()
        XCTAssertTrue(app.buttons["validation-choose-learning"].waitForExistence(timeout:8));app.buttons["validation-choose-learning"].tap()
        let mastered=app.buttons["mastery-Maîtrisé"]
        XCTAssertTrue(mastered.waitForExistence(timeout:8));mastered.tap()
        let save=app.buttons["manual-validation-save"]
        for _ in 0..<4 {if save.isHittable {break};app.swipeUp()}
        XCTAssertTrue(save.isHittable);save.tap()
        XCTAssertTrue(check.waitForExistence(timeout:8))
        app.buttons["Menu de lecture"].tap();app.buttons["Revenir à l’accueil"].tap()
        app.tabBars.buttons["Progrès"].tap()
        let display=app.segmentedControls["progress-display"]
        XCTAssertTrue(display.waitForExistence(timeout:10));display.buttons["Vue pages"].tap()
        let page=app.buttons["page-mastery-1"]
        XCTAssertTrue(page.waitForExistence(timeout:10));XCTAssertEqual(page.value as? String,"Parfaitement maîtrisée");page.tap()
        XCTAssertTrue(app.navigationBars["Page 1"].waitForExistence(timeout:8))
        XCTAssertTrue(app.staticTexts["Parfaitement maîtrisée"].firstMatch.exists)
        XCTAssertTrue(app.buttons["page-history-open"].exists)
        app.buttons["Fermer"].firstMatch.tap();display.buttons["Calendrier"].tap()
        let formatter=DateFormatter();formatter.dateFormat="yyyy-MM-dd"
        let today=app.buttons["calendar-day-\(formatter.string(from:Date()))"]
        XCTAssertTrue(today.waitForExistence(timeout:8));XCTAssertNotEqual(today.value as? String,"0 séances");today.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","validated-session-")).firstMatch.waitForExistence(timeout:8))
        let image=XCTAttachment(screenshot:app.screenshot());image.name="Calendrier-historique-validation";image.lifetime = .keepAlways;add(image)
    }
    func testEyeHidesWordsButKeepsMarkersAndHeader() {
        let app=XCUIApplication();app.launchArguments=["--uitest-page-2"];app.launch()
        let word=app.buttons["quran-word-2:3:1"]
        XCTAssertTrue(word.waitForExistence(timeout:15));app.buttons["reader-toggle-controls"].tap()
        XCTAssertTrue(word.label.hasPrefix("Mot masqué"))
        let hint=app.buttons["reader-hint"]
        XCTAssertTrue(hint.waitForExistence(timeout:4))
        let hidden=app.buttons.matching(NSPredicate(format:"label BEGINSWITH %@", "Mot masqué"))
        let count=hidden.count
        hint.tap()
        XCTAssertEqual(hidden.count,count-1)
        XCTAssertTrue(app.buttons["Menu de lecture"].exists)
        app.buttons["reader-toggle-controls"].tap()
        XCTAssertFalse(word.label.hasPrefix("Mot masqué"))
    }
    private func tapValidationScope(_ name:String,app:XCUIApplication,file:StaticString=#filePath,line:UInt=#line) {
        let choice=app.segmentedControls["manual-scope"].buttons[name]
        let save=app.buttons["manual-validation-save"]
        for _ in 0..<6 {
            if choice.exists,choice.isHittable,choice.frame.midY<save.frame.minY-10 {break}
            if choice.exists,choice.frame.midY<app.frame.midY {app.swipeDown()} else {app.swipeUp()}
        }
        var previous=CGRect.zero,stableSince=Date()
        let settled=XCTNSPredicateExpectation(predicate:NSPredicate {_,_ in
            guard choice.exists,choice.isHittable else {return false}
            let frame=choice.frame
            if abs(frame.midY-previous.midY)>1 || abs(frame.midX-previous.midX)>1 {previous=frame;stableSince=Date();return false}
            return Date().timeIntervalSince(stableSince)>0.5
        },object:choice)
        // AX navigation-bar frames can include the whole sheet on iOS 26.
        // Geometry is only an animation aid; product assertions below check
        // that verse selection, saving and the restored reading position work.
        _ = XCTWaiter.wait(for:[settled],timeout:2)
        XCTAssertTrue(choice.exists && choice.isHittable,"Scope selector must be reachable",file:file,line:line)
        choice.tap()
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
