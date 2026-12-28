import XCTest
@testable import MyGymHelperCore

/// Record, costanza, storico e copia dei dati: stessi casi di RecordsTests.kt su Android.
final class RecordsTests: XCTestCase {
    private let zone = TimeZone(identifier: "Europe/Rome")!
    private var cal: Calendar { ProfileStats.calendar(zone) }
    /// Lunedi' 30 novembre 2026, piu' `day` giorni, all'ora indicata.
    private func at(_ day: Int, _ hour: Int = 18, _ minute: Int = 0) -> Int64 {
        ProfileStats.millis(cal.date(from: DateComponents(year: 2026, month: 11, day: 30 + day, hour: hour, minute: minute))!)
    }
    private func uuid(_ s: String) -> String { DataBackup.id(DataBackup.uuid(s)) }

    private func session(_ day: Int, _ sets: [(Int, Double)], ex: String = "bench", timed: Bool = false, hour: Int = 18, low: Bool = false) -> SessionLog {
        SessionLog(id: uuid("\(ex)-\(day)-\(hour)"), startedAt: at(day, hour), plannedSets: sets.count, plannedReps: 10, restSeconds: 60,
                   exerciseID: ex, exerciseName: ex.capitalized,
                   sets: sets.enumerated().map { i, s in
                       SetLog(number: i + 1, plannedReps: 10, doneReps: s.0, stoppedEarly: false, durationSeconds: 20, averagePeak: 1,
                              lowConfidence: low, weightKg: s.1)
                   }, timed: timed)
    }

    func testOneRepMaxEstimate() {
        XCTAssertEqual(PersonalRecords.oneRepMax(weightKg: 100, reps: 1), 100)
        XCTAssertEqual(PersonalRecords.oneRepMax(weightKg: 80, reps: 10)!, 80 * (1 + 10 / 30.0), accuracy: 1e-9)
        XCTAssertNil(PersonalRecords.oneRepMax(weightKg: 80, reps: 13))
        XCTAssertNil(PersonalRecords.oneRepMax(weightKg: 0, reps: 5))
        XCTAssertNil(PersonalRecords.oneRepMax(weightKg: 80, reps: 0))
    }

    func testBestValues() {
        let r = PersonalRecords.of([session(0, [(10, 60), (5, 80), (8, 80)]), session(2, [(8, 80), (0, 200)])])
        // Serie senza ripetizioni ignorata; a parita' di peso contano le ripetizioni e poi la prima volta.
        XCTAssertEqual(r.first { $0.kind == .weight }, PersonalRecord(kind: .weight, value: 80, reps: 8, at: at(0)))
        XCTAssertEqual(r.map(\.kind), [.weight, .oneRepMax])
    }

    func testNewRecordsNeedSomethingToBeat() {
        let first = session(0, [(10, 60)]), second = session(2, [(10, 62.5)])
        XCTAssertEqual(PersonalRecords.newRecords(history: [], session: first), [])
        let n = PersonalRecords.newRecords(history: [first, second], session: second)
        XCTAssertEqual(n.map(\.record.kind), [.weight, .oneRepMax]); XCTAssertEqual(n[0].previous.value, 60)
        func kinds(_ s: SessionLog) -> [RecordKind] { PersonalRecords.newRecords(history: [first], session: s).map(\.record.kind) }
        XCTAssertEqual(kinds(session(3, [(10, 60)])), [])
        XCTAssertEqual(kinds(session(3, [(10, 90)], ex: "squat")), [])
        XCTAssertEqual(kinds(session(3, [(15, 60)])), [.weight])
        XCTAssertEqual(kinds(session(3, [(12, 60)])), [.weight, .oneRepMax])
    }

    func testBodyweightTimedAndUnreliableCounts() {
        let push = [session(0, [(10, 0)], ex: "push"), session(1, [(14, 0)], ex: "push")]
        XCTAssertEqual(PersonalRecords.newRecords(history: push, session: push[1]).map(\.record.kind), [.reps])
        let plank = [session(0, [(30, 0)], ex: "plank", timed: true), session(1, [(45, 0)], ex: "plank", timed: true)]
        XCTAssertEqual(PersonalRecords.newRecords(history: plank, session: plank[1]),
                       [NewRecord(record: PersonalRecord(kind: .hold, value: 45, reps: 45, at: at(1)),
                                  previous: PersonalRecord(kind: .hold, value: 30, reps: 30, at: at(0)))])
        // Il peso lo sceglie l'utente e vale; le ripetizioni contate male no.
        XCTAssertEqual(PersonalRecords.of([session(0, [(12, 60)], low: true), session(1, [(30, 0)], low: true)]),
                       [PersonalRecord(kind: .weight, value: 60, reps: 0, at: at(0))])
    }

