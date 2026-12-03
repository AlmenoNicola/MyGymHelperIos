import Foundation

/// Chiavi di localizzazione del disclaimer. Il testo va tradotto nello String Catalog
/// e mostrato: alla prima installazione, nella sezione Informazioni e nella descrizione dell'app su App Store.
public enum Disclaimer {
    public static let titleKey = "disclaimer.title"
    public static let bodyKey = "disclaimer.body"
    public static let acceptedDefaultsKey = "disclaimer.accepted.v1"

    /// Chiave in cui si salva la versione del disclaimer accettata.
    public static let acceptedVersionDefaultsKey = "disclaimer.acceptedVersion"
    /// Versione attuale del disclaimer (condizioni d'uso). Cambiarla a ogni modifica sostanziale del testo:
    /// chi ha accettato una versione diversa deve accettare di nuovo (27 novembre 2026: indicazioni del legale).
    public static let version = "2026-11-27"

    /// Il disclaimer va mostrato se non e' mai stato accettato o se e' stata accettata un'altra versione.
    public static func needsAcceptance(accepted: Bool, acceptedVersion: String?) -> Bool {
        !accepted || acceptedVersion != version
    }

    /// Testo di riferimento in italiano (la traduzione e' nello String Catalog, chiave disclaimer.body).
    public static let referenceTextIT =
        "App per il benessere e il fitness amatoriale, non un dispositivo medico: non fa diagnosi e non sostituisce il parere di un medico, di un nutrizionista o di un personal trainer. Le misure dei sensori sono stime."
}
