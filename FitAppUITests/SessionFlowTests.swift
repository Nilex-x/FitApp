import XCTest

final class SessionFlowTests: XCTestCase {
    @MainActor
    func testSeanceCompleteAbandonEtSuppression() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-quickEntry", "YES"]
        app.launch()
        snapshot(app, "1-aujourdhui")

        // Aujourd'hui peut être un jour de repos : on passe par le menu.
        startPush(app)
        app.buttons["Plus lourd"].firstMatch.tap()
        snapshot(app, "2-seance")
        app.buttons["Valider la série 1"].firstMatch.tap()
        allowNotificationsIfAsked()
        XCTAssertTrue(app.buttons["+15 s"].waitForExistence(timeout: 5))
        app.buttons["+15 s"].tap()
        snapshot(app, "3-repos")

        // Live Activity : visible hors de l'app.
        XCUIDevice.shared.press(.home)
        sleep(3)
        snapshot(XCUIScreen.main, "7-ile")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.035)).press(forDuration: 1.5)
        sleep(2)
        snapshot(XCUIScreen.main, "8-ile-ouverte")
        // Les boutons de l'île agissent sur le chrono de l'app.
        springboard.buttons["+15 s"].tap()
        sleep(2)
        snapshot(XCUIScreen.main, "9-apres-15s")
        // L’île peut rester ouverte après l’ajustement. Un appui long la refermerait.
        if !springboard.buttons["Passer"].exists || !springboard.buttons["Passer"].isHittable {
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.035)).press(forDuration: 1.5)
        }
        XCTAssertTrue(springboard.buttons["Passer"].waitForExistence(timeout: 5))
        springboard.buttons["Passer"].tap()
        sleep(2)
        app.activate()
        XCTAssertTrue(app.buttons["Plus lourd"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["+15 s"].waitForNonExistence(timeout: 5), "Le repos aurait dû être passé depuis l'île")

        // La Live Activity doit revenir au repos suivant.
        app.buttons["Valider la série 2"].firstMatch.tap()
        XCTAssertTrue(app.buttons["+15 s"].waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        sleep(3)
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.035)).press(forDuration: 1.5)
        XCTAssertTrue(springboard.buttons["Passer"].waitForExistence(timeout: 5), "Pas de Live Activity au 2e repos")
        springboard.buttons["Passer"].tap()
        sleep(2)
        app.activate()
        XCTAssertTrue(app.buttons["Plus lourd"].firstMatch.waitForExistence(timeout: 5))

        app.swipeUp(velocity: .fast)
        let finish = app.buttons["Terminer la séance"]
        while !finish.isHittable { app.swipeUp(velocity: .fast) }
        finish.tap()
        app.buttons["Correct"].tap()
        snapshot(app, "4-bilan")
        app.buttons["Enregistrer"].tap()
        XCTAssertTrue(app.navigationBars["Aujourd'hui"].waitForExistence(timeout: 5))

        // Abandon d'une séance.
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        startPush(app)
        app.buttons["Abandonner"].firstMatch.tap()
        app.buttons.matching(identifier: "Abandonner").element(boundBy: 1).tap()

        // Suppression depuis le carnet, sous le calendrier.
        openCalendar(app)
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS '2 séries'")).firstMatch
        XCTAssertTrue(scrollTo(row, app))
        row.tap()
        app.buttons["Mettre à la corbeille"].tap()
        app.sheets.buttons["Mettre à la corbeille"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Calendrier"].waitForExistence(timeout: 5))

        app.tabBars.buttons["Programmes"].tap()
        snapshot(app, "5-programmes")
        app.staticTexts["Pull"].firstMatch.tap()
        snapshot(app, "6-editeur")
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    func testSaisieDeLaChargeAuClavier() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-quickEntry", "YES"]
        app.launch()
        startPush(app)
        let fields = app.textFields.matching(NSPredicate(format: "label BEGINSWITH 'Charge en kg'"))
        // Champs 0 à 2 : premier exercice ; 3 à 5 : deuxième.
        fields.element(boundBy: 3).tap()
        fields.element(boundBy: 3).typeText("20")
        // Validation directe, clavier encore ouvert.
        app.buttons.matching(identifier: "Valider la série 1").element(boundBy: 1).tap()
        allowNotificationsIfAsked()
        XCTAssertTrue(app.buttons["Passer"].waitForExistence(timeout: 5))
        app.buttons["Passer"].tap()
        XCTAssertTrue(app.buttons["Série 1 faite"].waitForExistence(timeout: 5))
        for index in 3...5 { XCTAssertEqual(fields.element(boundBy: index).value as? String, "20", "champ \(index)") }
        XCTAssertEqual(fields.element(boundBy: 0).value as? String, "kg")

        // D'un champ à l'autre sans fermer le clavier.
        fields.element(boundBy: 0).tap()
        fields.element(boundBy: 0).typeText("60")
        fields.element(boundBy: 1).tap()
        XCTAssertEqual(fields.element(boundBy: 0).value as? String, "60")
        XCTAssertEqual(fields.element(boundBy: 2).value as? String, "60")
        snapshot(app, "clavier")

        // Les répétitions se tapent aussi : la frappe remplace l'ancienne valeur.
        let reps = app.textFields.matching(NSPredicate(format: "label BEGINSWITH 'Répétitions'")).element(boundBy: 1)
        reps.tap()
        sleep(1)
        reps.typeText("11")
        app.buttons["OK"].tap()
        XCTAssertEqual(reps.value as? String, "11")
    }

    @MainActor
    func testEchauffementEnUnGeste() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-quickEntry", "YES"]
        app.launch()
        startPush(app, guided: true)
        let ramp = app.buttons["Ajouter l'échauffement (40 · 60 · 80 %)"]
        XCTAssertFalse(ramp.exists, "Sans charge, rien à calculer")
        let weight = app.textFields["kg"].firstMatch
        weight.tap()
        weight.typeText("80")
        app.buttons["OK"].tap()
        XCTAssertTrue(scrollTo(ramp, app))
        ramp.tap()
        XCTAssertTrue(app.staticTexts["Échauffement"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["Répétitions réussies"].value as? String, "8")
        snapshot(app, "echauffement-guide")
    }

    @MainActor
    func testReprendreAvecProgression() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-quickEntry", "YES"]
        app.launch()
        startPush(app)
        app.buttons["Valider la série 1"].firstMatch.tap()
        allowNotificationsIfAsked()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
        app.buttons["Pause"].tap()
        XCTAssertTrue(app.staticTexts["En pause"].waitForExistence(timeout: 5))
        app.buttons["Passer"].tap()
        XCTAssertFalse(app.staticTexts["Repos terminé"].waitForExistence(timeout: 2))
        app.buttons["Fermer"].tap()
        let resume = app.buttons["Reprendre"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["1 série validée sur 20"].exists)
        snapshot(app, "reprise")
        resume.tap()
        app.buttons["Liste"].tap()
        XCTAssertTrue(app.buttons["Série 1 faite"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testSerieGuideeEtEchec() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-quickEntry", "NO"]
        app.launch()
        startPush(app, guided: true)
        snapshot(app, "guide")
        let options = app.buttons["Options de la série"]
        XCTAssertTrue(scrollTo(options, app))
        options.tap()
        let count = app.buttons["Compter depuis la première rep"]
        XCTAssertTrue(scrollTo(count, app))
        count.tap()
        app.buttons["Répétition faite  +1"].tap()
        app.buttons["Difficile"].tap()
        app.switches["Échec musculaire"].firstMatch.tap()
        let done = app.buttons["Série terminée"]
        XCTAssertTrue(scrollTo(done, app))
        snapshot(app, "effort")
        done.tap()
        XCTAssertTrue(app.buttons["Passer"].waitForExistence(timeout: 5))
        snapshot(app, "repos-guide")
        for _ in 0..<8 where app.buttons["-15 s"].exists { app.buttons["-15 s"].tap() }
        XCTAssertTrue(app.staticTexts["Repos terminé"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Série 2 sur 3"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Série terminée"].exists)
        let finish = app.buttons["Terminer la séance"]
        XCTAssertTrue(scrollTo(finish, app))
        finish.tap()
        XCTAssertTrue(app.staticTexts["Série 1 · 2 reps · Difficile · Échec musculaire"].waitForExistence(timeout: 5))
        snapshot(app, "bilan-guide")
    }

    @MainActor
    func testSerieValidableSansDifficulteParDefaut() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest"]
        app.launch()
        startPush(app, guided: true)
        XCTAssertTrue(app.buttons["Comment faire"].exists)
        XCTAssertFalse(app.buttons["Difficile"].exists)
        snapshot(app, "guide-epure")
        app.buttons["Série terminée"].tap()
        XCTAssertTrue(app.buttons["Passer"].waitForExistence(timeout: 5))
        app.buttons["Passer"].tap()
    }

    @MainActor
    func testSaisieRapideAnnulationEtExerciceAjoute() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-quickEntry", "YES"]
        app.launch()
        startPush(app, guided: true)
        app.buttons["Série terminée"].tap()
        XCTAssertTrue(app.buttons["Passer"].waitForExistence(timeout: 5))
        app.buttons["Passer"].tap()
        XCTAssertTrue(app.staticTexts["Série 2 sur 3"].waitForExistence(timeout: 5))
        app.buttons["Annuler la série"].tap()
        XCTAssertTrue(app.staticTexts["Série 1 sur 3"].waitForExistence(timeout: 5))
        app.buttons["Rétablir"].tap()
        XCTAssertTrue(app.staticTexts["Série 2 sur 3"].waitForExistence(timeout: 5))
        snapshot(app, "saisie-rapide")

        app.buttons["Options"].tap()
        app.buttons["Organiser la séance"].tap()
        let add = app.buttons["Ajouter un exercice"]
        XCTAssertTrue(scrollTo(add, app))
        snapshot(app, "organiser")
        add.tap()
        app.buttons["Développé couché barre"].firstMatch.tap()
        app.buttons["OK"].tap()
        XCTAssertTrue(app.staticTexts["1 série validée sur 23"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testDifficulteEnListeEtReposConserve() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-quickEntry", "NO"]
        app.launch()
        startPush(app)
        app.buttons["Valider la série 1"].firstMatch.tap()
        XCTAssertFalse(app.buttons["Série 1 faite"].exists)
        app.buttons["Modéré"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
        app.buttons["Pause"].tap()
        XCTAssertTrue(app.staticTexts["En pause"].waitForExistence(timeout: 5))
        // Feuille de repos rabattue, sans arrêter le chrono.
        app.staticTexts["En pause"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05,
                   thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
        XCTAssertTrue(app.buttons["Passer"].waitForNonExistence(timeout: 5), "La feuille de repos reste ouverte")
        app.buttons["Valider la série 2"].firstMatch.tap()
        app.buttons["Facile"].tap()
        XCTAssertTrue(app.buttons["Série 2 faite"].waitForExistence(timeout: 5))
        // Un repos relancé ne serait plus en pause, et sa feuille se rouvrirait.
        XCTAssertFalse(app.buttons["Passer"].waitForExistence(timeout: 2))
        app.buttons.containing(NSPredicate(format: "label CONTAINS 'Repos'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["En pause"].waitForExistence(timeout: 5))
        // Le chrono est mémorisé d'un lancement à l'autre : ne pas le laisser aux tests suivants.
        app.buttons["Passer"].tap()
    }

    @MainActor
    func testAnnulerUneSeriePuisEnregistrer() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-quickEntry", "YES"]
        app.launch()
        startPush(app, guided: true)
        for _ in 0..<2 {
            app.buttons["Série terminée"].tap()
            XCTAssertTrue(app.buttons["Passer"].waitForExistence(timeout: 5))
            app.buttons["Passer"].tap()
        }
        app.buttons["Annuler la série"].tap()
        XCTAssertTrue(app.staticTexts["Série 2 sur 3"].waitForExistence(timeout: 5))
        let finish = app.buttons["Terminer la séance"]
        XCTAssertTrue(scrollTo(finish, app))
        finish.tap()
        app.buttons["Enregistrer"].tap()
        // La série annulée est supprimée à la clôture : l'écran doit se fermer sans planter.
        XCTAssertTrue(app.navigationBars["Aujourd'hui"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(scrollTo(app.buttons.containing(NSPredicate(format: "label CONTAINS '1 série'")).firstMatch, app))
    }

    @MainActor
    func testRecommandationEchauffementEtComparaison() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-quickEntry", "YES"]
        app.launch()
        for round in 0..<2 {
            startPush(app, guided: true)
            if round == 1 {
                XCTAssertTrue(app.buttons["Pourquoi ?"].firstMatch.waitForExistence(timeout: 5))
                app.buttons["Pourquoi ?"].firstMatch.tap()
                sleep(2)
                snapshot(app, "20-recommandation")
                // Détail ouvert, les actions du conseil peuvent passer sous le bouton de validation.
                app.swipeUp()
                snapshot(app, "20-actions")
                app.buttons["Ignorer"].tap()
                XCTAssertTrue(app.buttons["Ignorer"].waitForNonExistence(timeout: 5))
                app.buttons["Liste"].tap()
                app.buttons["Modifier Développé couché barre"].tap()
                app.buttons["Ajouter un échauffement"].tap()
                XCTAssertTrue(app.buttons["Valider l’échauffement"].waitForExistence(timeout: 5))
                snapshot(app, "21-echauffement")
                app.buttons["Guidé"].tap()
            } else {
                app.buttons["Plus lourd"].firstMatch.tap()
            }
            // L'échauffement ajouté au second passage est la première série proposée.
            app.buttons["Série terminée"].tap()
            XCTAssertTrue(app.buttons["Passer"].waitForExistence(timeout: 5))
            app.buttons["Passer"].tap()
            if round == 1 {
                app.buttons["Série terminée"].tap()
                XCTAssertTrue(app.buttons["Passer"].waitForExistence(timeout: 5))
                app.buttons["Passer"].tap()
            }
            let finish = app.buttons["Terminer la séance"]
            XCTAssertTrue(scrollTo(finish, app))
            finish.tap()
            app.buttons["Enregistrer"].tap()
            XCTAssertTrue(app.navigationBars["Aujourd'hui"].waitForExistence(timeout: 5))
        }
        snapshot(app, "22-accueil")
        app.tabBars.buttons["Progrès"].tap()
        app.segmentedControls.buttons["Exercices"].tap()
        app.staticTexts["Développé couché barre"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Charge max"].waitForExistence(timeout: 5))
        snapshot(app, "23-records")
        let compare = app.buttons["Comparer deux séances"]
        XCTAssertTrue(scrollTo(compare, app))
        compare.tap()
        XCTAssertTrue(app.navigationBars["Comparer"].waitForExistence(timeout: 5))
        snapshot(app, "24-comparaison")
    }

    @MainActor
    private func openCalendar(_ app: XCUIApplication) {
        let week = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Cette semaine'")).firstMatch
        for _ in 0..<5 where !week.isHittable { app.swipeDown() }
        week.tap()
        XCTAssertTrue(app.navigationBars["Calendrier"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTableauDeBordCalendrierEtCarte() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-quickEntry", "YES"]
        app.launch()
        startPush(app, guided: true)
        app.buttons["Plus lourd"].firstMatch.tap()
        app.buttons["Série terminée"].tap()
        XCTAssertTrue(app.buttons["Passer"].waitForExistence(timeout: 5))
        app.buttons["Passer"].tap()
        let finish = app.buttons["Terminer la séance"]
        XCTAssertTrue(scrollTo(finish, app))
        finish.tap()
        app.buttons["Enregistrer"].tap()
        XCTAssertTrue(app.navigationBars["Aujourd'hui"].waitForExistence(timeout: 5))
        snapshot(app, "30-accueil")
        openCalendar(app)
        snapshot(app, "31-calendrier")
        // Le premier jour du mois doit être dans la grille.
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '1 '")).firstMatch.exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.tabBars.buttons["Progrès"].tap()
        XCTAssertTrue(app.staticTexts["Semaine en cours"].waitForExistence(timeout: 5))
        snapshot(app, "32-carte")
        app.buttons["Objectifs"].tap()
        XCTAssertTrue(app.navigationBars["Objectifs"].waitForExistence(timeout: 5))
        snapshot(app, "33-objectifs")
        app.buttons["OK"].tap()
        let chest = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Pectoraux'")).firstMatch
        XCTAssertTrue(scrollTo(chest, app))
        chest.tap()
        XCTAssertTrue(app.navigationBars["Pectoraux"].waitForExistence(timeout: 5))
        snapshot(app, "34-muscle")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.segmentedControls.buttons["Exercices"].tap()
        app.staticTexts["Développé couché barre"].firstMatch.tap()
        XCTAssertTrue(scrollTo(app.staticTexts["Charge la plus lourde"], app))
        app.swipeUp()
        snapshot(app, "35-graphique")
    }

    @MainActor
    func testProgrammesCycleEtAlternatives() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-quickEntry", "YES"]
        app.launch()
        app.tabBars.buttons["Programmes"].tap()
        XCTAssertTrue(app.buttons["Tous les programmes"].waitForExistence(timeout: 5))
        snapshot(app, "40-programme")
        app.buttons.containing(NSPredicate(format: "label CONTAINS 'Pas de cycle'")).firstMatch.tap()
        let stepper = app.steppers.firstMatch
        XCTAssertTrue(stepper.waitForExistence(timeout: 5))
        stepper.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.staticTexts["Durée : 2 semaines"].waitForExistence(timeout: 5))
        snapshot(app, "41-cycle")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["Tous les programmes"].tap()
        app.buttons["Actions de Programme principal"].tap()
        app.buttons["Dupliquer"].tap()
        XCTAssertTrue(app.staticTexts["Programme principal (copie)"].waitForExistence(timeout: 5))
        snapshot(app, "42-programmes")

        app.tabBars.buttons["Aujourd'hui"].tap()
        XCTAssertTrue(app.staticTexts["Cycle · semaine 1 sur 2"].waitForExistence(timeout: 5))
        snapshot(app, "43-accueil")
        startPush(app)
        app.buttons["Modifier Développé couché barre"].tap()
        app.buttons["Alternatives"].tap()
        XCTAssertTrue(app.navigationBars["Alternatives · Pectoraux"].waitForExistence(timeout: 5))
        snapshot(app, "44-alternatives")
    }

    @MainActor
    func testCorrectionCorbeilleEtCopiesLocales() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-quickEntry", "YES", "-backupEvery", "1"]
        app.launch()
        startPush(app)
        app.buttons["Valider la série 1"].firstMatch.tap()
        app.swipeUp(velocity: .fast)
        let finish = app.buttons["Terminer la séance"]
        while !finish.isHittable { app.swipeUp(velocity: .fast) }
        finish.tap()
        app.buttons["Enregistrer"].tap()
        let reminder = app.buttons.containing(NSPredicate(format: "label CONTAINS 'sans export'")).firstMatch
        XCTAssertTrue(reminder.waitForExistence(timeout: 5))
        snapshot(app, "50-rappel")

        let last = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Dernière séance'")).firstMatch
        XCTAssertTrue(scrollTo(last, app))
        last.tap()
        app.buttons["Corriger"].tap()
        XCTAssertTrue(app.navigationBars["Corriger"].waitForExistence(timeout: 5))
        snapshot(app, "51-correction")
        app.buttons["Enregistrer"].tap()
        let remove = app.buttons["Mettre à la corbeille"]
        XCTAssertTrue(scrollTo(remove, app))
        remove.tap()
        app.sheets.buttons["Mettre à la corbeille"].firstMatch.tap()

        app.buttons["Sauvegarde"].tap()
        let trash = app.buttons["Corbeille"]
        XCTAssertTrue(scrollTo(trash, app))
        snapshot(app, "52-sauvegarde")
        trash.tap()
        XCTAssertTrue(app.buttons["Restaurer"].waitForExistence(timeout: 5))
        snapshot(app, "53-corbeille")
        app.buttons["Restaurer"].tap()
        XCTAssertTrue(app.staticTexts["La corbeille est vide."].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["Copies locales"].tap()
        let copy = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Après séance'")).firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        copy.tap()
        XCTAssertTrue(app.buttons["Annuler"].waitForExistence(timeout: 5))
        snapshot(app, "54-apercu")
    }

    @MainActor
    func testCoachBilanEtSeanceAdaptee() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-quickEntry", "YES"]
        app.launch()
        app.tabBars.buttons["Coach"].tap()
        XCTAssertTrue(app.buttons["Mes derniers records"].waitForExistence(timeout: 5))
        snapshot(app, "60-coach")
        app.buttons["Quels muscles je néglige ?"].tap()
        XCTAssertTrue(app.buttons["D’où ça vient ?"].firstMatch.waitForExistence(timeout: 5))
        snapshot(app, "61-muscles")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["Voir le bilan"].tap()
        XCTAssertTrue(app.buttons["Semaine d’avant"].waitForExistence(timeout: 5))
        snapshot(app, "62-bilan")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let adapt = app.buttons["Moins de temps ou matériel pris"]
        XCTAssertTrue(scrollTo(adapt, app))
        adapt.tap()
        let propose = app.buttons["Proposer une version"]
        XCTAssertTrue(scrollTo(propose, app))
        propose.tap()
        let start = app.buttons["Démarrer cette version"]
        XCTAssertTrue(scrollTo(start, app))
        snapshot(app, "63-proposition")
        start.tap()
        XCTAssertTrue(app.buttons["Série terminée"].waitForExistence(timeout: 5))
        snapshot(app, "64-seance")
    }

    @MainActor
    private func startPush(_ app: XCUIApplication, guided: Bool = false) {
        let menu = app.buttons["Faire une autre séance"]
        XCTAssertTrue(scrollTo(menu, app))
        menu.tap()
        app.buttons["Push"].firstMatch.tap()
        allowNotificationsIfAsked()
        if !guided { app.buttons["Liste"].tap() }
        XCTAssertTrue(app.buttons["Plus lourd"].firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    private func scrollTo(_ element: XCUIElement, _ app: XCUIApplication) -> Bool {
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp() }
        return element.exists
    }

    @MainActor
    private func allowNotificationsIfAsked() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["Autoriser", "Allow"] where springboard.buttons[label].waitForExistence(timeout: 1) {
            springboard.buttons[label].tap()
            return
        }
    }

    @MainActor
    private func snapshot(_ app: any XCUIScreenshotProviding, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
