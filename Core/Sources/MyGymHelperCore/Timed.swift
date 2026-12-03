import Foundation

/// Esercizi a tempo (19 novembre 2026): plank, isometrici, sospensioni alla sbarra e stretching si fanno tenendo una
/// posizione, non a ripetizioni. Sono gia' "a tempo" quando si aggiungono (3 x 30 s); l'utente puo' sempre cambiare
/// tra "Ripetizioni" e "Tempo" nella modifica dell'esercizio. Uguale su Android (TimedRules in Timed.kt).
public enum TimedRules {
    /// Esercizi del catalogo a tempo indicati uno per uno (oltre alle parole chiave di `isTimedByDefault`).
    public static let timedIDs: Set<String> = [
        "seed-plank",
        "fedb-One_Handed_Hang",
        "fedb-Isometric_Chest_Squeezes",
        "fedb-Isometric_Neck_Exercise_-_Front_And_Back",
        "fedb-Isometric_Neck_Exercise_-_Sides"
    ]

    /// Vero se l'esercizio di solito si fa a tempo:
    /// - e' in `timedIDs`;
    /// - l'id contiene "plank" (non i piegamenti che finiscono in plank, es. "Push_Up_to_Side_Plank"), "wall_sit",
    ///   "hollow_hold" o "dead_hang";
    /// - e' uno stretching (categoria "stretching"), tranne quelli dinamici (id con "dynamic").
    public static func isTimedByDefault(_ exercise: CatalogExercise) -> Bool {
        if timedIDs.contains(exercise.id) { return true }
        let id = exercise.id.lowercased()
        if id.contains("plank") && !id.contains("push") { return true }
        if id.contains("wall_sit") || id.contains("hollow_hold") || id.contains("dead_hang") { return true }
        return exercise.category == "stretching" && !id.contains("dynamic")
    }

    /// Secondi rimasti in una serie a tempo (mai sotto zero).
    public static func remaining(target: Int, elapsed: Int) -> Int { Swift.max(target - elapsed, 0) }

    /// Testo breve di una serie a tempo: 45 -> "45 s", 90 -> "1:30".
    public static func format(_ seconds: Int) -> String {
        let s = Swift.max(seconds, 0)
        return s < 60 ? "\(s) s" : "\(s / 60):" + String(format: "%02d", s % 60)
    }
}
