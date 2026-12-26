import XCTest

// Ouvre le site public dans Safari et suit le guide d'installation, comme une personne. Une image et l'arbre d'accessibilité à chaque étape.
// Aucun compte, aucune génération : le robot ne touche ni « Valider » ni « Surprends-moi ».
// Le Mac peut être très lent : aucune étape ne compte sur une durée fixe, chacune attend de VOIR ce qu'elle cherche.
@MainActor
final class EssaiUITests: XCTestCase {
    let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
    let bureau = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let debut = Date()
    var numero = 0
    var releve: [String] = []
    var ecran = CGRect.zero
    let systeme27 = (Int(UIDevice.current.systemVersion.split(separator: ".")[0]) ?? 0) >= 27

    // Avant chaque geste, l'outil d'Apple attend jusqu'à une minute que l'écran ne bouge plus. Le guide bouge sans fin : cette attente est
    // retirée (même procédé que WebDriverAgent). Le robot attend déjà lui-même de voir ce qu'il cherche.
    static let sansAttente: Bool = {
        #if canImport(ObjectiveC)
        guard let classe = NSClassFromString("XCUIApplicationProcess") else { return false }
        var fait = false
        let rien1: @convention(block) (AnyObject, Bool) -> Void = { _, _ in }
        let rien2: @convention(block) (AnyObject, Bool, Bool) -> Void = { _, _, _ in }
        if let m = class_getInstanceMethod(classe, NSSelectorFromString("waitForQuiescenceIncludingAnimationsIdle:")) { method_setImplementation(m, imp_implementationWithBlock(rien1)); fait = true }
        if let m = class_getInstanceMethod(classe, NSSelectorFromString("waitForQuiescenceIncludingAnimationsIdle:isPreEvent:")) { method_setImplementation(m, imp_implementationWithBlock(rien2)); fait = true }
        return fait
        #else
        return false
        #endif
    }()

    private func variable(_ nom: String, _ defaut: String) -> String { ProcessInfo.processInfo.environment[nom] ?? defaut }
    lazy var langue = variable("LANGUE_APP", "en")
    lazy var site = variable("SITE", "https://www.fooddashy.com")

    // Mots de l'app, dans la langue de l'app.
    struct Mots { let installer, pret, suivante, carte: String; let onglets: [String] }
    let mots: [String: Mots] = [
        "fr": Mots(installer: "Installer", pret: "Je le fais", suivante: "Étape suivante", carte: "Continuez en bas", onglets: ["Repas", "Analyse", "Chez moi", "Végétarien", "Profil"]),
        "en": Mots(installer: "Install", pret: "I'm ready", suivante: "Next step", carte: "Continue below", onglets: ["Meals", "Analyze", "At home", "Vegetarian", "Profile"]),
        "es": Mots(installer: "Instalar", pret: "Lo hago yo", suivante: "Paso siguiente", carte: "Continúa abajo", onglets: ["Comidas", "Analizar", "En casa", "Vegetariano", "Perfil"]),
        "ar": Mots(installer: "تثبيت", pret: "سأفعلها الآن", suivante: "الخطوة التالية", carte: "تابع في الأسفل", onglets: ["الوجبات", "التحليل", "عندي", "نباتي", "حسابي"]),
    ]
    // Mots de l'iPhone : toutes les langues à la fois, l'iPhone n'en montre qu'une.
    let partager = ["Share", "Partager", "Compartir", "مشاركة"]
    let voirPlus = ["View More", "En voir plus", "En afficher plus", "Voir plus", "Afficher plus", "Ver más", "عرض المزيد"]
    let surEcran = ["Add to Home Screen", "Sur l’écran d’accueil", "Ajouter sur l’écran d’accueil", "Ajouter à l’écran d’accueil", "Añadir a pantalla de inicio", "Agregar a Inicio", "Agregar a pantalla de inicio", "إضافة إلى الصفحة الرئيسية", "إضافة إلى الشاشة الرئيسية"]
    let appWeb = ["Open as Web App", "Ouvrir comme app web", "Ouvrir comme app Web", "Abrir como app web", "فتح كتطبيق ويب"]
    let ajouter = ["Add", "Ajouter", "Añadir", "Agregar", "إضافة"]
    let accueilSafari = ["Continue", "Continuer", "Continuar", "متابعة"]

    // ── Lire l'écran ──
    // Tout l'arbre en une seule lecture. page : l'élément est dans le site ; sinon, il est à Safari ou à l'iPhone. Le guide du site affiche
    // lui aussi « Share » ou « Add » : sans cette séparation, le robot toucherait notre dessin au lieu du vrai bouton.
    enum Zone { case page, telephone }
    struct Vu { let label, id: String; let type: XCUIElement.ElementType; let cadre: CGRect; let page: Bool }

    func vue(_ app: XCUIApplication) -> [Vu] {
        guard app.state != .notRunning else { return [] } // sur un Mac lent, l'état annoncé retarde : « inconnu » alors que Safari est à l'écran
        for essai in 1...3 {
            do {
                var liste: [Vu] = []
                var pile: [(XCUIElementSnapshot, Bool)] = [(try app.snapshot(), false)]
                while let (e, dehors) = pile.popLast() {
                    let page = dehors || e.elementType == .webView
                    liste.append(Vu(label: propre(e.label), id: e.identifier, type: e.elementType, cadre: e.frame, page: page))
                    for enfant in e.children { pile.append((enfant, page)) }
                }
                return liste
            } catch {
                note("lecture de l'écran ratée, essai \(essai) : \(error.localizedDescription)")
                attends(3)
            }
        }
        return []
    }

