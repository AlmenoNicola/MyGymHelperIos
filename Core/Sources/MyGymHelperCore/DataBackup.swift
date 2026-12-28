import Foundation

// Copia dei dati che l'utente salva dove vuole (Impostazioni > Copia dei dati), per esempio per cambiare telefono: i dati
// non vanno nei backup automatici, quindi senza questa copia si perderebbero. Il file non e' cifrato.
// Stesso formato di Android (DataBackup.kt e AppDataCodec): una copia fatta su un telefono si ripristina sull'altro.

/// Profilo con i dati sulla salute (sull'app HealthProfileRecord).
public struct ProfileLog: Equatable, Sendable {
    public var sex: String
    public var age: Int
    public var heightCm: Double
    public var weightKg: Double
    public var activity: Double
    public var goal: String
    public var diets: [String]
    public var goalChosen: Bool
    public init(sex: String = "male", age: Int = 30, heightCm: Double = 170, weightKg: Double = 70, activity: Double = 1.375,
                goal: String = "maintain", diets: [String] = ["omnivore"], goalChosen: Bool = false) {
        self.sex = sex; self.age = age; self.heightCm = heightCm; self.weightKg = weightKg
        self.activity = activity; self.goal = goal; self.diets = diets; self.goalChosen = goalChosen
    }
}

/// Elenco di esercizi (sull'app ExerciseListRecord). Gli id sono testo, come su Android.
public struct ListLog: Equatable, Sendable {
    public var id: String
    public var name: String
    public var items: [WorkoutItem]
    public var createdAt: Int64
    public var autoNext: Bool
    public init(id: String, name: String, items: [WorkoutItem] = [], createdAt: Int64 = 0, autoNext: Bool = true) {
        self.id = id; self.name = name; self.items = items; self.createdAt = createdAt; self.autoNext = autoNext
    }
}

/// Scheda di allenamento (sull'app TrainingPlanRecord).
public struct PlanLog: Equatable, Sendable {
    public var id: String
    public var name: String
    public var createdAt: Int64
    public var plan: TrainingPlan
    public init(id: String, name: String, createdAt: Int64, plan: TrainingPlan) {
        self.id = id; self.name = name; self.createdAt = createdAt; self.plan = plan
    }
}

/// Scheda del nutrizionista (sull'app NutritionPlanRecord).
public struct NutritionLog: Equatable, Sendable {
    public var id: String
    public var createdAt: Int64
    public var plan: ParsedNutritionPlan
    public init(id: String, createdAt: Int64, plan: ParsedNutritionPlan) { self.id = id; self.createdAt = createdAt; self.plan = plan }
}

/// Tutti i dati salvati sul telefono, come AppData su Android.
public struct AppData: Equatable, Sendable {
    public var sessions: [SessionLog] = []
    public var lists: [ListLog] = []
    public var trainingPlans: [PlanLog] = []
    public var nutritionPlan: NutritionLog?
    public var profile: ProfileLog?
    /// Revisione della scheda: solo la data dell'ultimo controllo (proposta e copia di prima valgono sul telefono di partenza).
    public var lastReviewAt: Int64?
    public var customPlans: [CustomPlanRecord] = []
    public var weightLog: [WeightEntry] = []

    public init(sessions: [SessionLog] = [], lists: [ListLog] = [], trainingPlans: [PlanLog] = [],
                nutritionPlan: NutritionLog? = nil, profile: ProfileLog? = nil, lastReviewAt: Int64? = nil,
                customPlans: [CustomPlanRecord] = [], weightLog: [WeightEntry] = []) {
        self.sessions = sessions; self.lists = lists; self.trainingPlans = trainingPlans; self.nutritionPlan = nutritionPlan
        self.profile = profile; self.lastReviewAt = lastReviewAt; self.customPlans = customPlans; self.weightLog = weightLog
    }
}

/// Il ripristino unisce: aggiunge quello che manca senza cambiare quello che c'e' (il profilo lo sceglie l'utente).
public enum DataBackup {
    static let app = "mygymhelper"
    public static let format = 1
    /// Oltre questa dimensione non e' una copia dell'app (anni di allenamenti occupano pochi MB).
    public static let maxBytes = 50 * 1024 * 1024

    public enum Problem: Error, Equatable, Sendable { case notABackup, tooNew }

