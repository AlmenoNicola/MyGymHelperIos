import Foundation
import Observation
import MyGymHelperCore

/// Bozze del lavoro interrotto (19 novembre 2026): esercizio a meta' e scheda scritta a mano non ancora salvata.
/// Se il sistema chiude l'app in background (per esempio durante una chiamata), riaprendola si propone
/// "Riprendi" o "Scarta". Un file a parte nella cartella dei dati esclusa dai backup, scritto solo con il consenso
/// ai dati sulla salute; le bozze piu' vecchie di 6 ore si scartano (DraftRules). Come DraftStore.kt su Android.
@Observable
@MainActor
final class DraftStore {
    static let shared = DraftStore()

    private(set) var drafts: Drafts

    @ObservationIgnored private let fileURL: URL = URL.applicationSupportDirectory
        .appending(path: "MyGymHelperData", directoryHint: .isDirectory)
        .appending(path: "mygymhelper-drafts.json")

    private var persistent: Bool { UserDefaults.standard.double(forKey: ConsentStore.grantedAtKey) > 0 }

    private init() {
        if let data = try? Data(contentsOf: fileURL) {
            drafts = DraftRules.fresh(DraftCodec.decode(data), now: Date())
        } else {
            drafts = Drafts()
        }
    }

    /// Esercizio a meta' da riprendere, se c'e' ed e' ancora valido.
    var session: SessionDraft? { drafts.session }
    var plan: PlanDraft? { drafts.plan }

    func saveSession(_ d: SessionDraft) { change { $0.session = d } }
    func clearSession() { if drafts.session != nil { change { $0.session = nil } } }

    func savePlan(_ d: PlanDraft) { change { $0.plan = d } }
    func clearPlan() { if drafts.plan != nil { change { $0.plan = nil } } }

    /// Cancellazione dei dati sulla salute (revoca, "Cancella dati", "Elimina tutto"): via anche le bozze.
    func clear() {
        drafts = Drafts()
        try? FileManager.default.removeItem(at: fileURL)
    }

    private func change(_ f: (inout Drafts) -> Void) {
        guard persistent else { return }      // senza consenso non si salvano dati sanitari
        f(&drafts)
        if drafts == Drafts() { try? FileManager.default.removeItem(at: fileURL); return }
        var url = fileURL
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? DraftCodec.encode(drafts).write(to: url, options: .atomic)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
    }
}
