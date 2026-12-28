import Foundation

// Record personali, andamento di un esercizio, settimane di fila e storico per giorno: tutto dallo storico sul telefono.
// Uguale su Android (Records.kt), con gli stessi test. I tempi sono millisecondi dal 1970, come in ProfileStats.

/// Serie svolta, come SetLog su Android (sull'app viene da SetLogRecord).
public struct SetLog: Equatable, Hashable, Sendable {
    public var number: Int
    public var plannedReps: Int
    public var doneReps: Int
    public var stoppedEarly: Bool
    public var durationSeconds: Double
    public var averagePeak: Double
    public var lowConfidence: Bool
    public var weightKg: Double

    public init(number: Int, plannedReps: Int, doneReps: Int, stoppedEarly: Bool, durationSeconds: Double = 0,
                averagePeak: Double = 0, lowConfidence: Bool = false, weightKg: Double = 0) {
        self.number = number; self.plannedReps = plannedReps; self.doneReps = doneReps; self.stoppedEarly = stoppedEarly
        self.durationSeconds = durationSeconds; self.averagePeak = averagePeak; self.lowConfidence = lowConfidence
        self.weightKg = weightKg
    }
}

/// Esercizio svolto, come WorkoutSessionRecord su Android (sull'app viene dal modello SwiftData con lo stesso nome).
public struct SessionLog: Equatable, Identifiable, Sendable {
    public var id: String
    public var startedAt: Int64
    public var endedAt: Int64?
    public var limb: String
    public var plannedSets: Int
    public var plannedReps: Int
    public var restSeconds: Int
    public var exerciseID: String
    public var exerciseName: String
    public var weightKg: Double
    public var sets: [SetLog]
    public var timed: Bool

    public init(id: String, startedAt: Int64, endedAt: Int64? = nil, limb: String = "arm", plannedSets: Int = 0,
                plannedReps: Int = 0, restSeconds: Int = 0, exerciseID: String = "", exerciseName: String = "",
                weightKg: Double = 0, sets: [SetLog] = [], timed: Bool = false) {
        self.id = id; self.startedAt = startedAt; self.endedAt = endedAt; self.limb = limb
        self.plannedSets = plannedSets; self.plannedReps = plannedReps; self.restSeconds = restSeconds
        self.exerciseID = exerciseID; self.exerciseName = exerciseName; self.weightKg = weightKg
        self.sets = sets; self.timed = timed
    }

    /// Vero se almeno una ripetizione e' stata fatta.
    var hasWork: Bool { sets.contains { $0.doneReps > 0 } }

    var stats: StatsSession {
        StatsSession(startedAt: startedAt, exerciseID: exerciseID,
                     sets: sets.map { StatsSet(doneReps: $0.doneReps, weightKg: $0.weightKg) })
    }
}

/// Cosa si misura: peso massimo e massimale stimato (kg), ripetizioni a corpo libero, secondi di tenuta.
public enum RecordKind: String, CaseIterable, Sendable {
    case weight
    case oneRepMax = "e1rm"
    case reps
    case hold
    public var titleKey: String { "records.kind.\(rawValue)" }
}

/// Miglior valore di un esercizio; `reps` = ripetizioni della serie che lo ha dato (0 = conteggio poco affidabile).
public struct PersonalRecord: Equatable, Sendable {
    public let kind: RecordKind
    public let value: Double
    public let reps: Int
    public let at: Int64
    public init(kind: RecordKind, value: Double, reps: Int, at: Int64) {
        self.kind = kind; self.value = value; self.reps = reps; self.at = at
    }
}

/// Record appena battuto, con quello di prima.
public struct NewRecord: Equatable, Sendable {
    public let record: PersonalRecord
    public let previous: PersonalRecord
    public init(record: PersonalRecord, previous: PersonalRecord) { self.record = record; self.previous = previous }
}

