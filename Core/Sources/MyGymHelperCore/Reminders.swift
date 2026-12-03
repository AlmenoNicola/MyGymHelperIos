import Foundation

/// Impostazioni del promemoria degli allenamenti (30 novembre 2026). Non sono dati sanitari: restano nelle impostazioni
/// del telefono. `times` = giorni di allenamento (1 = lunedi' ... 7 = domenica) con l'orario dell'allenamento in minuti
/// dalla mezzanotte; `leadMinutes` = anticipo della notifica (30, 60 o 120 minuti). Uguale su Android (Reminders.kt).
public struct ReminderSettings: Equatable, Sendable {
    public var enabled: Bool
    public var times: [Int: Int]
    public var leadMinutes: Int
    public init(enabled: Bool = false, times: [Int: Int] = [:], leadMinutes: Int = ReminderRules.defaultLead) {
        self.enabled = enabled; self.times = times; self.leadMinutes = leadMinutes
    }
}

/// Notifica da programmare: quando mandarla e a che ora e' l'allenamento (minuti dalla mezzanotte).
public struct ReminderEvent: Equatable, Sendable {
    public let at: Date
    public let workoutMinutes: Int
    public init(at: Date, workoutMinutes: Int) { self.at = at; self.workoutMinutes = workoutMinutes }
}

/// Regole del promemoria (stesse costanti e casi di test di Android).
public enum ReminderRules {
    /// La notifica non arriva mai prima delle 7:00.
    public static let earliestMinutes = 7 * 60
    /// Anticipi possibili: 30 minuti, 1 ora, 2 ore.
    public static let leadChoices = [30, 60, 120]
    public static let defaultLead = 120
    /// Orario proposto per un giorno appena scelto: 18:00.
    public static let defaultTime = 18 * 60

    /// Chiavi delle impostazioni (stesse su Android).
    public static let keyEnabled = "reminder.enabled"
    public static let keyTimes = "reminder.times"
    public static let keyLead = "reminder.lead"
    /// Passo "Vuoi un promemoria?" gia' mostrato (o promemoria gia' impostato).
    public static let keyAsked = "reminder.asked"

    /// Minuti dalla mezzanotte in cui mandare la notifica: `lead` minuti prima dell'allenamento, ma mai prima delle 7:00.
    /// Se cosi' la notifica arriverebbe all'ora dell'allenamento o dopo (allenamento alle 7:00 o prima) non si manda: nil.
    public static func notifyMinutes(workout: Int, lead: Int) -> Int? {
        let at = max(workout - lead, earliestMinutes)
        return at < workout ? at : nil
    }

    /// Giorno della settimana come su Android (1 = lunedi' ... 7 = domenica) dal `weekday` di Calendar (1 = domenica).
    public static func isoWeekday(_ date: Date, calendar: Calendar) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7 + 1
    }

    /// Notifiche dei prossimi `days` giorni dopo `now` (oggi compreso), in ordine di tempo; vuoto se il promemoria e'
    /// spento. Una notifica che cade proprio in `now` non conta (e' quella appena mandata).
    /// Su iOS l'app non si risveglia all'ora della notifica: si programmano in anticipo le notifiche di una settimana e
    /// si riprogrammano a ogni apertura e a fine allenamento (vedi ReminderService).
    public static func upcoming(_ settings: ReminderSettings, now: Date, calendar: Calendar = .current,
                                days: Int = 8) -> [ReminderEvent] {
        guard settings.enabled else { return [] }
        let start = calendar.startOfDay(for: now)
        var out: [ReminderEvent] = []
        for offset in 0..<max(days, 0) {
            guard let date = calendar.date(byAdding: .day, value: offset, to: start),
                  let workout = settings.times[isoWeekday(date, calendar: calendar)],
                  let minutes = notifyMinutes(workout: workout, lead: settings.leadMinutes),
                  let at = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: date),
                  at > now else { continue }
            out.append(ReminderEvent(at: at, workoutMinutes: workout))
        }
        return out
    }

    /// Prossima notifica dopo `now` (entro 8 giorni), o nil se il promemoria e' spento o nessun giorno ne prevede una.
    public static func next(_ settings: ReminderSettings, now: Date, calendar: Calendar = .current) -> ReminderEvent? {
        upcoming(settings, now: now, calendar: calendar).first
    }

    /// Si manda la notifica solo se oggi non risulta gia' un allenamento nello storico (`sessionDates` = date degli allenamenti).
    public static func shouldNotify(sessionDates: [Date], today: Date, calendar: Calendar = .current) -> Bool {
        !sessionDates.contains { calendar.isDate($0, inSameDayAs: today) }
    }

    /// Giorni proposti dagli allenamenti a settimana di "Crea la tua scheda" (1 = lunedi'): 1 Mer; 2 Mar Gio; 3 Lun Mer Ven;
    /// 4 Lun Mar Gio Ven; 5 Lun-Ven; 6 Lun-Sab; 7 tutti. Fuori da 1-7: nessuno.
    public static func suggestedDays(perWeek: Int) -> [Int] {
        switch perWeek {
        case 1: return [3]
        case 2: return [2, 4]
        case 3: return [1, 3, 5]
        case 4: return [1, 2, 4, 5]
        case 5: return Array(1...5)
        case 6: return Array(1...6)
        case 7: return Array(1...7)
        default: return []
        }
    }

    /// Giorni e orari nel formato salvato: "1=1080,3=1080" (giorno=minuti), in ordine di giorno.
    public static func encodeTimes(_ times: [Int: Int]) -> String {
        times.filter { (1...7).contains($0.key) && (0..<(24 * 60)).contains($0.value) }
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: ",")
    }

    /// Lettura di `encodeTimes`: le parti non valide si ignorano.
    public static func decodeTimes(_ raw: String?) -> [Int: Int] {
        guard let raw, !raw.trimmingCharacters(in: .whitespaces).isEmpty else { return [:] }
        var out: [Int: Int] = [:]
        for part in raw.split(separator: ",") {
            let kv = part.trimmingCharacters(in: .whitespaces).split(separator: "=", omittingEmptySubsequences: false)
            guard kv.count == 2,
                  let day = Int(kv[0].trimmingCharacters(in: .whitespaces)),
                  let minutes = Int(kv[1].trimmingCharacters(in: .whitespaces)),
                  (1...7).contains(day), (0..<(24 * 60)).contains(minutes) else { continue }
            out[day] = minutes
        }
        return out
    }

    /// Anticipo valido (uno di `leadChoices`); altrimenti quello predefinito.
    public static func validLead(_ minutes: Int) -> Int { leadChoices.contains(minutes) ? minutes : defaultLead }
}
