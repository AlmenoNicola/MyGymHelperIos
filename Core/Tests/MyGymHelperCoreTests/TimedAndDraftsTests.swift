import XCTest
@testable import MyGymHelperCore

/// Esercizi a tempo e bozze per riprendere il lavoro interrotto (19 novembre 2026).
/// Stessi casi di TimedAndDraftsTests.kt (lo storico su iOS e' in SwiftData nell'app: qui si prova la parte del Core).
final class TimedAndDraftsTests: XCTestCase {
    private func ex(_ id: String, _ category: String = "strength") -> CatalogExercise {
        CatalogExercise(id: id, name: id, primary: [.abs], category: category)
    }

    func testTimedByDefault() {
        XCTAssertTrue(TimedRules.isTimedByDefault(ex("seed-plank")))
        XCTAssertTrue(TimedRules.isTimedByDefault(ex("fedb-Side_Plank")))
        XCTAssertTrue(TimedRules.isTimedByDefault(ex("fedb-One_Handed_Hang")))
        XCTAssertTrue(TimedRules.isTimedByDefault(ex("fedb-Isometric_Neck_Exercise_-_Sides")))
        XCTAssertTrue(TimedRules.isTimedByDefault(ex("fedb-Hamstring_Stretch", "stretching")))
        // Piegamenti che finiscono in plank, stretching dinamici ed esercizi normali: a ripetizioni.
        XCTAssertFalse(TimedRules.isTimedByDefault(ex("fedb-Push_Up_to_Side_Plank")))
        XCTAssertFalse(TimedRules.isTimedByDefault(ex("fedb-Dynamic_Chest_Stretch", "stretching")))
        XCTAssertFalse(TimedRules.isTimedByDefault(ex("fedb-Hang_Clean")))
        XCTAssertFalse(TimedRules.isTimedByDefault(ex("seed-crunch")))
    }

    func testDefaultParameters() {
        let plank = WorkoutItem.newFor(ex("seed-plank"))
        XCTAssertTrue(plank.timed)
        XCTAssertEqual(plank.sets, 3); XCTAssertEqual(plank.reps, 30); XCTAssertEqual(plank.restSeconds, 60)
        XCTAssertEqual(plank.parameters, WorkoutParameters.defaultTimed)
        let crunch = WorkoutItem.newFor(ex("seed-crunch"))
        XCTAssertFalse(crunch.timed)
        XCTAssertEqual(crunch.parameters, WorkoutItem.defaultParameters)
    }

    func testTimedLimitsAndSwitch() {
        // A tempo: da 5 a 600 secondi (a ripetizioni il massimo e' 50).
        let long = WorkoutParameters(sets: 3, reps: 900, restSeconds: 60, weightKg: 0, timed: true).clamped()
        XCTAssertEqual(long.reps, 600); XCTAssertTrue(long.timed)
        XCTAssertEqual(WorkoutParameters(sets: 3, reps: 1, restSeconds: 60, weightKg: 0, timed: true).clamped().reps, 5)
        XCTAssertEqual(WorkoutParameters(sets: 3, reps: 900, restSeconds: 60, weightKg: 0).clamped().reps, 50)
        // Serie diverse a tempo: restano a tempo.
        let varied = WorkoutParameters.of([SetTarget(reps: 30, weightKg: 0), SetTarget(reps: 45, weightKg: 0)],
                                          restSeconds: 60, timed: true).clamped()
        XCTAssertTrue(varied.isVaried); XCTAssertTrue(varied.timed); XCTAssertEqual(varied.targets[1].reps, 45)
        // Cambio tra ripetizioni e tempo: serie, pausa e peso restano, il valore della serie riparte da quello tipico.
        let reps = WorkoutParameters(sets: 4, reps: 12, restSeconds: 90, weightKg: 10)
        let toTime = reps.withTimed(true)
        XCTAssertEqual(toTime, WorkoutParameters(sets: 4, reps: 30, restSeconds: 90, weightKg: 10, timed: true))
        XCTAssertEqual(toTime.withTimed(false), WorkoutParameters(sets: 4, reps: 10, restSeconds: 90, weightKg: 10))
        XCTAssertEqual(reps.withTimed(false), reps)
    }