    // La même chose, lue dans la description complète d'Apple. Plus lent, mais plus sûr pour les fenêtres dessinées par un autre programme : en
    // iOS 26.5, la fenêtre « Ajouter » n'est pas du tout dans la lecture rapide (passage 21).
    static let noms: [String: XCUIElement.ElementType] = ["Button": .button, "Link": .link, "Cell": .cell, "MenuItem": .menuItem, "StaticText": .staticText, "TextField": .textField, "WebView": .webView]
    static let ligneComplete = try! NSRegularExpression(pattern: #"^ *→?([A-Za-z]+)[^{]*\{\{(-?[0-9.]+), (-?[0-9.]+)\}, \{([0-9.]+), ([0-9.]+)\}\}(?:, identifier: '(.*?)')?(?:, label: '(.*?)')?(?:,|$)"#)
    func vueDecrite(_ app: XCUIApplication) -> [Vu] {
        var liste: [Vu] = [], page = -1
        for ligne in app.debugDescription.split(separator: "\n") {
            let l = String(ligne), retrait = l.prefix(while: { $0 == " " }).count
            if page >= 0 && retrait <= page { page = -1 }
            guard let m = Self.ligneComplete.firstMatch(in: l, range: NSRange(l.startIndex..., in: l)) else { continue }
            func groupe(_ i: Int) -> String { Range(m.range(at: i), in: l).map { String(l[$0]) } ?? "" }
            let type = Self.noms[groupe(1)] ?? .other
            if type == .webView && page < 0 { page = retrait }
            let place = CGRect(x: Double(groupe(2)) ?? 0, y: Double(groupe(3)) ?? 0, width: Double(groupe(4)) ?? 0, height: Double(groupe(5)) ?? 0)
            liste.append(Vu(label: propre(groupe(7)), id: groupe(6), type: type, cadre: place, page: page >= 0))
        }
        return liste
    }

    func propre(_ texte: String) -> String {
        texte.replacingOccurrences(of: "\u{00A0}", with: " ").replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func rang(_ v: Vu) -> Int {
        let ordre: [XCUIElement.ElementType] = [.button, .link, .cell, .menuItem, .staticText]
        let dansEcran = v.cadre.midY > 0 && v.cadre.midY < ecran.height && v.cadre.midX > 0 && v.cadre.midX < ecran.width
        return (ordre.firstIndex(of: v.type) ?? ordre.count) + (dansEcran ? 0 : 10)
    }

    func trouve(_ libelles: [String], _ zone: Zone, parmi liste: [Vu], debutSeulement: Bool = false) -> Vu? {
        let voulus = libelles.map(propre)
        let bons = liste.filter { v in
            v.page == (zone == .page) && v.cadre.width > 1 && v.cadre.height > 1
                && (debutSeulement ? voulus.contains { !$0.isEmpty && v.label.hasPrefix($0) } : voulus.contains(v.label))
        }
        return bons.min { rang($0) < rang($1) }
    }

    func cherche(_ libelles: [String], _ zone: Zone, attente: TimeInterval) -> (Vu, XCUIApplication)? {
        let fin = Date().addingTimeInterval(attente)
        var tour = 0
        repeat {
            if let v = trouve(libelles, zone, parmi: vue(safari)) { return (v, safari) }
            if zone == .telephone && tour % 2 == 1, let v = trouve(libelles, zone, parmi: vueDecrite(safari)) { return (v, safari) }
            // La feuille et la fenêtre d'Apple pourraient appartenir au système. En iOS 27, tout s'est trouvé dans Safari, et lire le système fait
            // perdre les Mac de GitHub (passages 9, 10 et 20) : jamais. En iOS 26, une fois sur quatre.
            if zone == .telephone && !systeme27 && tour % 4 == 1, let v = trouve(libelles, zone, parmi: vue(bureau)) { return (v, bureau) }
            tour += 1; attends(1)
        } while Date() < fin
        return nil
    }

    // ── Agir et noter ──
    // Un programme du simulateur peut écrire sur le disque du Mac : chaque image et chaque note y sont déposées tout de suite. Si le Mac
    // lâche au milieu de l'essai (vu au passage 2), tout ce qui précède est déjà là.
    lazy var dossier = variable("DOSSIER", "")
    @discardableResult
    func depose(_ nom: String, _ donnees: Data) -> Bool {
        guard !dossier.isEmpty else { return false }
        do { try donnees.write(to: URL(fileURLWithPath: dossier).appendingPathComponent(nom), options: .atomic); return true } catch { return false }
    }
    func note(_ texte: String) {
        let ligne = String(format: "[%4.0f s] ", Date().timeIntervalSince(debut)) + texte
        releve.append(ligne); print("NOTE \(ligne)")
        depose("releve.txt", Data((releve.joined(separator: "\n") + "\n").utf8))
    }
    func attends(_ secondes: TimeInterval) { Thread.sleep(forTimeInterval: secondes) }
    func cadre(_ f: CGRect) -> String { String(format: "x=%.1f y=%.1f l=%.1f h=%.1f milieu=%.1f", f.minX, f.minY, f.width, f.height, f.midX) }

    func garde(_ nom: String, arbre apps: [XCUIApplication] = []) {
        numero += 1
        let complet = String(format: "%02d-%@", numero, nom), capture = XCUIScreen.main.screenshot()
        if !depose("\(complet).png", capture.pngRepresentation) {
            let image = XCTAttachment(screenshot: capture); image.name = complet; image.lifetime = .keepAlways; add(image)
        }
        if apps.contains(bureau) {
            let lignes = vue(bureau).filter { !$0.label.isEmpty || !$0.id.isEmpty }.map { "type=\($0.type.rawValue) « \($0.label) » id=\($0.id) \(cadre($0.cadre))" }
            depose("\(complet)-systeme.txt", Data(lignes.joined(separator: "\n").utf8))
        }
        for app in apps where app != bureau && app.state != .notRunning {
            let titre = "\(complet)-arbre", arbre = app.debugDescription
            if !depose("\(titre).txt", Data(arbre.utf8)) {
                let texte = XCTAttachment(string: arbre); texte.name = titre; texte.lifetime = .keepAlways; add(texte)
            }
        }
    }

    func appuie(_ point: CGPoint, dans app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0)).withOffset(CGVector(dx: point.x, dy: point.y)).tap()
    }