/// Riassunto di un esercizio dello storico.
public struct ExerciseSummary: Equatable, Identifiable, Sendable {
    public let exerciseID: String
    public let name: String
    public let sessions: Int
    public let lastAt: Int64
    public let records: [PersonalRecord]
    public var id: String { exerciseID }
}

public struct ProgressPoint: Equatable, Sendable {
    public let at: Int64
    public let value: Double
}

public enum PersonalRecords {
    /// Con piu' ripetizioni la stima del massimale non e' attendibile.
    public static let maxRepsForEstimate = 12
    private static let eps = 1e-6

    /// Massimale stimato (formula di Epley); nil senza peso o con troppe ripetizioni.
    public static func oneRepMax(weightKg: Double, reps: Int) -> Double? {
        if weightKg <= 0 || reps < 1 || reps > maxRepsForEstimate { return nil }
        return reps == 1 ? weightKg : weightKg * (1 + Double(reps) / 30)
    }

    private static func value(_ kind: RecordKind, _ set: SetLog, timed: Bool) -> Double? {
        if set.doneReps <= 0 { return nil }
        switch kind {
        case .hold: return timed ? Double(set.doneReps) : nil
        case .weight: return !timed && set.weightKg > 0 ? set.weightKg : nil
        // Conteggio del sensore poco affidabile: le ripetizioni potrebbero essere sbagliate, quindi non fanno record.
        case .oneRepMax: return !timed && !set.lowConfidence ? oneRepMax(weightKg: set.weightKg, reps: set.doneReps) : nil
        case .reps: return !timed && !set.lowConfidence && set.weightKg <= 0 ? Double(set.doneReps) : nil
        }
    }

    private static func best(_ kind: RecordKind, _ s: SessionLog) -> PersonalRecord? {
        top(s.sets.compactMap { set in
            value(kind, set, timed: s.timed).map {
                PersonalRecord(kind: kind, value: $0, reps: set.lowConfidence ? 0 : set.doneReps, at: s.startedAt)
            }
        })
    }

    /// Il migliore; a parita' di valore vale il primo.
    private static func top(_ list: [PersonalRecord]) -> PersonalRecord? {
        list.reduce(nil as PersonalRecord?) { best, r in best.map { beats(r, $0) ? r : $0 } ?? r }
    }

    /// Valore piu' alto o, per il peso massimo, piu' ripetizioni con lo stesso peso.
    private static func beats(_ r: PersonalRecord, _ top: PersonalRecord) -> Bool {
        if r.value > top.value + eps { return true }
        if r.kind != .weight || r.value < top.value - eps { return false }
        return r.reps > top.reps
    }

    private static func ordered(_ sessions: [SessionLog]) -> [SessionLog] { sessions.sorted { $0.startedAt < $1.startedAt } }

    /// Record di un esercizio nelle sessioni date; a parita' di valore vale la prima volta.
    public static func of(_ sessions: [SessionLog]) -> [PersonalRecord] {
        let list = ordered(sessions)
        return RecordKind.allCases.compactMap { kind in top(list.compactMap { best(kind, $0) }) }
    }

    /// Record battuti in `session`. La prima volta di un esercizio non e' un record: serve un valore da superare.
    public static func newRecords(history: [SessionLog], session: SessionLog) -> [NewRecord] {
        if session.exerciseID.isEmpty { return [] }
        let before = of(history.filter {
            $0.exerciseID == session.exerciseID && $0.id != session.id && $0.startedAt < session.startedAt
        })
        return RecordKind.allCases.compactMap { kind in
            guard let now = best(kind, session), let old = before.first(where: { $0.kind == kind }), beats(now, old) else { return nil }
            return NewRecord(record: now, previous: old)
        }
    }