    func testTimedItemKeepsFlag() {
        let item = WorkoutItem(exerciseID: "seed-plank")
            .with(WorkoutParameters(sets: 2, reps: 45, restSeconds: 30, weightKg: 0, timed: true))
        XCTAssertTrue(item.timed); XCTAssertEqual(item.reps, 45)
        XCTAssertFalse(item.with(WorkoutParameters(sets: 3, reps: 10, restSeconds: 90, weightKg: 0)).timed)
    }

    func testTimedFormat() {
        XCTAssertEqual(TimedRules.format(45), "45 s")
        XCTAssertEqual(TimedRules.format(90), "1:30")
        XCTAssertEqual(TimedRules.format(600), "10:00")
        XCTAssertEqual(TimedRules.remaining(target: 30, elapsed: 45), 0)
        XCTAssertEqual(TimedRules.remaining(target: 30, elapsed: 18), 12)
    }

    func testTimedSessionUsesEngine() {
        // A tempo il timer passa i secondi trascorsi come "ripetizioni": a 30 la serie e' completa.
        var e = SessionEngine(repsPerSet: [30, 30], restSeconds: 60)
        _ = e.start(at: 0)
        XCTAssertTrue(e.repsCounted(29, at: 29).isEmpty)
        let cues = e.repsCounted(30, at: 30)
        XCTAssertTrue(cues.contains(.targetReached))
        XCTAssertEqual(e.phase, .resting(afterSet: 1, remaining: 60))
        // "Mi sono fermato" a 20 secondi: serie interrotta con 20 secondi fatti.
        _ = e.skipRest(at: 40)
        _ = e.stop(doneReps: 20, at: 60)
        XCTAssertEqual(e.records[1].doneReps, 20); XCTAssertTrue(e.records[1].stoppedEarly)
        XCTAssertEqual(e.phase, .finished)
    }

    func testTimedCalories() {
        let sets = [SetRecord(number: 1, plannedReps: 30, doneReps: 30, stoppedEarly: false, durationSeconds: 31),
                    SetRecord(number: 2, plannedReps: 30, doneReps: 20, stoppedEarly: true, durationSeconds: 20.5)]
        // A tempo: lavoro = 50 secondi, piu' una pausa da 60 -> 110 s a 3,5 MET con 70 kg.
        let kcal = CalorieEstimator.exerciseKcal(sets: sets, restSeconds: 60, isCompound: false, bodyWeightKg: 70, timed: true)
        XCTAssertEqual(kcal, 3.5 * 70 * 110 / 3600, accuracy: 1e-9)
    }

    func testTimedStorageRoundTrip() throws {
        // Righe degli elenchi e voci delle schede (JSON con Codable); lo storico e' in SwiftData (campo timed nell'app).
        let items = WorkoutItem.decodeList(WorkoutItem.encodeList([WorkoutItem.newFor(ex("seed-plank"))]))
        XCTAssertTrue(items[0].timed)
        let plan = TrainingPlan(days: [PlanDay(title: "", entries: [
            PlanEntry(name: "Plank", sets: 3, repsMin: 40, repsMax: 40, exerciseID: "seed-plank", timed: true)])])
        let back = try JSONDecoder().decode(TrainingPlan.self, from: JSONEncoder().encode(plan))
        XCTAssertTrue(back.days[0].entries[0].timed)
        XCTAssertTrue(back.days[0].entries[0].target.timed)
        // Dati salvati prima: niente "timed" = a ripetizioni.
        let old = #"[{"id":"\#(UUID().uuidString)","exerciseID":"seed-plank","sets":3,"reps":10,"restSeconds":90,"weightKg":0,"done":false}]"#
        XCTAssertFalse(WorkoutItem.decodeList(Data(old.utf8))[0].timed)
        let oldEntry = #"{"id":"\#(UUID().uuidString)","name":"Plank"}"#
        XCTAssertFalse(try JSONDecoder().decode(PlanEntry.self, from: Data(oldEntry.utf8)).timed)
    }