    func testSummariesAndProgress() {
        let all = [session(3, [(10, 65)]), session(0, [(10, 60)]), session(1, [(12, 0)], ex: "push"), session(4, [(0, 20)], ex: "curl"), session(5, [(10, 0)], ex: "")]
        let s = PersonalRecords.summaries(all)
        XCTAssertEqual(s.map(\.exerciseID), ["bench", "push"]); XCTAssertEqual(s.map(\.sessions), [2, 1])
        XCTAssertEqual(PersonalRecords.progress(all, exerciseID: "bench", kind: .weight).map(\.value), [60, 65])
        XCTAssertEqual(PersonalRecords.progress(all, exerciseID: "bench", kind: .hold), [])
    }

    func testWeeklyStreak() {
        let now = at(1)
        func streak(_ s: [SessionLog], _ t: Int64) -> TrainingStreak { TrainingStreak.of(s, now: t, zone: zone) }
        XCTAssertEqual(streak([], now), TrainingStreak(current: 0, best: 0, daysThisWeek: 0))
        let past = [1, 2, 3, 6, 7].map { session(-7 * $0 + 6, [(10, 1)]) }       // a cavallo del cambio dell'ora
        XCTAssertEqual(streak(past, now), TrainingStreak(current: 3, best: 3, daysThisWeek: 0))
        XCTAssertEqual(streak(past + [session(0, [(10, 1)]), session(0, [(10, 1)], hour: 19)], now), TrainingStreak(current: 4, best: 4, daysThisWeek: 1))
        XCTAssertEqual(streak(past, at(8)), TrainingStreak(current: 0, best: 3, daysThisWeek: 0))
        XCTAssertEqual(streak(past + [session(0, [(0, 1)])], now).current, 3)
    }

    func testHistoryByDay() {
        let all = [session(0, [(10, 60)], hour: 9), session(0, [(10, 20)], ex: "curl", hour: 10), session(1, [(5, 60)])]
        let d = HistoryDays.of(all, zone: zone)
        XCTAssertEqual(d.map { cal.component(.day, from: $0.date) }, [1, 30])
        XCTAssertEqual(d[1].sessions.map(\.exerciseID), ["curl", "bench"]); XCTAssertEqual(d[1].totals.volumeKg, 800)
        XCTAssertEqual(HistoryDays.of(all, zone: zone, query: " CUR ").map(\.sessions.count), [1])
        func found(_ q: String) -> Int { HistoryDays.of([all[0]], zone: zone, query: q) { _ in "Panca piana" }.count }
        XCTAssertEqual([found("panca"), found("bench"), found("squat")], [1, 1, 0])
    }

    private func sample(_ done: Int, reps: Int = 10, stopped: Bool = false, last: Double = 1, planned: Int = 4, at date: Date = Date()) -> SessionSample {
        SessionSample(date: date, weightKg: 60, sets: (0..<done).map { i in
            let end = i == done - 1
            return SessionSetSample(doneReps: end ? reps : 10, plannedReps: 10, stoppedEarly: end && stopped, averagePeak: end ? last : 1)
        }, plannedSets: planned)
    }

    func testCutShortWorkoutIsNotACompletedOne() {
        func advise(_ s: SessionSample) -> AdaptiveAdvice {
            AdaptiveCoach.advise(history: [s], isCompound: true, defaultSets: 4, defaultReps: 10)
        }
        let a = advise(sample(2))
        XCTAssertEqual(a.weightKg, 60); XCTAssertEqual(a.sets, 4); XCTAssertEqual(a.reasonKeys, ["coach.cutshort"])
        XCTAssertEqual(advise(sample(2, planned: 2)).reasonKeys, ["coach.progress"])
        XCTAssertEqual(advise(sample(2, reps: 7, stopped: true)).reasonKeys, ["coach.keep"])
        XCTAssertEqual(advise(sample(2, last: 0.5)).reasonKeys, ["coach.highfatigue"])
        let done = Array(repeating: SetOutcome(plannedReps: 10, doneReps: 10, stoppedEarly: false), count: 2)
        XCTAssertEqual(FixedCoaching.advise(sets: done, isCompound: true, isLowerBody: true, plannedSets: 4).advice, [.keepAsIs])
    }

