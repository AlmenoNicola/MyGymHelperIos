import SwiftUI
import SwiftData
import MyGymHelperCore

/// Riepilogo di fine allenamento. Pro: consigli a regole fisse e consiglio adattivo per la prossima volta
/// (calcolato con lo storico dell'esercizio, la sessione appena finita e la scheda caricata).
struct SessionSummaryView: View {
    let controller: SessionController
    let tier: SubscriptionTier
    let saved: Bool
    /// Testo del pulsante finale ("Fine" o "Torna all'elenco").
    var doneKey: LocalizedStringKey = "session.done"
    /// Elenco della sessione: quando tutti i suoi esercizi sono fatti si mostra il totale delle calorie.
    var listID: UUID? = nil
    /// Esercizio successivo dell'elenco da proporre (nil = nessuno).
    var nextName: String? = nil
    var onNext: (() -> Void)? = nil
    var onDone: () -> Void

    @Query(sort: \WorkoutSessionRecord.startedAt) private var sessions: [WorkoutSessionRecord]
    @Query(sort: \TrainingPlanRecord.createdAt) private var plans: [TrainingPlanRecord]
    @Environment(CatalogStore.self) private var catalog
    /// Domanda della revisione: nil = da decidere, true = risposto, false = "Non ora".
    @State private var reviewAnswered: Bool?
    @State private var reviewDue: Bool?
    private var review: PlanReviewStore { PlanReviewStore.shared }

    private var records: [SetRecord] { controller.records }

    private var current: WorkoutParameters { controller.parameters }

    /// Calorie stimate di questo esercizio (stesso calcolo salvato nell'elenco).
    private var sessionKcal: Double {
        CalorieEstimator.exerciseKcal(sets: records, restSeconds: controller.restSeconds,
                                      isCompound: controller.exercise?.isCompound ?? false,
                                      bodyWeightKg: ProfileData.bodyWeightKg(), timed: controller.timed)
    }

    /// Regole fisse: con l'esercizio si usano multiarticolare/gambe reali; senza, si deduce dall'arto scelto.
    private var fixed: CoachingResult? {
        // Esercizi a tempo: niente consigli su peso e ripetizioni (i valori sono secondi di tenuta).
        guard FeatureGate.isAvailable(.fixedCoaching, for: tier), !records.isEmpty, !controller.timed else { return nil }
        let compound = controller.exercise?.isCompound ?? false
        let lower = controller.exercise?.isLowerBody ?? controller.position.isLowerBody
        return FixedCoaching.advise(sets: records.map(\.outcome), isCompound: compound, isLowerBody: lower,
                                    plannedSets: controller.totalSets)
    }

    private var adaptive: AdaptiveAdvice? {
        guard FeatureGate.isAvailable(.adaptiveCoaching, for: tier), !records.isEmpty, !controller.timed,
              let exercise = controller.exercise else { return nil }
        // La sessione appena salvata e' gia' nello storico: si esclude e si aggiunge quella in memoria.
        let past = sessions.filter { abs($0.startedAt.timeIntervalSince(controller.startedAt)) > 1 }
        let history = CoachingService.samples(for: exercise.id, from: past) + [controller.sample()]
        return AdaptiveCoach.advise(history: history, isCompound: exercise.isCompound,
                                    defaultSets: controller.totalSets, defaultReps: controller.targets[0].reps,
                                    plan: CoachingService.planTarget(for: exercise, plans: plans))
    }