    func testTimedNotInReview() {
        // Le sessioni a tempo sono escluse dai campioni nell'app (CoachingService); la revisione salta le voci a tempo.
        let samples = [SessionSample(date: Date(timeIntervalSince1970: 0), weightKg: 0,
                                     sets: [SessionSetSample(doneReps: 30, plannedReps: 30, stoppedEarly: false)])]
        XCTAssertNil(PlanReviewer.propose(PlanEntry(name: "Plank", sets: 3, repsMin: 30, timed: true), exerciseID: "seed-plank",
                                          samples: samples, feedback: PlanFeedback.allCases[0], now: Date(timeIntervalSince1970: 1)))
    }

    func testPresetsAndCustomPlansTimed() {
        let stretching = PresetPlans.bodyweightStretching.days.first { $0.titleKey == "presets.day.stretching" }!
        let childsPose = stretching.items.first { $0.exerciseID == "fedb-Childs_Pose" }!
        XCTAssertTrue(childsPose.timed); XCTAssertEqual(childsPose.reps, 30)
        XCTAssertTrue(childsPose.workoutItem().timed)
        XCTAssertFalse(stretching.items.first { $0.exerciseID == "fedb-Cat_Stretch" }!.timed)
        let input = CustomPlanInput.fromProfile(nil)
        let plank = CustomPlanGenerator.parametersFor(ex("seed-plank"), muscle: .abs, input)
        XCTAssertEqual(plank, PresetItem("seed-plank", sets: 3, reps: 30, restSeconds: 45, timed: true))
        let record = CustomPlanRecord(id: "x", name: "S", createdAt: 0, input: input,
                                      plan: PresetPlan(id: "custom:x", titleKey: "custom.title", level: "beginner", daysPerWeek: 1,
                                                       days: [PresetDay(titleKey: "d", items: [plank])]))
        XCTAssertTrue(CustomPlanCodec.decodeJSON(CustomPlanCodec.encodeJSON([record]))[0].plan.days[0].items[0].timed)
    }

    // MARK: - Editor delle schede

    func testPlanEntryFromCatalog() {
        let plank = PlanEntry.forExercise(ex("seed-plank"))
        XCTAssertEqual(plank, PlanEntry(id: plank.id, name: "seed-plank", sets: 3, repsMin: 30, repsMax: 30, restSeconds: 60,
                                        exerciseID: "seed-plank", timed: true))
        let crunch = PlanEntry.forExercise(ex("seed-crunch"))
        XCTAssertFalse(crunch.timed); XCTAssertEqual(crunch.repsMin, 10); XCTAssertEqual(crunch.restSeconds, 90)
        // Cambia esercizio: serie, pausa e peso restano; il modo segue il nuovo esercizio.
        var heavy = crunch
        heavy.sets = 4; heavy.weightKg = 10; heavy.restSeconds = 45
        let changed = heavy.replacedWith(ex("seed-plank"))
        XCTAssertEqual(changed.exerciseID, "seed-plank"); XCTAssertEqual(changed.name, "seed-plank")
        XCTAssertTrue(changed.timed); XCTAssertEqual(changed.repsMin, 30); XCTAssertEqual(changed.sets, 4)
        XCTAssertEqual(changed.weightKg, 10); XCTAssertEqual(changed.restSeconds, 45)
        var expected = heavy
        expected.name = "seed-russian-twist"; expected.exerciseID = "seed-russian-twist"
        XCTAssertEqual(heavy.replacedWith(ex("seed-russian-twist")), expected)
        // Cambio di modo anche nelle serie diverse.
        let varied = crunch.withSets([PlanSet(reps: 12, weightKg: 5), PlanSet(reps: 8, weightKg: 7.5)]).withTimed(true)
        XCTAssertEqual(varied.perSet, [PlanSet(reps: 30, weightKg: 5), PlanSet(reps: 30, weightKg: 7.5)])
        XCTAssertEqual(varied.withTimed(false).repsMin, 10)
    }

