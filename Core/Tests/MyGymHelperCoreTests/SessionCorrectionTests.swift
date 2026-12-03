import XCTest
@testable import MyGymHelperCore

/// Richieste dei tester del 30 novembre 2026: correzione di ripetizioni e peso durante l'allenamento (Pro),
/// pillole "Attrezzo" (Pro) e "Cerca esercizio o muscolo". Stessi casi di SessionCorrectionTests.kt.
final class SessionCorrectionTests: XCTestCase {
    func testOnlyFullPlanHasThem() {
        for f in [Feature.sessionCorrection, .equipmentPills] {
            XCTAssertFalse(FeatureGate.isAvailable(f, for: .free))
            XCTAssertTrue(FeatureGate.isAvailable(f, for: .full))
        }
    }

    func testCorrectRepsBelowAndAboveTarget() {
        var e = SessionEngine(sets: 3, reps: 10, restSeconds: 60)
        _ = e.start(at: 0); _ = e.repsCounted(10, at: 20)
        XCTAssertEqual(e.phase, .resting(afterSet: 1, remaining: 60))
        // Meno dell'obiettivo: la serie risulta fermata prima.
        XCTAssertTrue(e.correct(set: 1, doneReps: 7))
        XCTAssertEqual(e.records[0].doneReps, 7); XCTAssertTrue(e.records[0].stoppedEarly)
        // Piu' dell'obiettivo: serie completa.
        XCTAssertTrue(e.correct(set: 1, doneReps: 12))
        XCTAssertEqual(e.records[0].doneReps, 12); XCTAssertFalse(e.records[0].stoppedEarly)
        XCTAssertEqual(e.records[0].plannedReps, 10)
        // Limiti: da 0 a 50.
        e.correct(set: 1, doneReps: -3); XCTAssertEqual(e.records[0].doneReps, 0)
        e.correct(set: 1, doneReps: 80); XCTAssertEqual(e.records[0].doneReps, 50)
        // Serie non ancora fatta: niente da correggere. La pausa non cambia.
        XCTAssertFalse(e.correct(set: 2, doneReps: 5))
        XCTAssertEqual(e.records.count, 1)
        XCTAssertEqual(e.phase, .resting(afterSet: 1, remaining: 60))
    }

    func testCorrectLastSetAfterFinish() {
        var e = SessionEngine(sets: 1, reps: 8, restSeconds: 60)
        _ = e.start(at: 0); _ = e.stop(doneReps: 5, at: 10)
        XCTAssertEqual(e.phase, .finished)
        XCTAssertTrue(e.correct(set: 1, doneReps: 8))
        XCTAssertEqual(e.records[0].doneReps, 8); XCTAssertFalse(e.records[0].stoppedEarly)
    }

    func testWeightCarriesToRemainingSets() {
        // Serie uguali: 3 x 10 kg, alla prima 15 kg -> 15, 15, 15.
        XCTAssertEqual(SetCorrection.carryWeight([10, 10, 10], set: 1, newKg: 15), [15, 15, 15])
        // Le serie prima non cambiano.
        XCTAssertEqual(SetCorrection.carryWeight([10, 10, 10], set: 2, newKg: 12.5), [10, 12.5, 12.5])
        // Piramide 10-12-14 con 15 alla prima: stessa differenza alle serie dopo (15-17-19).
        XCTAssertEqual(SetCorrection.carryWeight([10, 12, 14], set: 1, newKg: 15), [15, 17, 19])
        // In discesa: mai sotto 0 (0 = corpo libero).
        XCTAssertEqual(SetCorrection.carryWeight([10, 12, 14], set: 1, newKg: 0), [0, 2, 4])
        XCTAssertEqual(SetCorrection.carryWeight([10, 5, 3], set: 1, newKg: 2), [2, 0, 0])
        // Arrotondamento a 0,25 kg e massimo 500 kg.
        XCTAssertEqual(SetCorrection.carryWeight([10, 10], set: 1, newKg: 12.3), [12.25, 12.25])
        XCTAssertEqual(SetCorrection.carryWeight([10, 10], set: 1, newKg: 900), [500, 500])
        // Serie fuori dai limiti: niente cambia.
        XCTAssertEqual(SetCorrection.carryWeight([10, 10], set: 3, newKg: 20), [10, 10])
        XCTAssertEqual(SetCorrection.carryWeight([10, 10], set: 0, newKg: 20), [10, 10])
    }