    /// Record battuti in questa sessione (si ricalcolano se si corregge una serie).
    private var newRecords: [NewRecord] {
        guard let id = controller.exercise?.id else { return [] }
        return PersonalRecords.newRecords(history: sessions.filter { $0.exerciseID == id }.map(\.log), session: controller.sessionLog())
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ScreenHeader(symbol: "flag.checkered", title: "summary.title", subtitle: "summary.subtitle")

                VStack(spacing: 14) {
                    if let exercise = controller.exercise {
                        HStack {
                            Text(verbatim: exercise.name).appType(.sectionTitle, weight: .bold, uppercase: true)
                            Spacer()
                            if !controller.isVaried && controller.weightKg > 0 { Text(verbatim: controller.weightKg.kgText).foregroundStyle(.secondary) }
                        }
                    }
                    ForEach(records, id: \.number) { r in
                        HStack {
                            // A tempo: secondi tenuti sui secondi previsti ("Serie 1: 25 s/30 s").
                            if controller.timed {
                                Text("timed.setResult \(r.number) \(TimedRules.format(r.doneReps)) \(TimedRules.format(r.plannedReps))")
                                    .appType(.cardTitle)
                            } else {
                                Text("session.setResult \(r.number) \(r.doneReps) \(r.plannedReps)").appType(.cardTitle)
                            }
                            Spacer()
                            // Serie diverse: il peso di ogni serie.
                            if controller.isVaried, controller.target(r.number).weightKg > 0 {
                                Text(verbatim: controller.target(r.number).weightKg.kgText).appType(.secondary).foregroundStyle(.secondary)
                            }
                            if r.stoppedEarly {
                                Text("session.stoppedTag").appType(.caption, weight: .bold)
                                    .padding(.horizontal, 10).padding(.vertical, 4)
                                    .background(.red.opacity(0.35), in: Capsule())
                            } else {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                            }
                        }
                    }
                    if records.isEmpty { Text("summary.empty").foregroundStyle(.secondary) }
                    // Pro: correzione dell'ultima serie (dopo l'ultima serie non c'e' la pausa). Storico ed elenco si aggiornano.
                    SetCorrectionButton(controller: controller, tier: tier, last: true)
                    // Calorie bruciate (stima) delle serie fatte
                    let kcal = CalorieEstimator.display(sessionKcal)
                    if kcal > 0 {
                        HStack(spacing: 8) {
                            Image(systemName: "flame.fill").font(.system(size: 18 * AppTextScale)).foregroundStyle(Theme.done)
                            Text("calories.session \(kcal)").appType(.secondary, weight: .semibold)
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard()

                let beaten = newRecords
                if !beaten.isEmpty { NewRecordsCard(records: beaten) }

                if let adaptive {
                    AdviceCard(title: "advice.nextTime", reasons: adaptive.reasonKeys,
                               parameters: adaptive.parameters(from: current), before: current)
                } else if let fixed {
                    AdviceCard(title: "advice.title", reasons: [fixed.reasonKey], parameters: fixed.applied(to: current),
                               details: fixed.advice.map { $0.textKey(bodyweight: current.maxWeightKg == 0) })
                } else if !records.isEmpty && !controller.timed {
                    LockedNote(key: "advice.locked").glassCard(padding: 16)
                }

                if FeatureGate.isAvailable(.adaptiveCoaching, for: tier), controller.exercise == nil, !records.isEmpty {
                    Label("advice.chooseExercise", systemImage: "info.circle")
                        .appType(.caption).foregroundStyle(.secondary)
                }

                // Revisione della scheda ogni due settimane (Pro): la domanda compare a fine allenamento.
                if saved, !records.isEmpty, !controller.timed, let exercise = controller.exercise,
                   FeatureGate.isAvailable(.adaptiveCoaching, for: tier) {
                    if reviewAnswered == true {
                        PlanReviewAnsweredNote(working: review.working, hasProposal: review.state.pending != nil)
                    } else if reviewAnswered == nil, reviewDue == true, let active = PlanReviewStore.activePlan(plans) {
                        PlanReviewQuestionCard(planName: active.record.name, onAnswer: { f in
                            reviewAnswered = true
                            review.start(f, plans: plans, sessions: sessions, catalog: catalog.all)
                        }, onLater: { reviewAnswered = false })
                    }
                    Color.clear.frame(height: 0).onAppear {
                        if reviewDue == nil {
                            reviewDue = review.shouldAsk(plans: plans, sessions: sessions, catalog: catalog.all, exerciseID: exercise.id)
                        }
                    }
                }

                if !saved {
                    Label("session.notSaved", systemImage: "info.circle")
                        .appType(.caption).foregroundStyle(.secondary)
                }

                // Ultimo esercizio dell'elenco appena finito: totale delle calorie di tutto l'allenamento
                if let list = WorkoutListStore.shared.list(listID), !list.items.isEmpty, list.items.allSatisfy(\.done) {
                    CaloriesTotalCard(items: list.items)
                }

                if let nextName, let onNext {
                    // Si propone il prossimo esercizio: parte solo quando l'utente lo avvia dalla schermata "Pronto".
                    Button(action: onNext) {
                        Label("workout.nextExercise \(nextName)", systemImage: "forward.fill")
                            .appType(.cta).lineLimit(1).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.glassProminent).appType(.button).tint(Theme.accent)
                    Button(action: onDone) {
                        Text(doneKey).lineLimit(1).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass).appType(.button)
                } else {
                    Button(action: onDone) {
                        Text(doneKey).appType(.cardTitle).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.glassProminent).appType(.button).tint(Theme.accent)
                }
            }
        }
    }
}