    func testCustomPlanEditing() {
        let catalog = [ex("seed-squat"), ex("seed-plank"), ex("seed-crunch")]
        let titles = ["custom.day.a": "Allenamento A", "custom.day.b": "Allenamento B"]
        let title: (String) -> String = { titles[$0] ?? $0 }
        let original = PresetPlan(id: "custom:x", titleKey: "custom.title", level: "beginner", daysPerWeek: 2, days: [
            PresetDay(titleKey: "custom.day.a", items: [PresetItem("seed-squat", sets: 3, reps: 10, restSeconds: 90, weightKg: 40),
                                                        PresetItem("seed-plank", sets: 3, reps: 30, restSeconds: 45, timed: true)]),
            PresetDay(titleKey: "custom.day.b", items: [PresetItem("seed-crunch", sets: 3, reps: 15, restSeconds: 45)])])
        let plan = CustomPlanEditing.toTrainingPlan(original, catalog: catalog, title: title)
        XCTAssertEqual(plan.days[0].title, "Allenamento A")
        XCTAssertEqual(plan.days[0].entries[0].weightKg, 40); XCTAssertTrue(plan.days[0].entries[1].timed)
        // Senza modifiche torna uguale.
        XCTAssertEqual(CustomPlanEditing.fromTrainingPlan(original: original, edited: plan, title: title), original)
        // Titolo cambiato, voce scritta a mano (senza esercizio) ignorata, allenamento svuotato tolto.
        var day0 = plan.days[0]
        day0.title = "Gambe"; day0.entries.append(PlanEntry(name: "Corsa"))
        var day1 = plan.days[1]
        day1.entries = []
        let back = CustomPlanEditing.fromTrainingPlan(original: original, edited: TrainingPlan(days: [day0, day1]), title: title)
        XCTAssertEqual(back.days.count, 1); XCTAssertEqual(back.days[0].titleKey, "Gambe")
        XCTAssertEqual(back.days[0].items, original.days[0].items)
        XCTAssertEqual(back.id, "custom:x"); XCTAssertEqual(back.daysPerWeek, 2)
        // Tutto vuoto: la scheda non cambia.
        XCTAssertEqual(CustomPlanEditing.fromTrainingPlan(original: original, edited: TrainingPlan(days: []), title: title), original)
    }

    // MARK: - Bozze

    private let listID = UUID()
    private let itemID = UUID()
    private var draft: SessionDraft {
        SessionDraft(savedAt: Date(timeIntervalSince1970: 10), startedAt: Date(timeIntervalSince1970: 1),
                     exerciseID: "seed-bench-press", exerciseName: "Panca piana", position: .armForearm,
                     parameters: WorkoutParameters(sets: 4, reps: 10, restSeconds: 90, weightKg: 60), axis: .upDown,
                     listID: listID, itemID: itemID,
                     records: [DraftSetLog(number: 1, plannedReps: 10, doneReps: 10, stoppedEarly: false, durationSeconds: 25,
                                           averagePeak: 1.2, lowConfidence: false, weightKg: 60),
                               DraftSetLog(number: 2, plannedReps: 10, doneReps: 8, stoppedEarly: true, durationSeconds: 30,
                                           averagePeak: 1.1, lowConfidence: true, weightKg: 60)])
    }