    // La feuille de partage est dessinée par un autre programme : la lecture rapide donne la place de ses boutons DANS la feuille, pas à l'écran
    // (passage 18 : « View More » annoncé 282 points trop haut). La description complète d'Apple donne la vraie place : même mot, même taille.
    static let ligneDArbre = try! NSRegularExpression(pattern: #"\{\{(-?[0-9.]+), (-?[0-9.]+)\}, \{([0-9.]+), ([0-9.]+)\}\}.*label: '(.+?)'(,|$)"#)
    func placeReelle(_ v: Vu, dans app: XCUIApplication) -> CGRect? {
        for ligne in app.debugDescription.split(separator: "\n") where ligne.contains("label: '") {
            let l = String(ligne)
            guard let m = Self.ligneDArbre.firstMatch(in: l, range: NSRange(l.startIndex..., in: l)) else { continue }
            func groupe(_ i: Int) -> String { Range(m.range(at: i), in: l).map { String(l[$0]) } ?? "" }
            guard propre(groupe(5)) == v.label, let x = Double(groupe(1)), let y = Double(groupe(2)), let w = Double(groupe(3)), let h = Double(groupe(4)) else { continue }
            if abs(w - v.cadre.width) < 1 && abs(h - v.cadre.height) < 1 { return CGRect(x: x, y: y, width: w, height: h) }
        }
        return nil
    }
    func relis(_ v: Vu, _ zone: Zone, _ app: XCUIApplication) -> Vu? {
        guard let e = trouve([v.label], zone, parmi: vue(app)) else { return nil }
        guard zone == .telephone, let place = placeReelle(e, dans: app) else { return e }
        return Vu(label: e.label, id: e.id, type: e.type, cadre: place, page: e.page)
    }

    // Le guide doit citer le mot que l'iPhone affiche, au caractère près (lot « MOTS DE L'IPHONE ») : tout le texte du guide est gardé, puis
    // chaque mot touché y est cherché entre guillemets.
    var texteDuGuide = "", dernier = ""
    func mot(_ nom: String) {
        let cite = ["« \(dernier) »", "«\(dernier)»", "“\(dernier)”"].contains { texteDuGuide.contains($0) }
        note("\(cite ? "OK" : "NON") MOT \(nom) : l'iPhone affiche « \(dernier) », \(cite ? "le guide aussi" : "le guide ne le cite pas")")
    }

    // Cherche, attend que l'élément ne bouge plus, l'amène à l'écran s'il est plus bas, puis touche son milieu.
    @discardableResult
    func touche(_ nom: String, _ libelles: [String], _ zone: Zone, attente: TimeInterval = 60, voisin: Bool = true) -> Bool {
        var resultat = cherche(libelles, zone, attente: attente)
        // Libellé un peu différent de celui du guide : le noter et continuer. Jamais pour « Add » : « Address » ou « Add Bookmark » passeraient.
        if voisin, resultat == nil, let v = trouve(libelles, zone, parmi: vue(safari), debutSeulement: true) {
            note("LIBELLÉ DIFFÉRENT \(nom) : « \(v.label) »"); resultat = (v, safari)
        }
        guard let (premier, app) = resultat else { note("ABSENT \(nom) : \(libelles[0])"); garde("absent-\(nom)", arbre: [safari]); return false }
        var v = premier
        for _ in 0..<6 {
            attends(0.8)
            guard let encore = relis(v, zone, app) else { break }
            let immobile = abs(encore.cadre.midY - v.cadre.midY) < 1 && abs(encore.cadre.midX - v.cadre.midX) < 1
            v = encore
            if immobile { break }
        }
        var glissades = 0
        while v.cadre.midY > ecran.height - 24 && glissades < 5 {
            glissades += 1
            let bas = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)), haut = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            bas.press(forDuration: 0.05, thenDragTo: haut); attends(1.5)
            if let encore = relis(v, zone, app) { v = encore }
        }
        note("\(nom) : « \(v.label) » dans \(app == bureau ? "le système" : "Safari") id=\(v.id) type=\(v.type.rawValue) \(cadre(v.cadre))" + (glissades > 0 ? " ; visible après \(glissades) glissade(s)" : " ; visible sans glisser"))
        appuie(CGPoint(x: v.cadre.midX, y: v.cadre.midY), dans: app); dernier = v.label
        return true
    }

    // ── Ouvrir une page ──
    // Chaque page ouvre un nouvel onglet. L'ancienne reste affichée un moment sur un Mac lent : la nouvelle est là quand le contenu a changé.
    func empreinte(_ liste: [Vu]) -> String { liste.filter { $0.page && !$0.label.isEmpty }.prefix(80).map { "\($0.label)@\(Int($0.cadre.midY.rounded()))" }.joined(separator: "|") }
    // identique : la page demandée peut être celle qui est déjà à l'écran ; elle est alors acceptée après 8 secondes, même sans aucun changement.
    func ouvre(_ chemin: String, jusqua libelles: [String], attente: TimeInterval = 240, identique: Bool = false) -> Bool {
        // Safari lancé par le robot : ouvert par le système seulement, l'outil d'Apple le croit arrêté et refuse de le lire (passage 1).
        if safari.state != .runningForeground { safari.activate(); attends(3) }
        let avant = empreinte(vue(safari)), adresse = URL(string: site + chemin)!, depart = Date()
        XCUIDevice.shared.system.open(adresse)
        var demandee = Date(), demandes = 1
        repeat {
            attends(2)
            let liste = vue(safari)
            if trouve(libelles, .page, parmi: liste) != nil && (empreinte(liste) != avant || (identique && Date().timeIntervalSince(depart) > 8)) { attends(2); fermeLaBulle(); return true }
            // Rien après 25 secondes : un écran d'accueil de Safari bloque peut-être. Pas avant : la page de démarrage a elle aussi un « Not Now »,
            // et le toucher ouvrait un menu (passage 10). La page est ensuite redemandée, trois fois au plus.
            guard Date().timeIntervalSince(demandee) > 25 else { continue }
            garde("page-absente", arbre: demandes == 1 ? [safari] : [])
            if let e = trouve(accueilSafari, .telephone, parmi: liste), e.type == .button {
                note("écran de Safari fermé : « \(e.label) »"); appuie(CGPoint(x: e.cadre.midX, y: e.cadre.midY), dans: safari); attends(2)
            }
            if demandes < 3 { XCUIDevice.shared.system.open(adresse); demandes += 1; note("page redemandée (\(demandes))") }
            demandee = Date()
        } while Date().timeIntervalSince(depart) < attente
        return false
    }

    // iOS 26, premier lancement de Safari : une bulle d'Apple (« View Bookmarks, Share Menu, and Open Tabs ») couvre le bas de la page.
    let fermer = ["Close", "close", "Dismiss", "Fermer", "Cerrar", "إغلاق"]
    func fermeLaBulle() {
        guard let e = trouve(fermer, .telephone, parmi: vue(safari)), e.type == .button else { return }
        note("bulle de Safari fermée : « \(e.label) » \(cadre(e.cadre))"); garde("bulle-de-safari", arbre: [safari])
        appuie(CGPoint(x: e.cadre.midX, y: e.cadre.midY), dans: safari); attends(1.5)
    }

    func ecris() {
        guard dossier.isEmpty else { return }
        let texte = XCTAttachment(string: releve.joined(separator: "\n") + "\n"); texte.name = "00-releve"; texte.lifetime = .keepAlways; add(texte)
    }

    // ── S1 à S5 : accueil, guide, carte, vrai bouton de Safari, installation, ouverture ──
    func testInstallation() {
        let m = mots[langue]!
        ecran = bureau.frame
        note("attente des animations retirée : \(Self.sansAttente ? "oui" : "non")")
        let version = Int(UIDevice.current.systemVersion.split(separator: ".")[0]) ?? 0
        note("iOS \(UIDevice.current.systemVersion) ; écran \(Int(ecran.width)) x \(Int(ecran.height)) ; app \(langue) ; début \(ISO8601DateFormatter().string(from: debut))")
        defer { note("fin \(ISO8601DateFormatter().string(from: Date()))"); ecris() }

        guard ouvre("/\(langue)", jusqua: [m.installer]) else { note("ABSENT bandeau « \(m.installer) »"); garde("absent-bandeau", arbre: [safari]); return }
        garde("accueil", arbre: [safari])
        barres()

        // Guide. S'il met plus de 4 secondes à arriver, l'app montre sa liste de secours : la page est alors rouverte, le guide est déjà là.
        var guide = false
        for essai in 1...3 where !guide {
            guard touche("installer", [m.installer], .page) else { return }
            if cherche([m.suivante], .page, attente: 25) != nil { guide = true; break }
            note("guide absent, essai \(essai) (liste de secours ?)"); garde("guide-absent-\(essai)", arbre: [safari])
            guard ouvre("/\(langue)", jusqua: [m.installer]) else { return }
        }
        guard guide else { note("ABSENT guide"); return }
        garde("guide-1", arbre: [safari]); etape(1)
        for i in 2...6 {
            guard let (suite, _) = cherche([m.suivante], .page, attente: 10) else { note("bouton « \(m.suivante) » perdu à l'étape \(i)"); break }
            appuie(CGPoint(x: suite.cadre.midX, y: suite.cadre.midY), dans: safari); attends(1.7); garde("guide-\(i)"); etape(i)
        }

        // Carte.
        guard touche("je-le-fais", [m.pret], .page) else { return }
        guard cherche([m.carte], .page, attente: 40) != nil else { note("ABSENT carte"); garde("absent-carte", arbre: [safari]); return }
        attends(2.5); garde("carte", arbre: [safari])

        // S3 : le vrai bouton de Safari le plus proche de la flèche, puis un appui à l'endroit exact qu'elle montre.
        let rtl = variable("LANGUE_TELEPHONE", "en-US").hasPrefix("ar")
        var x = version >= 27 ? 114.7 : version == 26 ? ecran.width - 58.5 : ecran.width / 2
        if rtl && version >= 26 { x = ecran.width - x }
        let bas = boutonsDuBas()
        for b in bas { note("bouton du bas : « \(b.label) » id=\(b.id) \(cadre(b.cadre))") }
        var y = ecran.height - 52
        if let proche = bas.min(by: { abs($0.cadre.midX - x) < abs($1.cadre.midX - x) }) {
            y = proche.cadre.midY
            let ecart = abs(proche.cadre.midX - x)
            note(String(format: "%@ S3 : flèche à x=%.1f, bouton « %@ » à x=%.1f, écart %.1f points (6 au plus)", ecart <= 6 ? "OK" : "NON", x, proche.label, proche.cadre.midX, ecart))
        } else { note("NON S3 : aucun bouton de Safari lu en bas de l'écran") }
        appuie(CGPoint(x: x, y: y), dans: safari)
        attends(2.5); garde("apres-la-fleche", arbre: [safari])

        // S4 : les étapes du guide, dans l'ordre. iOS 18 : la feuille s'ouvre tout de suite, sans « En voir plus ».
        if version >= 26 {
            guard touche("partager", partager, .telephone) else { return }
            mot("partager")
            // La feuille glisse vers le haut : son contenu est annoncé à sa place de départ avant d'arriver. Un appui trop tôt tombe à côté
            // (passage 14) : attendre, puis recommencer tant que la liste complète ne s'est pas ouverte.
            _ = cherche(voirPlus, .telephone, attente: 40); attends(6); garde("feuille", arbre: [safari])
            var ouverte = false
            for essai in 1...4 where !ouverte {
                guard touche("en-voir-plus", voirPlus, .telephone) else { return }
                mot("en-voir-plus")
                ouverte = cherche(surEcran, .telephone, attente: 14) != nil
                if !ouverte { note("la liste ne s'est pas ouverte, essai \(essai)"); garde("liste-fermee-\(essai)", arbre: [safari]) }
            }
            attends(2.5); garde("liste", arbre: [safari])
        } else if cherche(surEcran, .telephone, attente: 12) == nil {
            // iOS 16 à 18 : la feuille est ouverte, mais la ligne est plus bas. Le guide dit alors de faire glisser la liste vers le haut.
            note("la ligne n'est pas encore lue : la liste est glissée vers le haut, comme le dit le guide")
            for _ in 0..<3 where cherche(surEcran, .telephone, attente: 3) == nil {
                let bas = safari.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)), haut = safari.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
                bas.press(forDuration: 0.05, thenDragTo: haut); attends(2)
            }
            garde("liste-glissee", arbre: [safari])
        }
        guard touche("sur-ecran", surEcran, .telephone) else { return }
        mot("sur-ecran")
        // Sur un Mac lent, la fenêtre d'Apple s'affiche vide, puis se remplit et prend le clavier. L'app s'en sert pour compter une installation
        // probable (pwa_install_add_shown) : laisser le temps, sinon on ne sait pas si le signe manque ou si le robot a été trop rapide (passage 21).
        attends(3); garde("fenetre-ajouter-vide"); attends(22); garde("fenetre-ajouter", arbre: [safari])
        let fenetre = vueDecrite(safari)
        if let titre = trouve(surEcran, .telephone, parmi: fenetre) { note("titre de la fenêtre : « \(titre.label) » \(cadre(titre.cadre))") }
        if version >= 26, let reglage = trouve(appWeb, .telephone, parmi: fenetre) { dernier = reglage.label; mot("app-web") }
        guard touche("ajouter", ajouter, .telephone, voisin: false) else { return }
        mot("ajouter")

        // S5 : l'app installée.
        attends(8); garde("apres-ajouter")
        let icone = bureau.icons["Food Dashy"].firstMatch
        guard icone.waitForExistence(timeout: 60) else { note("NON S5 : icône « Food Dashy » absente"); garde("absent-icone"); return }
        attends(3); garde("bureau")
        note("OK S5 : icône « \(icone.label) »"); icone.tap()
        attends(20); garde("app-installee")
    }

    // ── S6 : les pages principales, en haut puis tout en bas ──
    let pages: [(nom: String, chemin: String)] = [
        ("accueil", ""), ("analyse", "?tab=analyse"), ("chez-moi", "?tab=ingredients"), ("vegetarien", "?tab=vegan"), ("guide", "/guide"), ("connexion", "/connexion"),
        ("inscription", "/inscription"), ("mot-de-passe-oublie", "/mot-de-passe-oublie"), ("abonnement", "/abonnement"), ("favoris", "/favoris"), ("historique", "/historique"),
        ("liste-de-courses", "/liste-de-courses"), ("jus", "/jus-fruits"), ("planning", "/planning"), ("confidentialite", "/politique-de-confidentialite"),
    ]
    func testPages() {
        let onglets = mots[langue]!.onglets
        ecran = bureau.frame
        note("attente des animations retirée : \(Self.sansAttente ? "oui" : "non")")
        note("PAGES : iOS \(UIDevice.current.systemVersion) ; écran \(Int(ecran.width)) x \(Int(ecran.height)) ; app \(langue) ; début \(ISO8601DateFormatter().string(from: debut))")
        defer { note("fin \(ISO8601DateFormatter().string(from: Date()))"); ecris() }
        for (nom, chemin) in pages {
            if !ouvre("/\(langue)\(chemin)", jusqua: onglets, attente: 90) { note("NON S6 \(nom) : barre de l'app absente après 90 secondes") }
            attends(1.5); garde("\(nom)-haut"); bas(nom, "haut", onglets)
            var avant = ""
            for _ in 0..<10 {
                safari.swipeUp(velocity: .fast); attends(0.9)
                let apres = empreinte(vue(safari))
                if apres == avant { break }
                avant = apres
            }
            garde("\(nom)-bas"); bas(nom, "bas", onglets)
        }
    }

    // ── S7 : téléphone en mode sombre, Safari 27.3 et suivants. Safari propose d'assombrir les sites clairs ; un site qui déclare son
    // color-scheme n'est pas touché. L'essai note tout ce que Safari affiche autour de la page, accepte la proposition si elle vient, et
    // garde l'accueil et le guide dans cet état.
    func testSombre() {
        let m = mots[langue]!
        ecran = bureau.frame
        note("attente des animations retirée : \(Self.sansAttente ? "oui" : "non")")
        note("SOMBRE : iOS \(UIDevice.current.systemVersion) ; app \(langue) ; début \(ISO8601DateFormatter().string(from: debut))")
        defer { note("fin \(ISO8601DateFormatter().string(from: Date()))"); ecris() }
        guard ouvre("/\(langue)", jusqua: [m.installer]) else { note("ABSENT bandeau"); garde("absent-bandeau", arbre: [safari]); return }
        attends(6); garde("accueil-avant", arbre: [safari])
        for v in vue(safari) where !v.page && !v.label.isEmpty && v.cadre.width > 1 { note("Safari : « \(v.label.prefix(80)) » type=\(v.type.rawValue) \(cadre(v.cadre))") }
        // Vu au passage 20 : un bandeau sombre de 140 points en haut de la page, « Try Adaptive Dark Mode for All Websites », avec « Not Now » et
        // « Try Adaptive Dark Mode ». Il ne vient que sur les sites qui ne déclarent pas leur color-scheme.
        // Le bandeau est rangé par Apple dans la même boîte que la page : il se reconnaît à son identifiant, pas à sa place.
        if let bouton = vueDecrite(safari).first(where: { $0.id == "TryAutoDarkModeBannerButton" }) {
            note("S7 : Safari PROPOSE son mode sombre adaptatif, bouton « \(bouton.label) » \(cadre(bouton.cadre))")
            appuie(CGPoint(x: bouton.cadre.midX, y: bouton.cadre.midY), dans: safari); attends(4); garde("fenetre-du-mode-sombre", arbre: [safari])
            // Safari demande ensuite confirmation dans une fenêtre, avec un deuxième « Try » (passage 29).
            if let (essai, app) = cherche(["Try", "Essayer", "Probar", "تجربة"], .telephone, attente: 10) { appuie(CGPoint(x: essai.cadre.midX, y: essai.cadre.midY), dans: app) } else { note("deuxième « Try » absent") }
            attends(8); garde("accueil-apres", arbre: [safari])
        } else { note("S7 : Safari ne propose pas son mode sombre adaptatif") }
        guard touche("installer", [m.installer], .page) else { return }
        attends(6); garde("guide", arbre: [safari])
        if touche("je-le-fais", [m.pret], .page) { attends(5); garde("carte", arbre: [safari]) }
    }

    // ── Labo : une petite page servie par le Mac lui-même (labo/), pour essayer une écriture dans chaque Safari avant de la coder. ──
    func testLabo() {
        ecran = bureau.frame
        note("LABO : iOS \(UIDevice.current.systemVersion) ; écran \(Int(ecran.width)) x \(Int(ecran.height))")
        defer { note("fin \(ISO8601DateFormatter().string(from: Date()))"); ecris() }
        if safari.state != .runningForeground { safari.activate(); attends(3) }
        XCUIDevice.shared.system.open(URL(string: "http://localhost:8123/labo.html?cas=rien")!); attends(12); fermeLaBulle(); garde("labo-rien")
        // Chaque cas : l'écran tel que Safari l'a peint seul, puis après un toucher au milieu.
        for cas in ["a", "a2", "b", "c", "d"] {
            XCUIDevice.shared.system.open(URL(string: "http://localhost:8123/labo.html?cas=\(cas)")!); attends(24); garde("\(cas)-seul")
            appuie(CGPoint(x: ecran.width / 2, y: ecran.height / 2), dans: safari); attends(3); garde("\(cas)-doigt")
        }
    }

    // ── Signe : que voit une page quand la fenêtre « Add to Home Screen » s'ouvre par-dessus elle ? (iOS 27 ne donne plus « blur »). La page
    // labo/signe.html envoie tout à labo/serveur.py. Ici, l'heure exacte de chaque geste, pour rapprocher les deux. Deux ouvertures : la première
    // est annulée, la deuxième va jusqu'à « Add ».
    func heure(_ quoi: String) { note(String(format: "HEURE %.2f %@", Date().timeIntervalSince1970, quoi)) }
    func ouvreLaFenetre(_ version: Int) -> Bool {
        let x = version >= 27 ? 114.7 : version == 26 ? ecran.width - 58.5 : ecran.width / 2
        let y = boutonsDuBas().min(by: { abs($0.cadre.midX - x) < abs($1.cadre.midX - x) })?.cadre.midY ?? ecran.height - 52
        heure("menu : appui"); appuie(CGPoint(x: x, y: y), dans: safari); attends(3); heure("menu : ouvert")
        if version >= 26 {
            guard touche("partager", partager, .telephone) else { return false }
            _ = cherche(voirPlus, .telephone, attente: 40); attends(6); heure("feuille : ouverte")
            var ouverte = false
            for _ in 1...4 where !ouverte {
                guard touche("en-voir-plus", voirPlus, .telephone) else { return false }
                ouverte = cherche(surEcran, .telephone, attente: 14) != nil
            }
            attends(2.5); heure("liste : ouverte")
        } else if cherche(surEcran, .telephone, attente: 12) == nil {
            for _ in 0..<3 where cherche(surEcran, .telephone, attente: 3) == nil {
                let bas = safari.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)), haut = safari.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
                bas.press(forDuration: 0.05, thenDragTo: haut); attends(2)
            }
        }
        heure("sur-ecran : avant l'appui")
        guard touche("sur-ecran", surEcran, .telephone) else { return false }
        heure("sur-ecran : après l'appui"); attends(25); heure("fenetre : 25 secondes passées")
        return true
    }
    func testSigne() {
        ecran = bureau.frame
        let version = Int(UIDevice.current.systemVersion.split(separator: ".")[0]) ?? 0
        note("SIGNE : iOS \(UIDevice.current.systemVersion) ; écran \(Int(ecran.width)) x \(Int(ecran.height))")
        defer { note("fin \(ISO8601DateFormatter().string(from: Date()))"); ecris() }
        if safari.state != .runningForeground { safari.activate(); attends(3) }
        XCUIDevice.shared.system.open(URL(string: "http://localhost:8123/signe.html")!); attends(10)
        note("page lue : \(cherche(["LABO PRET"], .page, attente: 90) != nil ? "oui" : "non")")
        fermeLaBulle(); garde("page", arbre: [safari]); attends(5)
        guard ouvreLaFenetre(version) else { return }
        garde("fenetre-1", arbre: [safari])
        heure("annuler : avant l'appui"); _ = touche("annuler", ["Cancel", "Close"], .telephone, attente: 20, voisin: false); heure("annuler : après l'appui")
        attends(8); garde("apres-annuler", arbre: [safari])
        guard ouvreLaFenetre(version) else { return }
        heure("ajouter : avant l'appui"); _ = touche("ajouter", ajouter, .telephone, attente: 30, voisin: false); heure("ajouter : après l'appui")
        attends(12); garde("apres-ajouter")
    }

    // ── Session : que reçoit l'app installée de ce que Safari savait ? (lot INSTALL-SESSION). labo/session.html, servie en https par
    // labo/serveur-session.py, pose des cookies numérotés et note ce que l'app reçoit. Le numéro dit QUAND l'iPhone les a copiés :
    // 1 posé avant « Add », 2 après « Add » mais avant la première ouverture, 3 après elle. Tout est dans cookies.txt.
    func testSession() {
        ecran = bureau.frame
        let version = Int(UIDevice.current.systemVersion.split(separator: ".")[0]) ?? 0
        note("SESSION : iOS \(UIDevice.current.systemVersion) ; écran \(Int(ecran.width)) x \(Int(ecran.height))")
        defer { note("fin \(ISO8601DateFormatter().string(from: Date()))"); ecris() }
        var base = "https://essai.example.com"
        func pose(_ n: Int) -> Bool {
            if safari.state != .runningForeground { safari.activate(); attends(3) }
            XCUIDevice.shared.system.open(URL(string: "\(base)/session.html?pose=\(n)")!); attends(8)
            let lue = cherche(["LABO PRET \(n)"], .page, attente: 200) != nil
            heure("pose \(n) : \(lue ? "page lue" : "PAGE ABSENTE") (\(base))"); garde("safari-\(n)", arbre: lue ? [] : [safari])
            return lue
        }
        func lance(_ n: Int) -> Bool {
            XCUIDevice.shared.press(.home); attends(3)
            let icone = bureau.icons["Session"].firstMatch
            guard icone.waitForExistence(timeout: 60) else { note("NON : icône « Session » absente (\(n))"); garde("icone-absente-\(n)"); return false }
            heure("ouverture \(n) : appui sur l'icône"); icone.tap(); attends(22); garde("app-\(n)")
            return true
        }
        // Jamais localhost : l'iPhone n'y copie aucun cookie, et un Mac lent faisait croire que rien n'était copié (passages 139 et 140).
        for secours in ["https://essai.example.com", ""] {
            if pose(1) { break }
            guard !secours.isEmpty else { return }
            note("\(base) refusé : essai avec \(secours)"); base = secours
        }
        fermeLaBulle(); attends(2)
        guard ouvreLaFenetre(version) else { return }
        garde("fenetre", arbre: [safari])
        heure("ajouter : avant l'appui")
        guard touche("ajouter", ajouter, .telephone, attente: 40, voisin: false) else { return }
        heure("ajouter : après l'appui"); attends(12); garde("apres-ajouter")
        _ = pose(2); guard lance(1) else { return }
        _ = pose(3); _ = lance(2)
        // Arrêtée pour de bon, puis rouverte : l'app garde-t-elle ses propres cookies ?
        let app = XCUIApplication(bundleIdentifier: "com.apple.webapp")
        note("programme de l'app installée : état \(app.state.rawValue)")
        if app.state != .notRunning && app.state != .unknown { app.terminate(); attends(3); heure("app arrêtée"); _ = lance(3) }
        _ = pose(4)
    }

    // ── S8 et S9 : les champs de moins de 16 points, et le téléphone couché ──
    // S8 : Safari agrandit-il la page quand on touche une liste ou un champ écrit en petit ? Mesuré sur la barre de l'app, qui est fixe : sa largeur
    // change avec l'agrandissement. S9 : téléphone couché, que cache l'encoche ? Rien n'est tapé, rien n'est envoyé.
    func testChamps() {
        let m = mots[langue]!, objectif = ["Goal", "Orientation", "Orientación", "التوجه"]
        let choix = ["Choose language", "Choisir la langue", "Elegir idioma", "اختيار اللغة"], ville = ["Enter your city or country"]
        ecran = bureau.frame
        note("attente des animations retirée : \(Self.sansAttente ? "oui" : "non")")
        note("CHAMPS : iOS \(UIDevice.current.systemVersion) ; écran \(Int(ecran.width)) x \(Int(ecran.height)) ; app \(langue) ; début \(ISO8601DateFormatter().string(from: debut))")
        defer { XCUIDevice.shared.orientation = .portrait; note("fin \(ISO8601DateFormatter().string(from: Date()))"); ecris() }
        let repere = propre(m.onglets[1])
        func largeur() -> CGFloat? { vue(safari).filter { $0.page && $0.type == .button && $0.label == repere }.map { $0.cadre.width }.max() }
        for (nom, libelles) in [("orientation", objectif), ("langue", choix), ("ville", ville)] {
            guard ouvre("/\(langue)", jusqua: [m.installer], identique: true) else { note("ABSENT accueil"); continue }
            guard let avant = largeur() else { note("barre de l'app non lue"); continue }
            // La liste et son titre portent le même nom : la liste est la plus haute des deux.
            guard let v = vue(safari).filter({ v in v.page && libelles.map(propre).contains(v.label) }).max(by: { $0.cadre.height < $1.cadre.height }) else { note("ABSENT \(nom)"); garde("absent-\(nom)", arbre: [safari]); continue }
            note("\(nom) : « \(v.label) » type=\(v.type.rawValue) \(cadre(v.cadre))"); garde("\(nom)-avant")
            appuie(CGPoint(x: v.cadre.midX, y: v.cadre.midY), dans: safari)
            attends(3); garde("\(nom)-touche", arbre: [safari])
            if let apres = largeur() {
                let rapport = apres / avant
                note(String(format: "%@ S8 %@ : page agrandie de %.0f %% (onglet de %.1f à %.1f points)", abs(rapport - 1) < 0.02 ? "OK" : "NON", nom, (rapport - 1) * 100, avant, apres))
            } else { note("S8 \(nom) : une liste ouverte cache la page au robot, juger sur l'image") }
            // Clavier ouvert, Safari pose la barre de l'app juste au-dessus, sur ce qu'on écrit : depuis le lot AFFICHAGE, elle s'efface, puis revient.
            let clavier = vue(safari).filter { $0.type == .keyboard && $0.cadre.height > 100 && $0.cadre.minY < ecran.height }.map { $0.cadre.minY }.min()
            if let clavier { note(String(format: "%@ S8 \(nom) : clavier ouvert à %.0f, barre de l'app %@", largeur() == nil ? "OK" : "NON", clavier, largeur() == nil ? "effacée" : "encore là")) }
            // Un appui en haut de la page ferme la liste ou le clavier ; la page est de toute façon rouverte ensuite.
            appuie(CGPoint(x: ecran.width / 2, y: ecran.height * 0.2), dans: safari); attends(2); garde("\(nom)-ferme")
            if clavier != nil { attends(2); note("\(largeur() != nil ? "OK" : "NON") S8 \(nom) : clavier fermé, barre de l'app \(largeur() != nil ? "revenue" : "absente")") }
        }
        for (sens, orientation) in [("gauche", UIDeviceOrientation.landscapeLeft), ("droite", .landscapeRight)] {
            XCUIDevice.shared.orientation = orientation; attends(5)
            // Un mot propre à chaque page : « Food Dashy » est sur toutes, et l'accueil était photographié à la place des deux autres (passages 34 et 42).
            for (nom, chemin, signe) in [("accueil", "", [m.installer]), ("connexion", "/connexion", ["Forgot your password?"]), ("guide", "/guide", ["Back to suggestions", "Guide & FAQ"])] {
                if !ouvre("/\(langue)\(chemin)", jusqua: signe, attente: 90, identique: true) { note("NON S9 \(nom) : page absente") }
                attends(2); garde("couche-\(sens)-\(nom)", arbre: sens == "gauche" ? [safari] : [])
                let cadreSafari = safari.frame
                let page = vue(safari).filter { $0.page && !$0.label.isEmpty && $0.cadre.width > 1 && $0.cadre.width < cadreSafari.width * 0.9 && $0.cadre.midY > 0 && $0.cadre.midY < cadreSafari.height }
                if let g = page.map({ $0.cadre.minX }).min(), let d = page.map({ $0.cadre.maxX }).max() {
                    note(String(format: "S9 %@, %@ : fenêtre de %.0f, contenu de %.0f à %.0f, soit %.0f à gauche et %.0f à droite", nom, sens, cadreSafari.width, g, d, g - cadreSafari.minX, cadreSafari.maxX - d))
                }
            }
        }
    }

    // La barre de l'app et celle de Safari se recouvrent-elles ? Tout en bas de la page, le dernier élément est-il caché derrière la barre de l'app ?
    func bas(_ nom: String, _ ou: String, _ onglets: [String]) {
        let liste = vue(safari), noms = onglets.map(propre)
        let app = liste.filter { $0.page && noms.contains($0.label) && $0.type == .button && $0.cadre.midY > ecran.height * 0.6 }
        guard let haut = app.map({ $0.cadre.minY }).min(), let fin = app.map({ $0.cadre.maxY }).max() else { note("S1 \(nom), \(ou) : barre de l'app non lue"); return }
        let safariHaut = liste.filter { !$0.page && ($0.type == .button || $0.type == .textField) && $0.cadre.width > 1 && $0.cadre.midY > ecran.height * 0.82 && $0.cadre.midY < ecran.height }.map { $0.cadre.minY }.min()
        if let safariHaut {
            note(String(format: "%@ S1 %@, %@ : barre de l'app de %.0f à %.0f, barre de Safari à partir de %.0f", fin <= safariHaut + 1 ? "OK" : "NON", nom, ou, haut, fin, safariHaut))
        } else { note(String(format: "S1 %@, %@ : barre de l'app de %.0f à %.0f, barre de Safari non lue", nom, ou, haut, fin)) }
        guard ou == "bas" else { return }
        let contenu = liste.filter { $0.page && !$0.label.isEmpty && !noms.contains($0.label) && [.staticText, .button, .link].contains($0.type) && $0.cadre.width > 1 && $0.cadre.height > 1 }
        if let dernier = contenu.max(by: { $0.cadre.maxY < $1.cadre.maxY }) {
            note(String(format: "%@ R5 %@ : dernier élément « %@ » finit à %.0f, barre de l'app à %.0f", dernier.cadre.maxY <= haut + 1 ? "OK" : "NON", nom, String(dernier.label.prefix(40)), dernier.cadre.maxY, haut))
        }
    }

    // Ce que le guide écrit à chaque étape, dans l'ordre de la page : l'architecte le compare aux textes et à l'ordre prévus pour cette langue.
    func etape(_ i: Int) {
        var vus: [String] = []
        let tout = vue(safari)
        texteDuGuide += tout.filter { $0.page }.map { $0.label }.joined(separator: " | ") + "\n"
        for v in tout.sorted(by: { ($0.cadre.minY, $0.cadre.minX) < ($1.cadre.minY, $1.cadre.minX) }) where v.page && !v.label.isEmpty && v.cadre.width > 1 && v.cadre.midY > 0 && v.cadre.midY < ecran.height && !vus.contains(v.label) { vus.append(v.label) }
        note("ÉTAPE \(i) DU GUIDE : " + vus.map { String($0.prefix(90)) }.joined(separator: " | ").prefix(1400))
    }

    // S1 : les deux barres du bas. Celle de l'app est dans la page, celle de Safari est au téléphone.
    func barres() {
        let liste = vue(safari), touches: [XCUIElement.ElementType] = [.button, .link, .textField]
        for v in liste where v.cadre.midY > ecran.height * 0.8 && v.cadre.midY < ecran.height && v.cadre.width > 1 && v.cadre.width < ecran.width && touches.contains(v.type) {
            note("barre \(v.page ? "de l'app" : "de Safari") : « \(v.label) » id=\(v.id) \(cadre(v.cadre))")
        }
        for v in liste where v.type == .webView { note("page : \(cadre(v.cadre))") }
    }

    func boutonsDuBas() -> [Vu] {
        vue(safari).filter { !$0.page && $0.type == .button && $0.cadre.width > 1 && $0.cadre.width < 200 && $0.cadre.midY > ecran.height * 0.82 && $0.cadre.midY < ecran.height }
            .sorted { $0.cadre.midX < $1.cadre.midX }
    }
}
