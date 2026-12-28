import Foundation
import SwiftData
import MyGymHelperCore

/// Registro locale del consenso al trattamento dei dati sulla salute.
/// Salva data e versione dei testi accettati: e' la prova della scelta, tenuta sul telefono.
enum ConsentStore {
    static let grantedAtKey = "consent.health.grantedAt"      // secondi dal 1970; 0 = non concesso
    static let versionKey = "consent.health.version"
    static let decidedKey = "consent.health.decided"          // l'utente ha risposto (si' o non ora)
    static let disclaimerAtKey = "disclaimer.acceptedAt"
    static let disclaimerVersionKey = Disclaimer.acceptedVersionDefaultsKey

    /// Salva la versione del disclaimer accettata (27 novembre 2026: Disclaimer.version, non piu' la versione generale
    /// dei testi legali, che resta per il consenso ai dati sanitari). Con una versione diversa il disclaimer ricompare.
    static func recordDisclaimerAccepted() {
        let d = UserDefaults.standard
        d.set(Date().timeIntervalSince1970, forKey: disclaimerAtKey)
        d.set(Disclaimer.version, forKey: disclaimerVersionKey)
    }

    static func grant() {
        let d = UserDefaults.standard
        d.set(Date().timeIntervalSince1970, forKey: grantedAtKey)
        d.set(LegalDocument.version, forKey: versionKey)
        d.set(true, forKey: decidedKey)
    }

    static func decline() { UserDefaults.standard.set(true, forKey: decidedKey) }

    /// Revoca: azzera il consenso e cancella i dati sulla salute salvati sul telefono.
    @MainActor
    static func revoke() {
        let d = UserDefaults.standard
        d.set(0.0, forKey: grantedAtKey)
        d.removeObject(forKey: versionKey)
        d.set(false, forKey: HealthKitService.enabledKey)   // senza consenso niente scambio con Apple Salute
        LocalData.deleteHealthData()
    }
}

@MainActor
enum LocalData {
    /// Cancella tutti i dati sulla salute salvati: storico, profilo e pesate, elenchi, schede di allenamento (anche quelle
    /// create con "Crea la tua scheda") e dell'alimentazione. Vale per "Cancella dati", revoca del consenso ed "Elimina tutto".
    /// Usa il contesto principale, lo stesso letto dalle schermate (@Query), cosi' le liste si aggiornano subito.
    static func deleteHealthData() {
        let context = PersistenceController.container.mainContext
        wipe(WorkoutSessionRecord.self, context)     // le serie collegate si cancellano a cascata
        wipe(SetLogRecord.self, context)
        wipe(ExerciseListRecord.self, context)
        wipe(TrainingPlanRecord.self, context)
        wipe(NutritionPlanRecord.self, context)
        wipe(HealthProfileRecord.self, context)
        wipe(CustomPlanEntity.self, context)         // schede create con "Crea la tua scheda"
        wipe(WeightEntryRecord.self, context)        // pesate del Profilo (grafico del peso)
        context.saveOrWarn()
        PersistenceController.deleteUnreadableStore()
        WorkoutListStore.shared.clear()
        MonthlyPlanStore.shared.clear()      // scheda del mese rivista dall'AI (ricavata dallo storico)
        PlanReviewStore.shared.clear()       // revisione della scheda ogni due settimane (proposta e copia di prima)
        CustomPlanStore.shared.clear()       // schede create con "Crea la tua scheda"
        DraftStore.shared.clear()            // esercizio interrotto e scheda non salvata da riprendere
    }

    /// Cancella tutti gli elementi di un tipo. Se la cancellazione in blocco non riesce si cancellano uno per uno: non deve
    /// restare niente senza che si sappia.
    private static func wipe<T: PersistentModel>(_ type: T.Type, _ context: ModelContext) {
        do { try context.delete(model: type) } catch {
            for row in (try? context.fetch(FetchDescriptor<T>())) ?? [] { context.delete(row) }
        }
    }

    /// Elimina tutti i dati locali dell'app (impostazioni incluse): al riavvio ricompaiono disclaimer e consenso.
    static func deleteAll() {
        deleteHealthData()
        SpotifyService.shared.logout()       // anche il collegamento a Spotify (token nel Portachiavi)
        if let id = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: id)
        }
        AppSettings.shared.reload()          // voce, musica e calibrazioni tornano ai valori predefiniti
        ThemeStore.shared.reload()           // e il tema torna quello predefinito (neutro)
        ProfilePhotoStore.shared.delete()    // anche la foto profilo
        VoiceEngine.shared.applyVoice()
    }
}