    /// Copia letta; `discarded` = elementi scartati perche' non validi.
    public struct Content: Equatable, Sendable {
        public let data: AppData
        public let exportedAt: Int64?
        public let discarded: Int
    }

    /// Quanti elementi ci sono (o si aggiungono), per tipo. `exercises` = esercizi svolti nello storico.
    public struct Counts: Equatable, Sendable {
        public let exercises: Int, lists: Int, plans: Int, weights: Int
        public var total: Int { exercises + lists + plans + weights }
        public init(exercises: Int, lists: Int, plans: Int, weights: Int) {
            self.exercises = exercises; self.lists = lists; self.plans = plans; self.weights = weights
        }
        public static func - (a: Counts, b: Counts) -> Counts {
            Counts(exercises: a.exercises - b.exercises, lists: a.lists - b.lists, plans: a.plans - b.plans, weights: a.weights - b.weights)
        }
    }

    public static func counts(_ d: AppData) -> Counts {
        Counts(exercises: d.sessions.count, lists: d.lists.count, plans: d.trainingPlans.count + d.customPlans.count, weights: d.weightLog.count)
    }

    public static func fileName(now: Int64, zone: TimeZone) -> String {
        let c = ProfileStats.calendar(zone).dateComponents([.year, .month, .day], from: ProfileStats.date(now))
        return String(format: "mygymhelper-%04d-%02d-%02d.json", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public static func encode(_ data: AppData, now: Int64) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["app": app, "format": format, "exportedAt": now, "data": json(data)] as [String: Any],
                                   options: [.sortedKeys])
    }

    public static func decode(_ raw: Data, now: Int64) -> Result<Content, Problem> {
        // Alcuni programmi aggiungono un segno invisibile (BOM) all'inizio del file.
        let bytes = raw.starts(with: [0xEF, 0xBB, 0xBF]) ? Data(raw.dropFirst(3)) : raw
        guard let root = (try? JSONSerialization.jsonObject(with: bytes)) as? [String: Any], root["app"] as? String == app,
              let version = JSONValue.int(root["format"]) else { return .failure(.notABackup) }
        if version > format { return .failure(.tooNew) }
        guard let o = root["data"] as? [String: Any] else { return .failure(.notABackup) }
        let read = data(o)
        let clean = sanitize(read, now: now)
        return .success(Content(data: clean, exportedAt: JSONValue.int64(root["exportedAt"]).flatMap { validDate($0, now) ? $0 : nil },
                                discarded: (counts(read) - counts(clean)).total))
    }

    // MARK: Controllo dei valori

    /// 1 gennaio 2015: prima non puo' esserci niente di questa app.
    private static let minDate: Int64 = 1_420_070_400_000
    private static func validDate(_ t: Int64, _ now: Int64) -> Bool { t >= minDate && t <= now + 86_400_000 }

