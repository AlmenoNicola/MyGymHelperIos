import Foundation
import Observation
import UIKit
import MyGymHelperCore

/// Collega macchina a stati, sensori, avvisi, spiegazione, musica e salvataggio di una sessione
/// (come SessionController.kt su Android).
/// Esercizi a tempo (`WorkoutParameters.timed`, 19 novembre 2026): niente sensori, un timer passa alla macchina a stati
/// i secondi trascorsi come "ripetizioni"; la voce conta gli ultimi 3 secondi.
/// `resume` = esercizio interrotto da riprendere (si riparte dalla pausa prima della serie successiva);
/// `onProgress` = chiamata a ogni serie finita, per salvare la bozza (`makeDraft`).
@Observable
@MainActor
final class SessionController {
    let position: SensorPosition
    /// Parametri della sessione (serie diverse: ripetizioni e peso di ogni serie in `targets`).
    let parameters: WorkoutParameters
    /// Esercizio a tempo: le "ripetizioni" sono secondi di tenuta e si conta con il timer.
    let timed: Bool
    /// Obiettivo di ogni serie, nell'ordine (pesi di partenza: quelli in uso sono in `weights`).
    let targets: [SetTarget]
    let totalSets: Int
    let restSeconds: Int
    let exercise: CatalogExercise?
    let startedAt: Date
    let motion: MotionService
    let listID: UUID?
    let itemID: UUID?

    /// Peso di ogni serie: all'inizio quello dei parametri (ripresa: quello delle serie gia' fatte); il piano Pro lo
    /// corregge in pausa e nel riepilogo con `correctSet` (30 novembre 2026).
    private(set) var weights: [Double]
    /// Peso della prima serie (serie uguali: di tutte).
    var weightKg: Double { weights.first ?? 0 }
    /// Serie con ripetizioni o pesi diversi (anche per un peso corretto durante l'allenamento).
    var isVaried: Bool { parameters.isVaried || Set(weights).count > 1 }

    private(set) var phase: SessionPhase = .notStarted
    private(set) var currentReps = 0
    private(set) var records: [SetRecord] = []
    /// Aumenta a ogni correzione: a fine esercizio storico ed elenco si aggiornano di nuovo.
    private(set) var corrections = 0
    /// Musica fermata dall'utente (copia osservabile di `Music.stoppedByUser`).
    private(set) var musicStopped: Bool

    /// Spiegazione dell'esercizio prima della prima serie: sempre a schermo (con "Salta"), a voce se richiesto.
    let hasExplanation: Bool
    private(set) var explaining: Bool
    /// Secondi alla partenza della prima serie dopo la spiegazione (nil = lettura in corso).
    private(set) var startCountdown: Int?

    /// Si passa all'esercizio successivo dell'elenco: chiudendo questa sessione la musica non si mette in pausa.
    /// Da impostare prima di sostituire la schermata.
    @ObservationIgnored var continuesWithNext = false

    @ObservationIgnored private var engine: SessionEngine
    @ObservationIgnored private let cues: CueService
    @ObservationIgnored private let music: MusicPlayer?
    @ObservationIgnored private let voiceOn: Bool
    /// Leggere a voce la spiegazione (impostazioni audio). La schermata di spiegazione compare comunque.
    @ObservationIgnored private let readAloud: Bool
    @ObservationIgnored private var startAt: TimeInterval?
    @ObservationIgnored private var lastCountdown: Int?
    @ObservationIgnored private var explainingInRest = false
    @ObservationIgnored private var metrics: [(peak: Double, low: Bool)]
    @ObservationIgnored private var running = false
    @ObservationIgnored private let resume: SessionDraft?
    @ObservationIgnored private let onProgress: @MainActor (SessionController) -> Void
    /// Esercizi a tempo: inizio della serie in corso (orologio monotono) e ultimo secondo annunciato.
    @ObservationIgnored private var holdStartedAt: TimeInterval = 0
    @ObservationIgnored private var lastHoldCountdown: Int?
    /// Cosa dire nella pausa prima dell'ultima serie (prossimo esercizio dell'elenco o fine della giornata).
    /// Si calcola a quel momento, cosi' tiene conto dello stato attuale dell'elenco.
    @ObservationIgnored private let lastSetNotice: @MainActor () -> LastSetNotice

