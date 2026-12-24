// regles.swift : pour chaque langue réglée sur un iPhone (langue + région), le fichier de langue qu'Apple choisit. Règle du système, sans simulateur.
import Foundation
let fichiers = ["en", "en_AU", "en_GB", "en_IN", "es", "es_419", "es_US", "fr", "fr_CA", "ar", "de", "it", "pt_BR", "pt_PT", "nl"]
let langues = ["es", "es-ES", "es-FR", "es-GB", "es-DE", "es-IT", "es-PT", "es-CH", "es-BE", "es-NL", "es-IE", "es-SE", "es-AD", "es-MA", "es-GQ", "es-PH", "es-AU", "es-CA", "es-US", "es-419", "es-MX", "es-AR", "es-CO", "es-CL", "es-PE", "es-VE", "es-CU", "es-DO", "es-PR", "es-BR", "es-BZ",
  "es-ES-FR", "fr", "fr-FR", "fr-CA", "fr-US", "fr-GB", "fr-BE", "fr-CH", "fr-LU", "fr-MC", "fr-MA", "fr-DZ", "fr-TN", "fr-SN", "fr-NE", "fr-CI", "fr-HT", "en-FR", "en-CA", "en-MA", "ar-FR", "ar-MA", "ar-GB", "ar-US", "ar-CA"]
print(ProcessInfo.processInfo.operatingSystemVersionString)
for langue in langues { print(langue, "->", Bundle.preferredLocalizations(from: fichiers, forPreferences: [langue]).first ?? "-") }
// Toutes les régions du monde, rangées par fichier de langue choisi (discussion 189 : es-CA prend l'espagnol d'Amérique latine).
let regions = Locale.isoRegionCodes.sorted() + ["419", "150", "001", "019"]
for langue in ["es", "fr", "en", "ar"] {
  var par: [String: [String]] = [:]
  for r in regions { par[Bundle.preferredLocalizations(from: fichiers, forPreferences: ["\(langue)-\(r)"]).first ?? "-", default: []].append(r) }
  for (f, l) in par.sorted(by: { $0.key < $1.key }) { print("TOUTES", langue, "=>", f, l.count, l.joined(separator: " ")) }
}