    func testCutShortAppliesToThePlanReview() {
        let now = Date()
        for f in [PlanFeedback.right, .tooLight] {
            func review(_ done: Int) -> ReviewChange {
                PlanReviewer.propose(PlanEntry(name: "Squat", sets: 4, repsMin: 10, restSeconds: 90, weightKg: 60), exerciseID: "squat",
                                     samples: (0..<4).reversed().map { sample(done, at: now.addingTimeInterval(-86_400 * Double($0))) },
                                     feedback: f, now: now)!
            }
            XCTAssertTrue(review(4).after.allSatisfy { $0.weightKg > 60 })
            XCTAssertTrue(review(2).after.allSatisfy { $0.weightKg == 60 }); XCTAssertEqual(review(2).afterRest, 90)
        }
    }

    func testAlternativeOfATimedExerciseStaysTimed() {
        let pushUp = CatalogExercise(id: "pushup", name: "Piegamenti", primary: [.chest], equipment: "bodyweight")
        let p = WorkoutListLogic.alternativeParameters(WorkoutParameters(sets: 3, reps: 45, restSeconds: 60, weightKg: 0, timed: true), alternative: pushUp)
        XCTAssertEqual(p.withTimed(true).reps, 45)
        XCTAssertEqual(p.withTimed(false).reps, WorkoutItem.defaultParameters.reps)
    }

    // MARK: Copia dei dati

    private func content(_ d: Data, _ now: Int64) throws -> DataBackup.Content { try DataBackup.decode(d, now: now).get() }

    func testBackupRoundTripAndMerge() throws {
        let now = at(1, 0, 30)
        XCTAssertEqual(DataBackup.fileName(now: now, zone: zone), "mygymhelper-2026-12-01.json")
        let item = WorkoutItem(exerciseID: "a", sets: 2, reps: 10, restSeconds: 60, weightKg: 40, done: true,
                               perSet: [SetTarget(reps: 10, weightKg: 40), SetTarget(reps: 8, weightKg: 42.5)], kcal: 12.5)
        let plan = TrainingPlan(days: [PlanDay(title: "A", entries: [PlanEntry(name: "x", sets: 3, repsMin: 8, repsMax: 10, weightKg: 20, exerciseID: "a",
                                                                               perSet: [PlanSet(reps: 8, weightKg: nil)])])])
        let old = AppData(sessions: [session(0, [(10, 60.5)])], lists: [ListLog(id: uuid("l"), name: "Vecchio", items: [item], createdAt: 1)],
                          trainingPlans: [PlanLog(id: uuid("p"), name: "P", createdAt: 5, plan: plan)],
                          nutritionPlan: NutritionLog(id: uuid("n"), createdAt: 6, plan: ParsedNutritionPlan(calories: 2000, meals: [ParsedMeal(name: "Pranzo", items: ["riso"])])),
                          profile: ProfileLog(age: 40), lastReviewAt: at(-3),
                          weightLog: [WeightEntry(at: at(-1), kg: 81), WeightEntry(at: at(0, 8), kg: 80)])
        let ok = try content(Data([0xEF, 0xBB, 0xBF]) + DataBackup.encode(old, now: now), now)
        XCTAssertEqual(ok.data, old); XCTAssertEqual(ok.exportedAt, now); XCTAssertEqual(ok.discarded, 0)

        let here = AppData(sessions: [session(1, [(10, 70)], hour: 0)], lists: [ListLog(id: uuid("l"), name: "Nuovo", createdAt: 1)],
                           weightLog: [WeightEntry(at: at(0, 20), kg: 79)])
        let m = DataBackup.merge(here, ok.data, zone: zone)
        XCTAssertEqual(m.sessions.map(\.startedAt), [at(0), at(1, 0)]); XCTAssertEqual(m.lists.map(\.name), ["Nuovo"])
        XCTAssertEqual(m.profile?.age, 40); XCTAssertEqual(m.weightLog.map(\.kg), [81, 79])
        XCTAssertEqual(DataBackup.merge(m, ok.data, zone: zone), m)               // due volte non raddoppia
        XCTAssertEqual(DataBackup.merge(AppData(), ok.data, zone: zone), ok.data)
    }