    /// Asse del movimento contato (su/giù o sinistra/destra); si cambia con `toggleAxis` durante la sessione.
    private(set) var axis: MovementAxis

    /// `axis`: asse dall'esercizio o dalla riga dell'elenco (conteggio libero: su/giù).
    init(position: SensorPosition, tuning: PositionTuning, parameters: WorkoutParameters,
         exercise: CatalogExercise?, options: CueOptions, readAloud: Bool, axis: MovementAxis = .upDown,
         listID: UUID? = nil, itemID: UUID? = nil, resume: SessionDraft? = nil,
         lastSetNotice: @escaping @MainActor () -> LastSetNotice = { .lastSetOnly },
         onProgress: @escaping @MainActor (SessionController) -> Void = { _ in }) {
        let targets = parameters.targets.map { SetTarget(reps: max(1, $0.reps), weightKg: $0.weightKg) }
        self.position = position
        self.exercise = exercise
        self.parameters = parameters
        self.timed = parameters.timed
        self.targets = targets
        self.totalSets = targets.count
        self.restSeconds = parameters.restSeconds
        self.listID = listID
        self.itemID = itemID
        self.resume = resume
        self.onProgress = onProgress
        let done = resume?.records ?? []
        self.weights = targets.enumerated().map { i, t in i < done.count ? done[i].weightKg : t.weightKg }
        self.metrics = done.map { ($0.averagePeak, $0.lowConfidence) }
        self.startedAt = resume?.startedAt ?? Date()
        self.engine = SessionEngine(repsPerSet: targets.map(\.reps), restSeconds: parameters.restSeconds)
        var c = tuning.config()
        c.axis = axis
        self.axis = axis
        self.motion = MotionService(config: c)
        self.cues = CueService(options: options)
        self.voiceOn = options.voice
        self.music = Music.create(settings: AppSettings.shared)
        self.musicStopped = Music.stoppedByUser
        self.hasExplanation = !(exercise?.steps.isEmpty ?? true)
        self.readAloud = readAloud
        self.explaining = hasExplanation && done.isEmpty
        self.lastSetNotice = lastSetNotice
    }

    /// Sessione ripresa dopo un'interruzione.
    var isResumed: Bool { !(resume?.records.isEmpty ?? true) }

    /// Orologio monotono: non cambia se l'utente modifica l'ora del telefono.
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    var currentSetNumber: Int {
        switch phase {
        case .working(let n): return n
        case .resting(let n, _): return n + 1
        case .notStarted: return 1
        default: return records.count
        }
    }

    /// Obiettivo della serie `set` (1 = prima), con il peso in uso.
    func target(_ set: Int) -> SetTarget {
        let i = min(max(set, 1), totalSets) - 1
        return SetTarget(reps: targets[i].reps, weightKg: weights[i])
    }

    /// Obiettivo della serie in corso (in pausa: della prossima).
    var currentTarget: SetTarget { target(currentSetNumber) }

    /// Ripetizioni obiettivo della serie in corso (in pausa: della prossima).
    var targetReps: Int { currentTarget.reps }

    /// Esercizio a tempo: secondi che mancano alla fine della serie in corso.
    var holdRemaining: Int { TimedRules.remaining(target: targetReps, elapsed: currentReps) }

    /// Apertura della schermata: spiegazione (se prevista) e poi prima serie; ripresa: pausa prima della serie successiva.
    func start() {
        // Solo la prima volta: tornando sulla schermata a sessione finita non si riaccendono i sensori.
        guard !running, phase == .notStarted else { return }
        running = true
        UIApplication.shared.isIdleTimerDisabled = true   // schermo acceso: i sensori si fermano se l'app va in background
        music?.prepare()
        if !timed {
            motion.onRepCount = { [weak self] count in
                Task { @MainActor in self?.repsUpdated(count) }
            }
        }
        if let resume, isResumed {
            if !timed { motion.start(); motion.pauseCounting() }
            apply(engine.restore(done: resume.setRecords, at: now))
            return
        }
        if !explaining { beginFirstSet() }
        else if readAloud { explain() }
        else { startAt = now + Self.readSeconds }      // senza lettura a voce: tempo per leggere, poi si parte
    }