    /// Esercizi svolti (con almeno una ripetizione), dal piu' recente.
    public static func summaries(_ sessions: [SessionLog]) -> [ExerciseSummary] {
        Dictionary(grouping: sessions.filter { !$0.exerciseID.isEmpty && $0.hasWork }, by: \.exerciseID)
            .compactMap { id, list in
                guard let last = list.max(by: { $0.startedAt < $1.startedAt }) else { return nil }
                return ExerciseSummary(exerciseID: id, name: last.exerciseName, sessions: list.count, lastAt: last.startedAt,
                                       records: of(list))
            }
            .sorted { $0.lastAt != $1.lastAt ? $0.lastAt > $1.lastAt : $0.exerciseID < $1.exerciseID }
    }

    /// Andamento: il miglior valore di ogni sessione dell'esercizio, dalla piu' vecchia.
    public static func progress(_ sessions: [SessionLog], exerciseID: String, kind: RecordKind) -> [ProgressPoint] {
        ordered(sessions.filter { $0.exerciseID == exerciseID })
            .compactMap { s in best(kind, s).map { ProgressPoint(at: s.startedAt, value: $0.value) } }
    }
}

/// Settimane di fila (da lunedi' a domenica) con almeno un allenamento.
public struct TrainingStreak: Equatable, Sendable {
    public let current: Int
    public let best: Int
    public let daysThisWeek: Int
    public init(current: Int, best: Int, daysThisWeek: Int) {
        self.current = current; self.best = best; self.daysThisWeek = daysThisWeek
    }

    public static func of(_ sessions: [SessionLog], now: Int64, zone: TimeZone) -> TrainingStreak {
        let cal = ProfileStats.calendar(zone)
        let today = cal.startOfDay(for: ProfileStats.date(now))
        let days = Set(sessions.filter(\.hasWork).map { cal.startOfDay(for: ProfileStats.date($0.startedAt)) }.filter { $0 <= today })
        func add(_ d: Date, _ n: Int) -> Date { cal.startOfDay(for: cal.date(byAdding: .day, value: n, to: d) ?? d) }
        // weekday: 1 = domenica ... 7 = sabato
        func monday(_ d: Date) -> Date { add(d, -((cal.component(.weekday, from: d) + 5) % 7)) }
        let weeks = Set(days.map(monday))
        func ending(at week: Date) -> Int {
            var n = 0, w = week
            while weeks.contains(w) { n += 1; w = add(w, -7) }
            return n
        }
        let thisWeek = monday(today)
        // La settimana in corso non interrompe la serie finche' non e' finita.
        let current = ending(at: weeks.contains(thisWeek) ? thisWeek : add(thisWeek, -7))
        return TrainingStreak(current: current, best: weeks.map(ending).max() ?? 0, daysThisWeek: days.filter { $0 >= thisWeek }.count)
    }
}

/// Un giorno dello storico, con gli esercizi dal piu' recente. `date` = inizio del giorno.
public struct HistoryDay: Equatable, Identifiable, Sendable {
    public let date: Date
    public let sessions: [SessionLog]
    public let totals: StatsTotals
    public var id: Date { date }
}

public enum HistoryDays {
    /// Giorni con almeno una sessione, dal piu' recente; `query` filtra per `name` (quello mostrato) o per il nome salvato.
    public static func of(_ sessions: [SessionLog], zone: TimeZone, query: String = "",
                          name: (SessionLog) -> String = { $0.exerciseName }) -> [HistoryDay] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        func matches(_ s: String) -> Bool { s.range(of: q, options: .caseInsensitive) != nil }
        let cal = ProfileStats.calendar(zone)
        let shown = sessions.filter { q.isEmpty || matches(name($0)) || matches($0.exerciseName) }
        return Dictionary(grouping: shown) { cal.startOfDay(for: ProfileStats.date($0.startedAt)) }
            .map { day, list in
                HistoryDay(date: day, sessions: list.sorted { $0.startedAt > $1.startedAt },
                           totals: ProfileStats.totals(list.map(\.stats), from: .min, to: .max, zone: zone))
            }
            .sorted { $0.date > $1.date }
    }
}