    func testAbsurdValuesAreCleanedOnRestore() throws {
        let now = at(0)
        let json = """
        {"app":"mygymhelper","format":1,"exportedAt":9e18,"data":{
          "sessions":[{"id":"old","startedAt":-9e18},{"id":"future","startedAt":9e18},
            {"id":"ok","startedAt":\(now),"plannedSets":2e30,"restSeconds":-5,"weightKg":"NaN","sets":[{"number":1,"doneReps":-3,"weightKg":1e300}]}],
          "lists":[{"id":"l","name":"L","items":[{"exerciseId":"a","sets":2000000000,"reps":-1,"restSeconds":-9,"weightKg":"NaN","timed":true}]}],
          "trainingPlans":[{"id":"p","name":"P","createdAt":9e18,"plan":{"days":[{"entries":[{"name":"x","sets":2000000000,"repsMin":-4}]}]}}],
          "customPlans":[{"id":"c","name":"C","createdAt":9e30,"input":{"days":1e40}}],
          "profile":{"age":-4,"heightCm":0,"weightKg":"Infinity"},
          "weightLog":[{"at":\(now),"kg":-1},{"at":\(now),"kg":80}]}}
        """
        let r = try content(Data(json.utf8), now)
        XCTAssertEqual(r.discarded, 3); XCTAssertNil(r.exportedAt)
        let s = r.data.sessions[0]
        XCTAssertEqual(r.data.sessions.map(\.id), [uuid("ok")]); XCTAssertEqual(s.plannedSets, 10); XCTAssertEqual(s.restSeconds, 0)
        XCTAssertEqual(s.sets[0].doneReps, 0); XCTAssertEqual(s.sets[0].weightKg, 500)
        XCTAssertEqual(r.data.lists[0].items[0].parameters, WorkoutParameters(sets: 10, reps: 5, restSeconds: 15, weightKg: 0, timed: true))
        let e = r.data.trainingPlans[0].plan.allEntries[0]
        XCTAssertEqual(e.sets, 10); XCTAssertEqual(e.repsMin, 1); XCTAssertEqual(r.data.trainingPlans[0].createdAt, now)
        XCTAssertEqual(r.data.profile, ProfileLog(age: 18, heightCm: 120)); XCTAssertEqual(r.data.weightLog.map(\.kg), [80])
    }

    func testNotABackup() {
        for bad in ["", "ciao", "[]", "{\"app\":\"altro\",\"format\":1,\"data\":{}}", "{\"app\":\"mygymhelper\",\"format\":1}"] {
            XCTAssertEqual(DataBackup.decode(Data(bad.utf8), now: at(0)), .failure(.notABackup), bad)
        }
        XCTAssertEqual(DataBackup.decode(Data("{\"app\":\"mygymhelper\",\"format\":2,\"data\":{}}".utf8), now: at(0)), .failure(.tooNew))
    }

    func testRestoreAsksForTheProfileAndKeepsTheActivePlan() {
        func plan(_ id: String, _ t: Int64) -> PlanLog { PlanLog(id: id, name: id, createdAt: t, plan: TrainingPlan(days: [])) }
        let here = AppData(trainingPlans: [plan("here", 1000)], profile: ProfileLog(weightKg: 60))
        let copy = AppData(trainingPlans: [plan("a", 500), plan("b", 2000), plan("c", 3000)], profile: ProfileLog(sex: "female", age: 52))
        XCTAssertTrue(DataBackup.profilesDiffer(here, copy))
        XCTAssertEqual(DataBackup.merge(here, copy, zone: zone).profile, here.profile)
        let m = DataBackup.merge(here, copy, zone: zone, importedProfile: true)
        XCTAssertEqual(m.profile, copy.profile)
        XCTAssertEqual(m.trainingPlans.sorted { $0.createdAt > $1.createdAt }.map(\.id), ["here", "c", "b", "a"])
        XCTAssertEqual(DataBackup.counts(m) - DataBackup.counts(here), DataBackup.Counts(exercises: 0, lists: 0, plans: 3, weights: 0))
    }
}