    func testUpdatedListParametersKeepRepsAndRest() {
        let equal = WorkoutParameters(sets: 3, reps: 10, restSeconds: 90, weightKg: 10)
        XCTAssertEqual(SetCorrection.updatedParameters(equal, weights: [15, 15, 15]),
                       WorkoutParameters(sets: 3, reps: 10, restSeconds: 90, weightKg: 15))
        // Peso cambiato solo dalla seconda serie: le serie diventano diverse.
        let varied = SetCorrection.updatedParameters(equal, weights: [10, 15, 15])
        XCTAssertTrue(varied.isVaried)
        XCTAssertEqual(varied.targets, [SetTarget(reps: 10, weightKg: 10), SetTarget(reps: 10, weightKg: 15),
                                        SetTarget(reps: 10, weightKg: 15)])
        // Piramide: ripetizioni obiettivo invariate, pesi nuovi.
        let pyramid = WorkoutParameters.of([SetTarget(reps: 12, weightKg: 10), SetTarget(reps: 10, weightKg: 12),
                                            SetTarget(reps: 8, weightKg: 14)], restSeconds: 60)
        XCTAssertEqual(SetCorrection.updatedParameters(pyramid, weights: [15, 17, 19]).targets,
                       [SetTarget(reps: 12, weightKg: 15), SetTarget(reps: 10, weightKg: 17), SetTarget(reps: 8, weightKg: 19)])
        // Serie diverse che tornano uguali: parametri a serie uguali.
        let back = SetCorrection.updatedParameters(.of([SetTarget(reps: 10, weightKg: 10), SetTarget(reps: 10, weightKg: 12)],
                                                       restSeconds: 60), weights: [12, 12])
        XCTAssertEqual(back, WorkoutParameters(sets: 2, reps: 10, restSeconds: 60, weightKg: 12))
        // A tempo: resta a tempo.
        let timed = WorkoutParameters(sets: 3, reps: 30, restSeconds: 60, weightKg: 0, timed: true)
        XCTAssertEqual(SetCorrection.updatedParameters(timed, weights: [5, 5, 5]),
                       WorkoutParameters(sets: 3, reps: 30, restSeconds: 60, weightKg: 5, timed: true))
    }

    private func ex(_ id: String, _ equipment: String, _ primary: [MuscleGroup] = [.chest]) -> CatalogExercise {
        CatalogExercise(id: id, name: id, primary: primary, equipment: equipment)
    }

    func testEquipmentPills() {
        let list = [ex("corpo", "bodyweight"), ex("manubri", "dumbbell"), ex("cavi", "cable"), ex("macchina", "machine")]
        XCTAssertEqual(CatalogFilter.byEquipment(list, selected: []), list)
        XCTAssertEqual(CatalogFilter.byEquipment(list, selected: ["cable", "machine"]).map(\.id), ["cavi", "macchina"])
        XCTAssertEqual(CatalogFilter.byEquipment(list + [ex("esterno", "Pulley")], selected: ["dumbbell"]).map(\.id), ["manubri"])
        XCTAssertFalse(CatalogFilter.equipmentChoices.contains("bodyweight"))
        XCTAssertEqual(CatalogFilter.equipmentChoices, HomeEquipment.choices)
    }

    func testSearchByExerciseMuscleOrRegion() {
        let muscle: (MuscleGroup) -> String = { $0 == .chest ? "Pettorali" : $0 == .lats ? "Dorsali" : $0.rawValue }
        let region: (BodyRegion) -> String = { $0 == .chest ? "Petto" : $0 == .back ? "Schiena" : $0.rawValue }
        let bench = CatalogExercise(id: "bench", name: "Panca piana", primary: [.chest], secondary: [.triceps])
        let pull = CatalogExercise(id: "pull", name: "Lat machine", primary: [.lats])
        func m(_ e: CatalogExercise, _ q: String) -> Bool {
            CatalogFilter.matchesSearch(e, query: q, muscleName: muscle, regionName: region)
        }
        XCTAssertTrue(m(bench, ""))
        XCTAssertTrue(m(bench, " panca "))
        XCTAssertTrue(m(bench, "pettor"))
        XCTAssertTrue(m(bench, "PETTO"))
        XCTAssertTrue(m(pull, "schiena"))
        XCTAssertTrue(m(pull, "dorsali"))
        XCTAssertFalse(m(pull, "petto"))
        // Solo i muscoli principali: i tricipiti (secondari) della panca non contano.
        XCTAssertFalse(m(bench, "triceps"))
    }
}