    /// Legge di nuovo la spiegazione (prima della partenza o durante una pausa). La musica si ferma.
    func explain() {
        guard let exercise, hasExplanation else { return }
        music?.onExplanation()
        if case .resting = phase { explainingInRest = true }
        if phase == .notStarted { startAt = nil; startCountdown = nil; lastCountdown = nil }
        cues.explain(exercise) { [weak self] in
            guard let self else { return }
            // Prima serie: dopo la lettura parte il conto alla rovescia (3 s; 15 s per leggere se la voce e' spenta).
            if self.phase == .notStarted && self.explaining { self.startAt = self.now + (self.voiceOn ? 3 : Self.readSeconds) }
        }
    }

    /// Secondi per leggere la spiegazione quando non viene letta a voce.
    static let readSeconds: TimeInterval = 15

    /// "Salta": salta spiegazione e conto alla rovescia, il conteggio parte subito.
    func startNow() {
        guard phase == .notStarted else { return }
        cues.stopSpeaking()
        beginFirstSet()
    }

    private func beginFirstSet() {
        explaining = false; startAt = nil; startCountdown = nil
        if !timed { motion.start(); motion.beginSet() }
        musicOnSetStart()
        apply(engine.start(at: now))
    }

    /// Da chiamare circa 4 volte al secondo.
    func tick() {
        if phase == .notStarted, let at = startAt {
            let remaining = Int((at - now).rounded(.up))
            startCountdown = max(0, remaining)
            if remaining <= 0 { beginFirstSet(); return }
            if remaining <= 3 && lastCountdown != remaining { lastCountdown = remaining; cues.countdown(remaining) }
            return
        }
        // A tempo: i secondi trascorsi sono le "ripetizioni"; a fine tempo la serie e' completa.
        if timed && running, case .working = phase {
            let elapsed = max(0, Int((now - holdStartedAt).rounded(.down)))
            let left = TimedRules.remaining(target: engine.targetReps, elapsed: elapsed)
            if (1...3).contains(left) && lastHoldCountdown != left { lastHoldCountdown = left; cues.countdown(left) }
            apply(engine.repsCounted(elapsed, at: now))
            return
        }
        apply(engine.tick(at: now))
    }

    /// Pulsante "cambia asse": su/giù <-> sinistra/destra. Le ripetizioni già contate nella serie restano.
    func toggleAxis() { axis = axis.other; motion.setAxis(axis) }

    func stop(doneReps: Int) {
        apply(engine.stop(doneReps: doneReps, at: now))
        if trustReps(records.count) { onProgress(self) }
    }

    /// Ripetizioni della serie `set` indicate dall'utente: non dipendono piu' dal conteggio del sensore.
    /// Vero se prima il conteggio era poco affidabile.
    @discardableResult
    private func trustReps(_ set: Int) -> Bool {
        guard metrics.indices.contains(set - 1), metrics[set - 1].low else { return false }
        metrics[set - 1].low = false
        return true
    }
    func skipRest() { apply(engine.skipRest(at: now)) }
    func endEarly() { apply(engine.endNow(at: now)) }

    /// Ultima serie fatta (da correggere in pausa o nel riepilogo); nil se non ce ne sono.
    var lastRecord: SetRecord? { records.last }

    /// Correzione della serie `set` gia' fatta (piano Pro, 30 novembre 2026): ripetizioni davvero fatte (nil = non
    /// cambiano; a tempo i secondi li misura il timer) e peso usato, che passa anche alle serie che restano
    /// (`SetCorrection.carryWeight`). La bozza per la ripresa si aggiorna.
    func correctSet(_ set: Int, doneReps: Int?, weightKg: Double) {
        if let doneReps, !timed, engine.correct(set: set, doneReps: doneReps) {
            trustReps(set)
            records = engine.records
        }
        weights = SetCorrection.carryWeight(weights, set: set, newKg: weightKg)
        corrections += 1
        onProgress(self)
    }

    /// Peso cambiato rispetto ai parametri con cui e' partito l'esercizio.
    var weightsChanged: Bool { weights != targets.map(\.weightKg) }

