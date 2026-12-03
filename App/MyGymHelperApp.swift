import SwiftUI
import MyGymHelperCore

@main
struct MyGymHelperApp: App {
    @State private var subscriptions = SubscriptionManager()
    @State private var catalog = CatalogStore()
    @State private var account = AccountService()
    @AppStorage(Disclaimer.acceptedDefaultsKey) private var disclaimerAccepted = false
    @AppStorage(ConsentStore.decidedKey) private var consentDecided = false
    /// Versione del disclaimer accettata: con una versione diversa da Disclaimer.version va accettato di nuovo.
    @AppStorage(Disclaimer.acceptedVersionDefaultsKey) private var disclaimerVersion: String?
    @Environment(\.scenePhase) private var scenePhase
    /// App gia' aperta dopo l'accesso: resta aperta anche se la sessione sparisce per un attimo al rientro nell'app;
    /// si torna all'accesso solo dopo "Esci" (19 novembre 2026).
    @State private var entered = false

    /// Accesso mancante: copre l'app solo prima del primo ingresso o dopo un'uscita chiesta dall'utente.
    private var needsLogin: Bool {
        account.loginRequired && (!account.sessionKnown || !account.isSignedIn) && (!entered || account.signedOutByUser)
    }

    init() {
        ErrorReporter.shared.install()     // prima di tutto: eccezioni non gestite salvate e proposte al riavvio
        // Promemoria degli allenamenti (30 novembre 2026): la notifica toccata apre la scheda Allenamento.
        ReminderService.shared.install()
        // Apple Salute nascosto e spento (9 novembre 2026): chi l'aveva acceso non scrive più gli allenamenti
        if !AppFeatures.healthSyncEnabled {
            UserDefaults.standard.set(false, forKey: HealthKitService.enabledKey)
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                // Testi senza un carattere esplicito (pulsanti, interruttori, campi, testi semplici): body -20%,
                // anche nei fogli e nel tutorial (AppTextScale in Theme.swift)
                .appType(.body)
                .environment(subscriptions)
                .environment(catalog)
                .environment(account)
                .task {
                    // Gli acquisti portano l'id dell'account, se l'utente ha fatto l'accesso (collegamento sul server).
                    let account = self.account
                    subscriptions.accountToken = { account.userID }
                    // Piano anche dal server (licenze gratuite manuali comprese), se l'utente ha fatto l'accesso.
                    subscriptions.serverCheck = { await account.fetchEntitlement() }
                    await subscriptions.start()
                }
                .task { await account.start() }
                // Accesso o uscita dall'account: si rilegge il piano dal server.
                .onChange(of: account.userID) { _, _ in Task { await subscriptions.refreshServer() } }
                // Ritorno da Spotify dopo averla aperta per far partire la musica (SDK App Remote).
                .onOpenURL { url in _ = SpotifyRemote.shared.handle(url: url) }
                .onChange(of: scenePhase) { _, phase in
                    // Rinnovi, scadenze o acquisti fatti altrove: si ricontrolla tornando nell'app.
                    // Promemoria: a ogni apertura si riprogrammano le notifiche dei prossimi giorni.
                    if phase == .active {
                        Task { await subscriptions.refresh() }
                        Task { await ReminderService.shared.schedule() }
                    }
                }
                .modelContainer(PersistenceController.container)
                .onChange(of: account.isSignedIn, initial: true) { _, signedIn in if signedIn { entered = true } }
                // Copertina a tutto schermo finché mancano disclaimer, scelta sul consenso o accesso (obbligatorio dal
                // 9 novembre 2026). Il contenuto della copertina non eredita l'ambiente qui sopra: l'account si passa a parte.
                .fullScreenCover(isPresented: .constant(Disclaimer.needsAcceptance(accepted: disclaimerAccepted, acceptedVersion: disclaimerVersion)
                                                        || !consentDecided
                                                        || needsLogin)) {
                    OnboardingFlow()
                        .environment(account)
                        .appType(.body)
                }
        }
    }
}