    func testEngineRestore() {
        var e = SessionEngine(repsPerSet: Array(repeating: 10, count: 4), restSeconds: 90)
        XCTAssertEqual(e.restore(done: draft.setRecords, at: 100), [.restStarted(seconds: 90)])
        XCTAssertEqual(e.phase, .resting(afterSet: 2, remaining: 90))
        XCTAssertEqual(e.records.count, 2)
        // La pausa intera riparte da adesso; poi la serie 3.
        XCTAssertTrue(e.tick(at: 150).isEmpty)
        XCTAssertEqual(e.tick(at: 190), [.restEnded])
        XCTAssertEqual(e.phase, .working(set: 3))
        // Senza serie fatte non cambia nulla; con tutte le serie fatte e' finita.
        var empty = SessionEngine(repsPerSet: Array(repeating: 10, count: 4), restSeconds: 90)
        XCTAssertTrue(empty.restore(done: [], at: 0).isEmpty)
        var done = SessionEngine(repsPerSet: [10, 10], restSeconds: 90)
        XCTAssertEqual(done.restore(done: draft.setRecords, at: 0), [.sessionFinished])
        XCTAssertEqual(done.phase, .finished)
        // Una sessione gia' iniziata non si riprende.
        var started = SessionEngine(repsPerSet: Array(repeating: 10, count: 4), restSeconds: 90)
        _ = started.start(at: 0)
        XCTAssertTrue(started.restore(done: draft.setRecords, at: 1).isEmpty)
    }

    func testDraftFreshness() {
        let t0 = Date(timeIntervalSince1970: 0)
        XCTAssertTrue(DraftRules.isFresh(t0, now: t0.addingTimeInterval(DraftRules.maxAge)))
        XCTAssertFalse(DraftRules.isFresh(t0, now: t0.addingTimeInterval(DraftRules.maxAge + 0.001)))
        XCTAssertFalse(DraftRules.isFresh(Date(timeIntervalSince1970: 100), now: Date(timeIntervalSince1970: 50)))
        let d = Drafts(session: draft,
                       plan: PlanDraft(savedAt: Date(timeIntervalSince1970: 10), name: "Scheda", plan: TrainingPlan(days: [])))
        XCTAssertEqual(DraftRules.fresh(d, now: Date(timeIntervalSince1970: 20)), d)
        XCTAssertEqual(DraftRules.fresh(d, now: Date(timeIntervalSince1970: 10 + DraftRules.maxAge + 1)), Drafts())
        // Senza serie fatte o con tutte le serie fatte non c'e' niente da riprendere.
        var noSets = draft
        noSets.records = []
        XCTAssertNil(DraftRules.fresh(Drafts(session: noSets), now: Date(timeIntervalSince1970: 20)).session)
        var allDone = draft
        allDone.sets = 2
        XCTAssertNil(DraftRules.fresh(Drafts(session: allDone), now: Date(timeIntervalSince1970: 20)).session)
    }

    func testDraftRoundTrip() {
        let p = WorkoutParameters.of([SetTarget(reps: 30, weightKg: 0), SetTarget(reps: 45, weightKg: 0)], restSeconds: 60, timed: true)
        let d0 = draft
        let timed = SessionDraft(savedAt: d0.savedAt, startedAt: d0.startedAt, exerciseID: d0.exerciseID,
                                 exerciseName: d0.exerciseName, position: d0.position, parameters: p, axis: d0.axis,
                                 listID: d0.listID, itemID: d0.itemID, records: d0.records)
        let plan = PlanDraft(savedAt: Date(timeIntervalSince1970: 5), name: "Mia scheda",
                             plan: TrainingPlan(days: [PlanDay(title: "A", entries: [
                                PlanEntry(name: "Panca", sets: 3, repsMin: 8, repsMax: 10, exerciseID: "seed-bench-press")])]),
                             recordID: UUID(), customID: "cust")
        for d in [Drafts(session: d0, plan: plan), Drafts(session: timed), Drafts()] {
            XCTAssertEqual(DraftCodec.decode(DraftCodec.encode(d)), d)
        }
        XCTAssertEqual(timed.parameters, p)
        XCTAssertEqual(DraftCodec.decode(Data("non è json".utf8)), Drafts())
    }

    func testDraftCounts() {
        XCTAssertEqual(draft.doneSets, 2); XCTAssertEqual(draft.totalSets, 4)
        XCTAssertEqual(draft.setRecords.map(\.doneReps), [10, 8])
    }
}