    /// Parametri per l'elenco a fine esercizio: stesse ripetizioni obiettivo, pesi usati (`SetCorrection.updatedParameters`).
    func updatedParameters() -> WorkoutParameters { SetCorrection.updatedParameters(parameters, weights: weights) }

    /// C'e' la musica (Voce e musica > Musica accesa): in sessione si vede "Ferma musica" / "Riprendi musica".
    var hasMusic: Bool { music != nil }

    /// Pulsante "Ferma musica" / "Riprendi musica". Durante la spiegazione la ripresa aspetta l'inizio della serie.
    func toggleMusic() {
        guard let music else { return }
        if Music.stoppedByUser {
            Music.stoppedByUser = false
            if !explaining && phase != .notStarted { music.onSetStart() }
        } else {
            Music.stoppedByUser = true
            music.pause()
        }
        musicStopped = Music.stoppedByUser
    }

    /// Rilascia sensori, schermo e audio. Fine dell'allenamento (uscita dalla sessione, app in background): la musica
    /// si mette in pausa, tranne quando si passa all'esercizio successivo (`continuesWithNext`).
    func end() {
        guard running else { return }
        running = false
        motion.onRepCount = nil
        motion.stop()
        UIApplication.shared.isIdleTimerDisabled = false
        cues.shutdown()
        if !continuesWithNext && !Music.stoppedByUser { music?.pause() }
        music?.release()
    }

    /// Inizio di una serie: la musica riparte, se l'utente non l'ha fermata.
    private func musicOnSetStart() { if !Music.stoppedByUser { music?.onSetStart() } }

    private func repsUpdated(_ count: Int) {
        guard running else { return }
        apply(engine.repsCounted(count, at: now))
        if case .working = phase { cues.repCounted(engine.currentReps, target: engine.targetReps) }
    }

    private func apply(_ list: [SessionCue]) {
        let setNow: Int = { if case .working(let n) = engine.phase { return n } else { return currentSetNumber } }()
        for cue in list {
            // Una spiegazione riascoltata in pausa non deve sovrapporsi al conto alla rovescia e alla nuova serie.
            if explainingInRest {
                switch cue {
                case .restCountdown, .restEnded, .sessionFinished: explainingInRest = false; cues.stopSpeaking()
                default: break
                }
            }
            if case .restEnded = cue { musicOnSetStart() }   // prima della voce: la musica riparte a inizio serie
            cues.play(cue, currentSet: setNow, totalSets: totalSets)
            // Serie diverse: a inizio pausa si annunciano ripetizioni e peso della prossima serie, se cambiano.
            if case .restStarted = cue, case .resting(let done, _) = engine.phase, target(done + 1) != target(done) {
                cues.announceSet(target(done + 1))
            }
            // Pausa prima dell'ultima serie: avviso e presentazione del prossimo esercizio (o fine della giornata).
            if case .restStarted = cue, case .resting(let done, _) = engine.phase,
               WorkoutListLogic.isRestBeforeLastSet(afterSet: done, totalSets: totalSets) {
                cues.announceLastSet(lastSetNotice())
            }
            if !timed {
                switch cue {
                case .restStarted, .sessionFinished: motion.pauseCounting()
                case .restEnded: motion.beginSet()
                default: break
                }
            }
        }
        let before = phase
        phase = engine.phase
        // Inizio di una serie (anche a tempo): parte il timer della tenuta.
        if case .working = phase, phase != before { holdStartedAt = now; lastHoldCountdown = nil }
        currentReps = engine.currentReps
        let doneBefore = records.count
        records = engine.records
        while metrics.count < records.count {
            metrics.append(timed ? (0, false) : (motion.averagePeak, motion.lowConfidence))
        }
        if records.count != doneBefore || (phase == .finished && before != .finished) { onProgress(self) }
    }

    /// Serie fatte finora nel formato della bozza (con le misure del sensore).
    private func setLogs() -> [DraftSetLog] {
        records.enumerated().map { i, r in
            let m = i < metrics.count ? metrics[i] : (peak: 0.0, low: false)
            return DraftSetLog(number: r.number, plannedReps: r.plannedReps, doneReps: r.doneReps,
                               stoppedEarly: r.stoppedEarly, durationSeconds: r.durationSeconds,
                               averagePeak: m.peak, lowConfidence: m.low, weightKg: target(r.number).weightKg)
        }
    }

