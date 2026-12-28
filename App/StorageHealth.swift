import SwiftUI
import SwiftData

/// Avvisi quando i dati non si riescono a salvare o a leggere (prima si perdevano senza dire niente).
/// Equivalente di AppStore.Trouble su Android.
@Observable
@MainActor
final class StorageHealth {
    static let shared = StorageHealth()
    enum Trouble { case notSaved, unreadable }

    var trouble: Trouble?

    private init() { if PersistenceController.unreadable { trouble = .unreadable } }

    /// Salvataggio non riuscito. Un attimo di attesa: se si sta chiudendo un foglio l'avviso non comparirebbe.
    func reportNotSaved() {
        Task {
            try? await Task.sleep(for: .seconds(0.6))
            if trouble == nil { trouble = .notSaved }
        }
    }
}

extension ModelContext {
    /// Salva; se non riesce avvisa l'utente. Le modifiche restano in memoria e si possono riprovare a salvare.
    func saveOrWarn() {
        do { try save() } catch {
            Task { @MainActor in StorageHealth.shared.reportNotSaved() }
        }
    }
}

extension View {
    /// Avviso sui dati salvati. Da mettere su ContentView.
    func storageAlert() -> some View { modifier(StorageAlert()) }
}

private struct StorageAlert: ViewModifier {
    @Bindable private var health = StorageHealth.shared

    func body(content: Content) -> some View {
        content.alert("trouble.title", isPresented: Binding(get: { health.trouble != nil }, set: { if !$0 { health.trouble = nil } }),
                      presenting: health.trouble) { t in
            if t == .notSaved {
                // Liberato lo spazio si riprova: se non riesce, l'avviso torna.
                Button("trouble.retry") { PersistenceController.container.mainContext.saveOrWarn() }
                Button("info.cancel", role: .cancel) { }
            } else {
                Button("trouble.ok", role: .cancel) { }
            }
        } message: { t in
            Text(LocalizedStringKey(t == .notSaved ? "trouble.notSaved" : "trouble.unreadable"))
        }
    }
}
