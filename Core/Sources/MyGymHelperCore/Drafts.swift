import Foundation

// Bozze per riprendere il lavoro interrotto (19 novembre 2026): se il sistema chiude l'app in background (per esempio
// durante una chiamata) o l'utente la chiude a meta' allenamento, riaprendola si propone "Riprendi" o "Scarta".
// Uguale su Android (Drafts.kt). Sono dati sulla salute: l'app le scrive solo con il consenso, nella cartella dei dati
// esclusa dai backup (DraftStore nell'app).

/// Serie gia' fatta di un esercizio interrotto, con le misure del sensore (come SetLog su Android / SetLogRecord nell'app).
public struct DraftSetLog: Codable, Equatable, Sendable {
    public var number: Int
    public var plannedReps: Int
    public var doneReps: Int
    public var stoppedEarly: Bool
    public var durationSeconds: Double
    public var averagePeak: Double
    public var lowConfidence: Bool
    public var weightKg: Double

    public init(number: Int, plannedReps: Int, doneReps: Int, stoppedEarly: Bool, durationSeconds: Double,
                averagePeak: Double = 0, lowConfidence: Bool = false, weightKg: Double = 0) {
        self.number = number; self.plannedReps = plannedReps; self.doneReps = doneReps; self.stoppedEarly = stoppedEarly
        self.durationSeconds = durationSeconds; self.averagePeak = averagePeak; self.lowConfidence = lowConfidence
        self.weightKg = weightKg
    }
}

/// Esercizio interrotto a meta'. `records` = serie gia' fatte (con le misure del sensore); si riprende dalla pausa
/// prima della serie successiva. `exerciseID` vuoto = conteggio libero.
public struct SessionDraft: Codable, Equatable, Sendable {
    public var savedAt: Date
    public var startedAt: Date
    public var exerciseID: String
    public var exerciseName: String
    public var position: SensorPosition
    /// Parametri (con `timed`): salvati come serie singole per restare leggibili con Codable.
    public var sets: Int
    public var reps: Int
    public var restSeconds: Int
    public var weightKg: Double
    public var perSet: [SetTarget]
    public var timed: Bool
    public var axis: MovementAxis
    public var listID: UUID?
    public var itemID: UUID?
    public var records: [DraftSetLog]

    public init(savedAt: Date, startedAt: Date, exerciseID: String, exerciseName: String, position: SensorPosition,
                parameters: WorkoutParameters, axis: MovementAxis, listID: UUID? = nil, itemID: UUID? = nil,
                records: [DraftSetLog] = []) {
        self.savedAt = savedAt; self.startedAt = startedAt; self.exerciseID = exerciseID; self.exerciseName = exerciseName
        self.position = position
        self.sets = parameters.sets; self.reps = parameters.reps; self.restSeconds = parameters.restSeconds
        self.weightKg = parameters.weightKg; self.perSet = parameters.perSet; self.timed = parameters.timed
        self.axis = axis; self.listID = listID; self.itemID = itemID; self.records = records
    }

    public var parameters: WorkoutParameters {
        WorkoutParameters(sets: sets, reps: reps, restSeconds: restSeconds, weightKg: weightKg, perSet: perSet, timed: timed)
    }

    /// Serie gia' fatte.
    public var doneSets: Int { records.count }

    /// Serie previste.
    public var totalSets: Int { parameters.targets.count }

    /// Serie fatte come le usa la macchina a stati (SessionEngine.restore).
    public var setRecords: [SetRecord] {
        records.map { SetRecord(number: $0.number, plannedReps: $0.plannedReps, doneReps: $0.doneReps,
                                stoppedEarly: $0.stoppedEarly, durationSeconds: $0.durationSeconds) }
    }
}

/// Scheda scritta a mano non ancora salvata. `recordID` = scheda gia' salvata in modifica (nil = scheda nuova);
/// `customID` = scheda "Su misura" in modifica (id di CustomPlanRecord).
public struct PlanDraft: Codable, Equatable, Sendable {
    public var savedAt: Date
    public var name: String
    public var plan: TrainingPlan
    public var recordID: UUID?
    public var customID: String?
    public init(savedAt: Date, name: String, plan: TrainingPlan, recordID: UUID? = nil, customID: String? = nil) {
        self.savedAt = savedAt; self.name = name; self.plan = plan; self.recordID = recordID; self.customID = customID
    }
}

public struct Drafts: Codable, Equatable, Sendable {
    /// Versione del formato del file.
    public var version: Int = 1
    public var session: SessionDraft?
    public var plan: PlanDraft?
    public init(session: SessionDraft? = nil, plan: PlanDraft? = nil) { self.session = session; self.plan = plan }
}

public enum DraftRules {
    /// Dopo 6 ore una bozza non si propone piu' (l'allenamento e' ormai finito).
    public static let maxAge: TimeInterval = 6 * 3600

    /// Vero se la bozza salvata a `savedAt` si puo' ancora riprendere a `now`.
    public static func isFresh(_ savedAt: Date, now: Date) -> Bool {
        now >= savedAt && now.timeIntervalSince(savedAt) <= maxAge
    }

    /// Bozze ancora valide a `now` (le altre si scartano).
    public static func fresh(_ d: Drafts, now: Date) -> Drafts {
        let session = d.session.flatMap { s in
            isFresh(s.savedAt, now: now) && s.doneSets >= 1 && s.doneSets < s.totalSets ? s : nil
        }
        let plan = d.plan.flatMap { p in isFresh(p.savedAt, now: now) ? p : nil }
        return Drafts(session: session, plan: plan)
    }
}

/// Conversione JSON delle bozze (file a parte rispetto ai dati, cosi' si scrive spesso senza riscrivere tutto).
public enum DraftCodec {
    public static func encode(_ d: Drafts) -> Data {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .millisecondsSince1970
        return (try? e.encode(d)) ?? Data()
    }

    /// Testo non valido -> nessuna bozza.
    public static func decode(_ data: Data) -> Drafts {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .millisecondsSince1970
        return (try? d.decode(Drafts.self, from: data)) ?? Drafts()
    }
}