    /// Bozza per riprendere l'esercizio se l'app viene chiusa (`DraftStore`); nil se non c'e' niente da riprendere
    /// (nessuna serie fatta o esercizio finito).
    func makeDraft() -> SessionDraft? {
        guard !records.isEmpty, phase != .finished else { return nil }
        return SessionDraft(savedAt: Date(), startedAt: startedAt, exerciseID: exercise?.id ?? "",
                            exerciseName: exercise?.name ?? "", position: position, parameters: parameters, axis: axis,
                            listID: listID, itemID: itemID, records: setLogs())
    }

    /// La sessione appena svolta nel formato del motore adattivo (piano Pro).
    func sample() -> SessionSample {
        SessionSample(date: startedAt, weightKg: weights.max() ?? weightKg, sets: records.enumerated().map { i, r in
            SessionSetSample(doneReps: r.doneReps, plannedReps: r.plannedReps, stoppedEarly: r.stoppedEarly,
                             averagePeak: i < metrics.count ? metrics[i].peak : 0)
        }, plannedSets: totalSets)
    }

    /// La sessione nel formato dei record personali (senza creare un record dell'archivio).
    func sessionLog() -> SessionLog {
        SessionLog(id: "", startedAt: ProfileStats.millis(startedAt), plannedSets: totalSets, exerciseID: exercise?.id ?? "",
                   exerciseName: exercise?.name ?? "", weightKg: weightKg,
                   sets: setLogs().map {
                       SetLog(number: $0.number, plannedReps: $0.plannedReps, doneReps: $0.doneReps, stoppedEarly: $0.stoppedEarly,
                              lowConfidence: $0.lowConfidence, weightKg: $0.weightKg)
                   }, timed: timed)
    }

    /// Record da salvare nello storico (solo con il consenso ai dati sulla salute).
    func makeRecord() -> WorkoutSessionRecord {
        SessionRecords.make(startedAt: startedAt, position: position, plannedSets: totalSets, plannedReps: targets[0].reps,
                            restSeconds: restSeconds, exerciseID: exercise?.id ?? "", exerciseName: exercise?.name ?? "",
                            weightKg: weightKg, timed: timed, sets: setLogs())
    }
}

/// Conversione delle serie fatte (anche di una bozza scartata) in un record dello storico (SwiftData).
enum SessionRecords {
    static func make(startedAt: Date, position: SensorPosition, plannedSets: Int, plannedReps: Int, restSeconds: Int,
                     exerciseID: String, exerciseName: String, weightKg: Double, timed: Bool,
                     sets: [DraftSetLog]) -> WorkoutSessionRecord {
        let session = WorkoutSessionRecord(startedAt: startedAt, endedAt: Date(), limb: position.rawValue,
                                           plannedSets: plannedSets, plannedReps: plannedReps, restSeconds: restSeconds,
                                           exerciseID: exerciseID, exerciseName: exerciseName, weightKg: weightKg,
                                           timed: timed)
        for s in sets {
            session.sets.append(SetLogRecord(number: s.number, plannedReps: s.plannedReps, doneReps: s.doneReps,
                                             stoppedEarly: s.stoppedEarly, durationSeconds: s.durationSeconds,
                                             averagePeak: s.averagePeak, lowConfidence: s.lowConfidence,
                                             weightKg: s.weightKg))
        }
        return session
    }

    /// Esercizio interrotto scartato: le serie gia' fatte vanno nello storico.
    static func make(_ d: SessionDraft) -> WorkoutSessionRecord {
        make(startedAt: d.startedAt, position: d.position, plannedSets: d.totalSets,
             plannedReps: d.parameters.targets.first?.reps ?? d.reps, restSeconds: d.restSeconds,
             exerciseID: d.exerciseID, exerciseName: d.exerciseName, weightKg: d.records.first?.weightKg ?? d.weightKg,
             timed: d.timed, sets: d.records)
    }
}