    private static func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }
    private static func kg(_ v: Double) -> Double { clamp(v, 0, WeightSteps.max) }
    private static func positive(_ v: Double) -> Double { clamp(v, 0, 100_000) }
    private static func repsRange(_ timed: Bool) -> ClosedRange<Int> { timed ? WorkoutParameters.holdRange : WorkoutParameters.repsRange }

    /// Il file puo' essere stato modificato o rovinato: valori fuori limite (es. due miliardi di serie) farebbero chiudere
    /// l'app a ogni avvio. Si riportano nei limiti dell'app; gli elementi con una data impossibile si scartano.
    static func sanitize(_ d: AppData, now: Int64) -> AppData {
        func date(_ t: Int64) -> Int64 { clamp(t, 0, now) }
        let maxSets = WorkoutParameters.setsRange.upperBound
        var out = d
        out.sessions = d.sessions.filter { validDate($0.startedAt, now) }.map { s in
            var s = s
            let top = repsRange(s.timed).upperBound
            s.endedAt = s.endedAt.flatMap { $0 >= s.startedAt && validDate($0, now) ? $0 : nil }
            s.plannedSets = clamp(s.plannedSets, 0, maxSets)
            s.plannedReps = clamp(s.plannedReps, 0, top)
            s.restSeconds = clamp(s.restSeconds, 0, WorkoutParameters.restRange.upperBound)
            s.weightKg = kg(s.weightKg)
            s.sets = s.sets.prefix(maxSets).map { l in
                var l = l
                l.plannedReps = clamp(l.plannedReps, 0, top); l.doneReps = clamp(l.doneReps, 0, top)
                l.weightKg = kg(l.weightKg); l.durationSeconds = positive(l.durationSeconds); l.averagePeak = positive(l.averagePeak)
                return l
            }
            return s
        }
        out.lists = d.lists.map { l in
            var l = l
            l.createdAt = date(l.createdAt)
            l.items = l.items.map { i in
                var i = i.with(i.parameters)
                i.kcal = positive(i.kcal)
                return i
            }
            return l
        }
        out.trainingPlans = d.trainingPlans.map { PlanLog(id: $0.id, name: $0.name, createdAt: date($0.createdAt), plan: sanitize($0.plan)) }
        out.nutritionPlan?.createdAt = date(d.nutritionPlan?.createdAt ?? 0)
        if var p = d.profile {
            p.age = clamp(p.age, 18, 100); p.heightCm = clamp(p.heightCm, 120, 230)
            p.weightKg = clamp(p.weightKg, 30, 250); p.activity = clamp(p.activity, 1, 2.5)
            out.profile = p
        }
        out.lastReviewAt = d.lastReviewAt.flatMap { validDate($0, now) ? $0 : nil }
        out.customPlans = d.customPlans.map { c in
            var plan = c.plan
            plan.daysPerWeek = clamp(plan.daysPerWeek, CustomPlanInput.minDays, CustomPlanInput.maxDays)
            plan.days = plan.days.map { day in
                PresetDay(titleKey: day.titleKey, items: day.items.map { i in
                    let p = WorkoutParameters(sets: i.sets, reps: i.reps, restSeconds: i.restSeconds, weightKg: i.weightKg, timed: i.timed).clamped()
                    return PresetItem(i.exerciseID, sets: p.sets, reps: p.reps, restSeconds: p.restSeconds, weightKg: p.weightKg, timed: i.timed)
                })
            }
            return CustomPlanRecord(id: c.id, name: c.name, createdAt: date(c.createdAt), input: c.input.clamped(), plan: plan)
        }
        out.weightLog = d.weightLog.filter { validDate($0.at, now) && $0.kg >= 30 && $0.kg <= 250 }
        return out
    }

    private static func sanitize(_ plan: TrainingPlan) -> TrainingPlan {
        TrainingPlan(days: plan.days.map { day in
            var day = day
            day.entries = day.entries.map { e in
                var e = e
                let r = repsRange(e.timed)
                func reps(_ v: Int?) -> Int? { v.map { clamp($0, r.lowerBound, r.upperBound) } }
                e.sets = e.sets.map { clamp($0, 1, WorkoutParameters.setsRange.upperBound) }
                e.repsMin = reps(e.repsMin); e.repsMax = reps(e.repsMax)
                e.restSeconds = e.restSeconds.map { clamp($0, WorkoutParameters.restRange.lowerBound, WorkoutParameters.restRange.upperBound) }
                e.weightKg = e.weightKg.map(kg)
                e.perSet = e.perSet.prefix(WorkoutParameters.setsRange.upperBound).map { PlanSet(reps: reps($0.reps), weightKg: $0.weightKg.map(kg)) }
                return e
            }
            return day
        })
    }

    // MARK: Unione

    /// Vero se i due profili dicono cose diverse: quale tenere lo sceglie l'utente.
    public static func profilesDiffer(_ current: AppData, _ imported: AppData) -> Bool {
        guard let a = current.profile, let b = imported.profile else { return false }
        return a != b
    }

    /// `current` con in piu' quello che c'e' solo in `imported`; a parita' di id (o di giorno, per le pesate) vale `current`.
    /// `importedProfile`: con due profili diversi vale quello importato. La scheda attiva (la piu' recente) resta quella di `current`.
    public static func merge(_ current: AppData, _ imported: AppData, zone: TimeZone, importedProfile: Bool = false) -> AppData {
        func union<T, K: Hashable>(_ a: [T], _ b: [T], _ key: (T) -> K) -> [T] {
            var known = Set(a.map(key))
            return a + b.filter { known.insert(key($0)).inserted }
        }
        var plans = imported.trainingPlans
        if let active = current.trainingPlans.map(\.createdAt).max() {
            // Piu' recenti di quella attiva: si mettono subito prima, nello stesso ordine.
            let newer = plans.indices.filter { plans[$0].createdAt >= active }.sorted { plans[$0].createdAt > plans[$1].createdAt }
            for (n, i) in newer.enumerated() { plans[i].createdAt = active - 1 - Int64(n) }
        }
        let cal = ProfileStats.calendar(zone)
        return AppData(
            sessions: union(current.sessions, imported.sessions) { $0.id }.sorted { $0.startedAt < $1.startedAt },
            lists: union(current.lists, imported.lists) { $0.id },
            trainingPlans: union(current.trainingPlans, plans) { $0.id },
            nutritionPlan: current.nutritionPlan ?? imported.nutritionPlan,
            profile: importedProfile ? imported.profile ?? current.profile : current.profile ?? imported.profile,
            lastReviewAt: current.lastReviewAt ?? imported.lastReviewAt,
            customPlans: union(current.customPlans, imported.customPlans) { $0.id },
            weightLog: union(current.weightLog, imported.weightLog) { ProfileStats.dayKey($0.at, cal) }
                .sorted { $0.at < $1.at }.suffix(WeightLog.maxEntries))
    }

    // MARK: JSON (come AppDataCodec su Android)

    /// Id di Android e iPhone nello stesso modo (minuscolo). Un id che non e' un UUID ne diventa uno, sempre lo stesso:
    /// ripristinando due volte non si raddoppia niente.
    static func uuid(_ v: Any?) -> UUID {
        guard let s = v as? String else { return UUID() }
        if let u = UUID(uuidString: s) { return u }
        var hash: [UInt64] = [0xcbf2_9ce4_8422_2325, 0x9e37_79b9_7f4a_7c15]
        for b in s.utf8 { for i in 0..<2 { hash[i] = (hash[i] ^ UInt64(b)) &* 0x100_0000_01b3 } }
        let b = hash.flatMap { h in (0..<8).map { UInt8(truncatingIfNeeded: h >> ($0 * 8)) } }
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }

    /// Id salvato nella copia.
    public static func id(_ u: UUID) -> String { u.uuidString.lowercased() }

    private static func orNull(_ v: Any?) -> Any { v ?? NSNull() }
    private static func finite(_ v: Double) -> Double { v.isFinite ? v : 0 }     // il JSON non ammette altro
    private static func json(_ t: SetTarget) -> [String: Any] { ["reps": t.reps, "weightKg": finite(t.weightKg)] }

    private static func json(_ d: AppData) -> [String: Any] {
        [
            "version": 1,
            "sessions": d.sessions.map { s in
                ["id": s.id, "startedAt": s.startedAt, "endedAt": orNull(s.endedAt), "limb": s.limb, "plannedSets": s.plannedSets,
                 "plannedReps": s.plannedReps, "restSeconds": s.restSeconds, "exerciseId": s.exerciseID,
                 "exerciseName": s.exerciseName, "weightKg": finite(s.weightKg), "timed": s.timed,
                 "sets": s.sets.map { l in
                     ["number": l.number, "plannedReps": l.plannedReps, "doneReps": l.doneReps, "stoppedEarly": l.stoppedEarly,
                      "durationSeconds": finite(l.durationSeconds), "averagePeak": finite(l.averagePeak),
                      "lowConfidence": l.lowConfidence, "weightKg": finite(l.weightKg)] as [String: Any]
                 }] as [String: Any]
            },
            "lists": d.lists.map { l in
                ["id": l.id, "name": l.name, "createdAt": l.createdAt, "autoNext": l.autoNext,
                 "items": l.items.map { i in
                     ["id": id(i.id), "exerciseId": i.exerciseID, "sets": i.sets, "reps": i.reps, "restSeconds": i.restSeconds,
                      "weightKg": finite(i.weightKg), "done": i.done, "kcal": finite(i.kcal), "movement": orNull(i.movement?.rawValue),
                      "timed": i.timed, "perSet": i.perSet.map { json($0) }] as [String: Any]
                 }] as [String: Any]
            },
            "trainingPlans": d.trainingPlans.map { p in
                ["id": p.id, "name": p.name, "createdAt": p.createdAt, "plan": ["days": p.plan.days.map { day in
                    ["id": id(day.id), "title": day.title, "entries": day.entries.map { e in
                        ["id": id(e.id), "name": e.name, "sets": orNull(e.sets), "repsMin": orNull(e.repsMin), "repsMax": orNull(e.repsMax),
                         "restSeconds": orNull(e.restSeconds), "weightKg": orNull(e.weightKg.map(finite)),
                         "exerciseId": orNull(e.exerciseID), "timed": e.timed,
                         "perSet": e.perSet.map { ["reps": orNull($0.reps), "weightKg": orNull($0.weightKg.map(finite))] as [String: Any] }
                        ] as [String: Any]
                    }] as [String: Any]
                }] as [String: Any]] as [String: Any]
            },
            "nutritionPlan": orNull(d.nutritionPlan.map { n in
                ["id": n.id, "createdAt": n.createdAt, "plan": [
                    "calories": orNull(n.plan.calories), "proteinG": orNull(n.plan.proteinG), "carbsG": orNull(n.plan.carbsG),
                    "fatG": orNull(n.plan.fatG),
                    "meals": n.plan.meals.map { ["id": id($0.id), "name": $0.name, "items": $0.items] as [String: Any] }
                ] as [String: Any]] as [String: Any]
            }),
            "profile": orNull(d.profile.map { p in
                ["sex": p.sex, "age": p.age, "heightCm": finite(p.heightCm), "weightKg": finite(p.weightKg), "activity": finite(p.activity),
                 "goal": p.goal, "diets": p.diets, "goalChosen": p.goalChosen] as [String: Any]
            }),
            "planReview": ["lastCheckAt": orNull(d.lastReviewAt)] as [String: Any],
            "customPlans": CustomPlanCodec.encode(d.customPlans),
            "weightLog": d.weightLog.map { ["at": $0.at, "kg": finite($0.kg)] as [String: Any] }
        ]
    }

    private static func objects(_ v: Any?) -> [[String: Any]] { (v as? [Any] ?? []).compactMap { $0 as? [String: Any] } }
    private static func strings(_ v: Any?) -> [String] { (v as? [Any] ?? []).compactMap { $0 as? String } }

    private static func data(_ o: [String: Any]) -> AppData {
        typealias J = JSONValue
        var d = AppData()
        d.sessions = objects(o["sessions"]).compactMap { s in
            guard let start = J.int64(s["startedAt"]) else { return nil }
            return SessionLog(
                id: id(uuid(s["id"])), startedAt: start, endedAt: J.int64(s["endedAt"]), limb: s["limb"] as? String ?? "arm",
                plannedSets: J.int(s["plannedSets"]) ?? 0, plannedReps: J.int(s["plannedReps"]) ?? 0, restSeconds: J.int(s["restSeconds"]) ?? 0,
                exerciseID: s["exerciseId"] as? String ?? "", exerciseName: s["exerciseName"] as? String ?? "",
                weightKg: J.num(s["weightKg"]) ?? 0,
                sets: objects(s["sets"]).map { l in
                    SetLog(number: J.int(l["number"]) ?? 0, plannedReps: J.int(l["plannedReps"]) ?? 0, doneReps: J.int(l["doneReps"]) ?? 0,
                           stoppedEarly: l["stoppedEarly"] as? Bool ?? false, durationSeconds: J.num(l["durationSeconds"]) ?? 0,
                           averagePeak: J.num(l["averagePeak"]) ?? 0, lowConfidence: l["lowConfidence"] as? Bool ?? false,
                           // Dati salvati prima delle serie diverse: il peso della serie e' quello della sessione.
                           weightKg: J.num(l["weightKg"]) ?? J.num(s["weightKg"]) ?? 0)
                },
                timed: s["timed"] as? Bool ?? false)
        }
        d.lists = objects(o["lists"]).compactMap { l in
            guard let name = l["name"] as? String else { return nil }
            let def = WorkoutItem.defaultParameters
            // Formato precedente di Android: solo "exerciseIds" (diventano esercizi con i parametri di partenza).
            let items = l["items"] is [Any] ? objects(l["items"]).compactMap { i -> WorkoutItem? in
                guard let ex = i["exerciseId"] as? String else { return nil }
                return WorkoutItem(id: uuid(i["id"]), exerciseID: ex, sets: J.int(i["sets"]) ?? def.sets, reps: J.int(i["reps"]) ?? def.reps,
                                   restSeconds: J.int(i["restSeconds"]) ?? def.restSeconds, weightKg: J.num(i["weightKg"]) ?? def.weightKg,
                                   done: i["done"] as? Bool ?? false,
                                   perSet: objects(i["perSet"]).compactMap { t in
                                       J.int(t["reps"]).map { SetTarget(reps: $0, weightKg: J.num(t["weightKg"]) ?? 0) }
                                   },
                                   kcal: J.num(i["kcal"]) ?? 0, movement: (i["movement"] as? String).flatMap(MovementAxis.init(rawValue:)),
                                   timed: i["timed"] as? Bool ?? false)
            } : strings(l["exerciseIds"]).map { WorkoutItem(exerciseID: $0) }
            return ListLog(id: id(uuid(l["id"])), name: name, items: items, createdAt: J.int64(l["createdAt"]) ?? 0,
                           autoNext: l["autoNext"] as? Bool ?? false)
        }
        d.trainingPlans = objects(o["trainingPlans"]).compactMap { t in
            guard let p = t["plan"] as? [String: Any] else { return nil }
            let days = objects(p["days"]).map { day in
                PlanDay(id: uuid(day["id"]), title: day["title"] as? String ?? "", entries: objects(day["entries"]).compactMap { e in
                    guard let name = e["name"] as? String else { return nil }
                    return PlanEntry(id: uuid(e["id"]), name: name, sets: J.int(e["sets"]), repsMin: J.int(e["repsMin"]),
                                     repsMax: J.int(e["repsMax"]), restSeconds: J.int(e["restSeconds"]), weightKg: J.num(e["weightKg"]),
                                     exerciseID: e["exerciseId"] as? String,
                                     perSet: objects(e["perSet"]).map { PlanSet(reps: J.int($0["reps"]), weightKg: J.num($0["weightKg"])) },
                                     timed: e["timed"] as? Bool ?? false)
                })
            }
            return PlanLog(id: id(uuid(t["id"])), name: t["name"] as? String ?? "", createdAt: J.int64(t["createdAt"]) ?? 0,
                           plan: TrainingPlan(days: days))
        }
        if let n = o["nutritionPlan"] as? [String: Any], let p = n["plan"] as? [String: Any] {
            d.nutritionPlan = NutritionLog(id: id(uuid(n["id"])), createdAt: J.int64(n["createdAt"]) ?? 0, plan: ParsedNutritionPlan(
                calories: J.int(p["calories"]), proteinG: J.int(p["proteinG"]), carbsG: J.int(p["carbsG"]), fatG: J.int(p["fatG"]),
                meals: objects(p["meals"]).map { ParsedMeal(id: uuid($0["id"]), name: $0["name"] as? String ?? "", items: strings($0["items"])) }))
        }
        if let p = o["profile"] as? [String: Any] {
            let def = ProfileLog(), diets = strings(p["diets"])
            d.profile = ProfileLog(sex: p["sex"] as? String ?? def.sex, age: J.int(p["age"]) ?? def.age,
                                   heightCm: J.num(p["heightCm"]) ?? def.heightCm, weightKg: J.num(p["weightKg"]) ?? def.weightKg,
                                   activity: J.num(p["activity"]) ?? def.activity, goal: p["goal"] as? String ?? def.goal,
                                   diets: diets.isEmpty ? def.diets : diets, goalChosen: p["goalChosen"] as? Bool ?? false)
        }
        d.lastReviewAt = J.int64((o["planReview"] as? [String: Any])?["lastCheckAt"])
        d.customPlans = CustomPlanCodec.decode(o["customPlans"])
        d.weightLog = objects(o["weightLog"]).compactMap { w in
            guard let at = J.int64(w["at"]), let kg = J.num(w["kg"]) else { return nil }
            return WeightEntry(at: at, kg: kg)
        }.sorted { $0.at < $1.at }
        return d
    }
}

/// Numeri letti da un JSON che puo' contenere di tutto: fuori dai limiti di Int si fermano al limite invece di
/// interrompere l'app.
enum JSONValue {
    static func num(_ v: Any?) -> Double? {
        guard let n = v as? NSNumber, n.doubleValue.isFinite else { return nil }
        return n.doubleValue
    }
    static func int64(_ v: Any?) -> Int64? {
        guard let d = num(v) else { return nil }
        if d >= 9.2e18 { return .max }
        if d <= -9.2e18 { return .min }
        return Int64(d)
    }
    static func int(_ v: Any?) -> Int? { int64(v).map { Int($0) } }
}
