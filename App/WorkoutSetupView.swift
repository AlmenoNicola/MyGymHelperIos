import SwiftUI
import SwiftData
import MyGymHelperCore

/// Scheda Allenamento: in alto l'elenco attuale (esercizi con serie, ripetizioni, peso e pausa; quelli svolti in verde,
/// "Reset" in fondo), sotto la scelta degli esercizi: mappa del corpo e lista di tutti gli esercizi, filtrata dai muscoli
/// scelti; in evidenza quelli che li allenano tutti. Toccando un esercizio si impostano i parametri e si aggiunge all'elenco.
struct WorkoutSetupView: View {
    @Environment(SubscriptionManager.self) private var subscriptions
    @Environment(CatalogStore.self) private var catalog
    @AppStorage(ConsentStore.grantedAtKey) private var consentAt = 0.0
    @State private var showLists = false
    /// Riquadro degli esercizi caricati: chiuso all'apertura, resta com'è mentre si entra in un esercizio e si torna.
    @State private var itemsExpanded = false
    /// Riquadri "Le mie schede" e "Schede pronte": chiusi all'avvio, restano come sono tornando da un dettaglio.
    @State private var myPlansExpanded = false
    @State private var presetsExpanded = false
    @Query(sort: \TrainingPlanRecord.createdAt, order: .reverse) private var planRecords: [TrainingPlanRecord]
    @State private var toDelete: WorkoutItem?
    @State private var sessionTarget: SessionTarget?
    @State private var editTarget: EditTarget?

    private var tier: SubscriptionTier { subscriptions.tier }
    private var store: WorkoutListStore { WorkoutListStore.shared }
    private var list: WorkoutListStore.WorkoutList? { store.list(AppSettings.shared.currentListID) }
    private var canChooseLists: Bool { FeatureGate.isAvailable(.savedExerciseLists, for: tier) }
    /// Nessun elenco salvato e "Crea la tua scheda" disponibile: al posto della card dell'elenco i due pulsanti.
    private var showCreateFirst: Bool { store.lists.isEmpty && FeatureGate.isAvailable(.customPlans, for: tier) }
    /// Numero di schede nel riquadro "Le mie schede": scritte a mano (Pro con consenso) e create con
    /// "Crea la tua scheda" (Pro).
    private var myPlansCount: Int {
        (UserPlanCards.visible(tier: tier, consentAt: consentAt) ? planRecords.count : 0)
            + (FeatureGate.isAvailable(.customPlans, for: tier) ? CustomPlanStore.shared.plans.count : 0)
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                ScreenHeader(symbol: "bolt.heart.fill", title: "setup.title", subtitle: "setup.subtitle")
                    .tutorialTarget(TutorialTarget.tabWorkout)
                // Esercizio interrotto (app chiusa dal sistema): Riprendi / Scarta.
                ResumeSessionCard { sessionTarget = $0 }
                if showCreateFirst {
                    // Primo uso (Pro): card "Crea una scheda" (su misura o da lista di esercizi); sotto resta la
                    // possibilita' di aggiungere esercizi singoli.
                    CreatePlanCard(tier: tier, prominent: true)
                        .tutorialTarget(TutorialTarget.workoutList)
                    AddExerciseButton()
                } else {
                    listCard.tutorialTarget(TutorialTarget.workoutList)
                    // "Crea una scheda" (su misura o da lista di esercizi, 18 novembre 2026) sotto il riquadro
                    // dell'elenco. Senza elenchi (Pro) e' gia' in cima, quindi qui non si ripete.
                    CreatePlanCard(tier: tier)
                }
                // "Schede pronte" in un riquadro a parte, chiuso all'inizio (tutorial: passo "presets")
                presetsBox
                Button { sessionTarget = SessionTarget(exercise: nil, parameters: WorkoutItem.defaultParameters) } label: {
                    Label("workout.freeCount", systemImage: "timer").lineLimit(1).frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass).appType(.button)
                .tutorialTarget(TutorialTarget.workoutFree)
                // "Storico allenamenti" è passato in fondo alla scheda Profilo
            }
            .padding(20)
        }
        // Passo del tutorial su "Aggiungi esercizio": si apre da solo il riquadro degli esercizi caricati,
        // così il pulsante (in fondo agli esercizi) è visibile e si può illuminare.
        // Schede create aggiornate (anche tornando dall'editor)
        .onAppear { CustomPlanStore.shared.reload() }
        .onChange(of: TutorialController.shared.currentTarget, initial: true) { _, target in
            if target == TutorialTarget.workoutAdd { itemsExpanded = true }
        }
        .tutorialScrollFollow()
        .appScreen()
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $sessionTarget) { WorkoutSessionView(target: $0) }
        .navigationDestination(item: $editTarget) { t in
            ItemEditorView(exercise: t.exercise, listID: t.listID, item: t.item,
                           onAlternative: { choice in alternativeFromEditor(t, choice) })
        }
        .sheet(isPresented: $showLists) { ListPickerSheet() }
        .alert("workout.deleteItem", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } })) {
            Button("history.delete", role: .destructive) {
                if let item = toDelete, let list { store.deleteItem(item.id, from: list.id) }
                toDelete = nil
            }
            Button("info.cancel", role: .cancel) { toDelete = nil }
        } message: {
            Text(verbatim: toDelete.flatMap { catalog.exercise(id: $0.exerciseID)?.name } ?? "")
        }
        .onAppear { store.reload() }
    }

    // MARK: - Elenco

    /// Intestazione del riquadro degli esercizi caricati: quanti sono, quanti svolti, freccia apri/chiudi.
    private func loadedItemsHeader(_ list: WorkoutListStore.WorkoutList) -> some View {
        let total = list.items.count
        let done = list.items.filter(\.done).count
        return Button {
            withAnimation(.snappy) { itemsExpanded.toggle() }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "list.bullet").appFont(.headline).foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("workout.itemsLoaded \(total)").appType(.secondary, weight: .bold).lineLimit(1).minimumScaleFactor(0.75)
                    Text("workout.itemsDone \(done) \(total)").appType(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").appFont(.footnote, weight: .semibold).foregroundStyle(.secondary)
                    .rotationEffect(.degrees(itemsExpanded ? 180 : 0))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(padding: 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text(itemsExpanded ? "workout.itemsHide" : "workout.itemsShow"))
    }

    /// Intestazione di un riquadro richiudibile, stessa forma di "Esercizi caricati": icona, titolo, freccia.
    private func collapsibleHeader(symbol: String, title: Text, expanded: Binding<Bool>) -> some View {
        Button {
            withAnimation(.snappy) { expanded.wrappedValue.toggle() }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol).appFont(.headline).foregroundStyle(Theme.accent)
                title.appType(.secondary, weight: .bold).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                Image(systemName: expanded.wrappedValue ? "chevron.up" : "chevron.down")
                    .appFont(.footnote, weight: .semibold).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(padding: 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Riquadro "Le mie schede (N)" dentro la card dell'elenco, sotto "Esercizi caricati": schede scritte a mano
    /// ("Fatta da te") e create con "Crea la tua scheda" ("Creata dall'app"). Solo se ce n'e' almeno una.
    @ViewBuilder
    private var myPlansBox: some View {
        let count = myPlansCount
        if count > 0 {
            collapsibleHeader(symbol: "doc.text", title: Text("workout.myPlans \(count)"), expanded: $myPlansExpanded)
            if myPlansExpanded {
                VStack(spacing: 12) {
                    UserPlanCards()
                    CustomPlanCards(tier: tier)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    /// Riquadro "Schede pronte": solo le schede pronte (per allenamenti a settimana) e, nel Free, il lucchetto.
    private var presetsBox: some View {
        VStack(spacing: 16) {
            collapsibleHeader(symbol: "calendar", title: Text("presets.title"), expanded: $presetsExpanded)
                .tutorialTarget(TutorialTarget.workoutPresets)
            if presetsExpanded {
                VStack(spacing: 16) { PresetPlanCards(tier: tier) }
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private var listCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("workout.list").appType(.caption).foregroundStyle(.secondary)
                    if let list { Text(verbatim: list.name).appType(.sectionTitle, weight: .bold, uppercase: true).lineLimit(1) }
                    else { Text("workout.todayList").appType(.sectionTitle, weight: .bold, uppercase: true).lineLimit(1) }
                }
                Spacer()
                if canChooseLists {
                    Button("workout.changeList") { showLists = true }.buttonStyle(.glass).appType(.button).lineLimit(1)
                }
            }
            if list?.items.isEmpty ?? true {
                Text("workout.emptyList").appType(.secondary).foregroundStyle(.secondary)
                AddExerciseButton()
                // Elenco vuoto: "Le mie schede" subito sotto
                myPlansBox
            }
            if let list {
                // Esercizi già caricati: riquadro chiuso; toccandolo si apre (e si richiude) l'elenco.
                if !list.items.isEmpty {
                    loadedItemsHeader(list)
                    if itemsExpanded {
                        // Distretti muscolari di tutto l'elenco attuale (esercizi trovati nel catalogo)
                        MuscleDistrictsBox(title: "ex.listDistricts",
                                           exercises: list.items.compactMap { catalog.exercise(id: $0.exerciseID) },
                                           stateKey: "current:\(list.id.uuidString)")
                        ForEach(Array(list.items.enumerated()), id: \.element.id) { index, item in
                            itemRow(number: index + 1, item: item, list: list)
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                        // "Aggiungi esercizio" dopo l'ultimo esercizio
                        AddExerciseButton()
                    }
                    // "Le mie schede" sotto "Esercizi caricati", prima di "Esercizio successivo" e Reset
                    myPlansBox
                }
                if !list.items.isEmpty {
                    Toggle("workout.autoNext", isOn: Binding(get: { list.autoNext }, set: { store.setAutoNext($0, for: list.id) }))
                        .tint(Theme.accent)
                    if let next = WorkoutListLogic.nextPending(list.items) {
                        Button { start(next, in: list) } label: {
                            Label("workout.startNext \(catalog.exercise(id: next.exerciseID)?.name ?? "")", systemImage: "play.fill")
                                .appType(.cta).lineLimit(1).frame(maxWidth: .infinity).padding(.vertical, 6)
                        }
                        .buttonStyle(.glassProminent).appType(.button).tint(Theme.accent)
                    } else {
                        Text("workout.allDone").appType(.secondary).foregroundStyle(.secondary)
                    }
                    Button { store.reset(list.id) } label: {
                        Label("workout.reset", systemImage: "arrow.counterclockwise").lineLimit(1).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass).appType(.button)
                    .disabled(!list.items.contains { $0.done })
                    // Totale delle calorie (stima) degli esercizi fatti, dopo Reset
                    if list.items.contains(where: \.done) {
                        CaloriesTotalCard(items: list.items)
                    }
                }
            }
            if consentAt == 0 {
                Text("workout.notSavedNote").appType(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    /// Riga dell'elenco: tocco = avvia; matita = modifica; cestino = elimina. Svolto = verde.
    private func itemRow(number: Int, item: WorkoutItem, list: WorkoutListStore.WorkoutList) -> some View {
        let exercise = catalog.exercise(id: item.exerciseID)
        return VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 10) {
            Button { start(item, in: list) } label: {
                HStack(spacing: 10) {
                    if item.done {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.done).appFont(.title3)
                    } else {
                        Text(verbatim: "\(number)").appType(.cardTitle).foregroundStyle(Theme.accent).frame(width: 22)
                    }
                    if let exercise { MuscleThumbnail(exercise: exercise, height: 42) }
                    VStack(alignment: .leading, spacing: 2) {
                        if let exercise { Text(verbatim: exercise.name).appType(.secondary, weight: .bold).lineLimit(1) }
                        else { Text("workout.missingExercise").appType(.secondary, weight: .bold).lineLimit(1) }
                        Text(verbatim: item.parameters.summaryText).appType(.caption).foregroundStyle(.secondary)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        // Esercizio fatto: calorie bruciate (stima) nelle serie fatte
                        let kcal = CalorieEstimator.display(item.kcal)
                        if item.done && kcal > 0 {
                            HStack(spacing: 4) {
                                Image(systemName: "flame.fill").font(.system(size: 14 * AppTextScale))
                                Text("calories.item \(kcal)").appType(.caption, weight: .semibold)
                            }
                            .foregroundStyle(Theme.done)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(exercise == nil)
            if let exercise {
                Button { editTarget = EditTarget(exercise: exercise, listID: list.id, item: item) } label: {
                    Image(systemName: "pencil")
                }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .accessibilityLabel(Text("workout.editItem"))
            }
            Button { toDelete = item } label: { Image(systemName: "trash") }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .accessibilityLabel(Text("workout.deleteItem"))
        }
        // Distretti dell'esercizio: il tocco apre o chiude solo il riquadro, non avvia l'esercizio
        if let exercise {
            MuscleDistrictsBox(title: "ex.districts", exercises: [exercise], stateKey: "item:\(item.id.uuidString)")
                .padding(.trailing, 4).padding(.bottom, 2)
        }
        }
        .tintedCard(item.done ? Theme.done : nil, padding: 14)
    }

    /// "Fai esercizio alternativo" dalla matita (9 novembre 2026). Si chiudono modifica, scelta e modifica
    /// dell'alternativa; "Solo per questa sessione" apre poi "Pronto" con l'alternativa (con "Al posto di" e
    /// "Torna a"); "Sostituisci nell'elenco" aggiorna la riga e resta sull'elenco, senza avviare l'esercizio.
    private func alternativeFromEditor(_ t: EditTarget, _ choice: EditorAlternative) {
        editTarget = nil
        guard let listID = t.listID, let item = t.item else { return }
        if choice.permanent {
            let current = store.list(listID)?.items.first { $0.id == item.id } ?? item
            var replaced = WorkoutListLogic.replaceExercise(current, exerciseID: choice.picked.id, parameters: choice.parameters)
            replaced.movement = MovementRules.override(choice.picked, choice.movement)   // solo se diverso dal catalogo
            store.updateItem(replaced, in: listID)
        } else {
            let target = SessionTarget(exercise: choice.picked, parameters: choice.parameters, listID: listID, itemID: item.id,
                                       replacing: t.exercise, replacingParameters: choice.originalParameters,
                                       movement: choice.movement)
            // Prima si chiude la pila della modifica, poi si apre "Pronto" (due cambi di navigazione insieme non vanno)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { sessionTarget = target }
        }
    }

    private func start(_ item: WorkoutItem, in list: WorkoutListStore.WorkoutList) {
        guard let exercise = catalog.exercise(id: item.exerciseID) else { return }
        sessionTarget = SessionTarget(exercise: exercise, parameters: item.parameters, listID: list.id, itemID: item.id)
    }
}

/// "Allenamento interrotto" (19 novembre 2026): se il sistema ha chiuso l'app a meta' di un esercizio, in cima ad
/// Allenamento si propone di riprenderlo dalla pausa prima della serie successiva ("Riprendi") oppure di chiuderlo
/// salvando le serie gia' fatte ("Scarta").
private struct ResumeSessionCard: View {
    var onResume: (SessionTarget) -> Void
    @Environment(CatalogStore.self) private var catalog
    @Environment(\.modelContext) private var context
    @AppStorage(ConsentStore.grantedAtKey) private var consentAt = 0.0
    private var drafts: DraftStore { DraftStore.shared }

    var body: some View {
        if let d = drafts.session {
            let exercise = d.exerciseID.isEmpty ? nil : catalog.exercise(id: d.exerciseID)
            let name = exercise?.name ?? (d.exerciseName.isEmpty ? String(localized: "setup.noExercise") : d.exerciseName)
            VStack(alignment: .leading, spacing: 10) {
                Label("resume.session.title", systemImage: "clock.arrow.circlepath")
                    .appType(.cardTitle).foregroundStyle(Theme.accent)
                Text("resume.session.body \(name) \(d.doneSets) \(d.totalSets)").appType(.secondary).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Button { discard(d, exercise: exercise) } label: {
                        Label("resume.discard", systemImage: "xmark").lineLimit(1).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass).appType(.button)
                    Button {
                        // La bozza resta finche' la sessione ripresa non salva la serie successiva (o finisce).
                        onResume(SessionTarget(exercise: exercise, parameters: d.parameters, listID: d.listID, itemID: d.itemID,
                                               movement: d.axis, resume: d))
                    } label: {
                        Label("resume.continue", systemImage: "play.fill").lineLimit(1).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent).appType(.button).tint(Theme.accent)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .tintedCard(Theme.accent)
        }
    }

    /// "Scarta": le serie gia' fatte si salvano nello storico (e l'esercizio dell'elenco diventa verde), poi la bozza si toglie.
    private func discard(_ d: SessionDraft, exercise: CatalogExercise?) {
        if !d.records.isEmpty {
            if let listID = d.listID, let itemID = d.itemID {
                let kcal = CalorieEstimator.exerciseKcal(sets: d.setRecords, restSeconds: d.restSeconds,
                                                         isCompound: exercise?.isCompound ?? false,
                                                         bodyWeightKg: ProfileData.bodyWeightKg(), timed: d.timed)
                WorkoutListStore.shared.setDone(itemID, in: listID, kcal: kcal)
            }
            if consentAt > 0 {
                context.insert(SessionRecords.make(d))
                context.saveOrWarn()
            }
        }
        drafts.clearSession()
    }
}

/// "Aggiungi esercizio": pulsante secondario a tutta larghezza (testo e icona nel colore d'accento) che apre la
/// schermata Aggiungi esercizi. Sta dentro la card dell'elenco (o sotto "Crea la tua scheda" se non ci sono elenchi).
private struct AddExerciseButton: View {
    var body: some View {
        NavigationLink { AddExerciseView() } label: {
            Label("workout.addExercise", systemImage: "plus").appType(.cardTitle).lineLimit(1)
                .foregroundStyle(Theme.accent).frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass).appType(.button)
        .tutorialTarget(TutorialTarget.workoutAdd)
    }
}

/// Aggiunta di esercizi all'elenco attuale: mappa del corpo, tipo, ricerca e lista di tutti gli esercizi, filtrata dai
/// muscoli scelti; in evidenza quelli che li allenano tutti. Toccando un esercizio si impostano i parametri e si
/// aggiunge all'elenco; poi si torna qui per aggiungerne altri. Come AddExerciseScreen su Android.
///
/// Con `alternativeFor` diventa la scelta dell'esercizio alternativo ("Fai esercizio alternativo", come
/// AlternativeExerciseScreen su Android): muscoli principali dell'originale già scelti, l'originale non compare.
/// Toccando un esercizio si apre la modifica dei parametri (ItemEditorView in modalità alternativa, partendo da quelli
/// dell'originale); da lì "Solo per questa sessione" o "Sostituisci nell'elenco" chiamano `onPick` (9 novembre 2026).
/// Indietro dall'editor si torna a questa scelta.
struct AddExerciseView: View {
    @Environment(SubscriptionManager.self) private var subscriptions
    @Environment(CatalogStore.self) private var catalog
    var alternativeFor: CatalogExercise? = nil
    /// Esercizio alternativo deciso nell'editor: esercizio scelto, parametri, asse del movimento e se è definitivo
    /// ("Sostituisci nell'elenco").
    var onPick: ((CatalogExercise, WorkoutParameters, MovementAxis, Bool) -> Void)? = nil
    /// Parametri dell'esercizio originale (punto di partenza dell'alternativa).
    private var originalParameters = WorkoutItem.defaultParameters
    /// Vero se la sessione viene da un esercizio dell'elenco: si può sostituire nell'elenco.
    private var canReplace = false
    @State private var editTarget: EditTarget?
    // Restano tornando dall'editor (la vista resta nella pila di navigazione).
    @State private var side: BodySide = .front
    @State private var selected: Set<MuscleGroup> = []
    @State private var query = ""
    @State private var kind: ExerciseKind?
    /// Filtro "Corpo libero": solo esercizi senza attrezzi.
    @State private var bodyweight = false
    /// Pillole "Attrezzo" scelte (piano Pro, 30 novembre 2026).
    @State private var equipment: Set<String> = []
    /// Esercizi mostrati (a pagine da 40: il catalogo ne ha quasi 900). Cambiando un filtro si riparte da 40.
    @State private var shown = CatalogFilter.pageSize
    @Query(sort: \WorkoutSessionRecord.startedAt) private var sessions: [WorkoutSessionRecord]
    /// Riquadro "Consigliati per te": chiuso all'inizio.
    @State private var recommendedOpen = false
    /// Scelta di un esercizio per l'editor della scheda (19 novembre 2026): toccando un esercizio si chiama `onSelect`.
    private var onSelect: ((CatalogExercise) -> Void)? = nil
    /// Esercizio da cambiare nella scheda ("Cambia esercizio"), nil = esercizio nuovo.
    private var pickingReplacing: CatalogExercise? = nil

    init() {}

    /// Scelta dal catalogo per l'editor della scheda: `replacing` = esercizio da cambiare (i suoi muscoli principali
    /// sono gia' scelti sulla figura).
    init(picking replacing: CatalogExercise?, onSelect: @escaping (CatalogExercise) -> Void) {
        self.onSelect = onSelect
        pickingReplacing = replacing
        if let replacing {
            _selected = State(initialValue: WorkoutListLogic.alternativeMuscles(replacing))
            _side = State(initialValue: WorkoutListLogic.alternativeOnBack(replacing) ? .back : .front)
        }
    }

    /// Scelta dell'esercizio alternativo a `original` (con i suoi parametri); `canReplace` = sessione di un esercizio
    /// dell'elenco.
    init(alternativeFor original: CatalogExercise, originalParameters: WorkoutParameters, canReplace: Bool,
         onPick: @escaping (CatalogExercise, WorkoutParameters, MovementAxis, Bool) -> Void) {
        alternativeFor = original
        self.originalParameters = originalParameters
        self.canReplace = canReplace
        self.onPick = onPick
        _selected = State(initialValue: WorkoutListLogic.alternativeMuscles(original))
        _side = State(initialValue: WorkoutListLogic.alternativeOnBack(original) ? .back : .front)
    }

    private var tier: SubscriptionTier { subscriptions.tier }
    private var store: WorkoutListStore { WorkoutListStore.shared }
    private var list: WorkoutListStore.WorkoutList? { store.list(AppSettings.shared.currentListID) }
    private var results: [CatalogExercise] {
        // Ricerca per nome dell'esercizio, dei muscoli o della zona (pillFiltered): qui la query non si ripete.
        let pool = pillFiltered(catalog.visible(for: tier), tier: tier, bodyweight: bodyweight, kind: kind,
                                equipment: equipment, query: query)
        if let alternativeFor {
            return WorkoutListLogic.alternatives(pool, original: alternativeFor, selected: selected, query: "")
        }
        return WorkoutListLogic.browse(pool, selected: selected, query: "")
    }

    /// "Consigliati per te" (Pro, prima in Esercizi; spostato qui il 9 novembre 2026): 3 esercizi per i muscoli scelti
    /// sulla mappa o, se non ne è scelto nessuno, per i muscoli dell'elenco (tutti se l'elenco è vuoto).
    /// Esclusi gli esercizi già nell'elenco; rispetta i filtri attrezzi a disposizione e corpo libero.
    private var recommendations: [Recommendation] {
        // Nascosto per il momento (HiddenForNow): cosi' i consigli non si calcolano nemmeno
        guard HiddenForNow.recommendedExercises, alternativeFor == nil, onSelect == nil,
              FeatureGate.isAvailable(.fixedCoaching, for: tier) else { return [] }
        let inList = Set(list?.exerciseIDs ?? [])
        let targets = selected.isEmpty
            ? Set((list?.exerciseIDs ?? []).compactMap { catalog.exercise(id: $0) }.flatMap(\.primary))
            : selected
        let pool = CatalogFilter.bodyweightOnly(equipmentFiltered(catalog.visible(for: tier), tier: tier), on: bodyweight)
            .filter { !inList.contains($0.id) }
        return ExerciseRecommender.recommend(from: pool, targets: targets,
                                             history: CoachingService.historyEntries(from: sessions, catalog: catalog.all),
                                             limit: 3)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if onSelect != nil {
                    // Scelta per l'editor della scheda: "Aggiungi esercizio" o "Cambia esercizio".
                    ScreenHeader(symbol: pickingReplacing == nil ? "plus.circle.fill" : "arrow.left.arrow.right.circle.fill",
                                 title: pickingReplacing == nil ? "plans.picker.add" : "plans.picker.change",
                                 subtitle: "plans.review.title")
                    if let pickingReplacing {
                        Text("plans.picker.replacing \(pickingReplacing.name)").appType(.caption).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else if let alternativeFor {
                    ScreenHeader(symbol: "arrow.left.arrow.right.circle.fill", title: "alternative.title",
                                 subtitle: "alternative.subtitle \(alternativeFor.name)")
                    Text("alternative.note").appType(.caption).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ScreenHeader(symbol: "plus.circle.fill", title: "workout.addTitle",
                                 subtitle: LocalizedStringKey(list?.name ?? String(localized: "workout.todayList")))
                }
                browser
            }
            .padding(20)
        }
        .appScreen()
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $editTarget) { t in
            if let alternativeFor, let onPick {
                // Esercizio alternativo: parametri da quelli dell'originale, poi "Solo per questa sessione" o definitivo
                ItemEditorView(exercise: t.exercise, alternative: AlternativeEdit(
                    original: alternativeFor, parameters: originalParameters, canReplace: canReplace,
                    onDone: { p, axis, permanent in onPick(t.exercise, p, axis, permanent) }))
            } else {
                ItemEditorView(exercise: t.exercise, listID: t.listID, item: t.item)
            }
        }
    }

    // MARK: - Scelta degli esercizi

    @ViewBuilder
    private var browser: some View {
        VStack(spacing: 14) {
            // Primo filtro: ricerca per nome (anche per "Fai esercizio alternativo")
            ExerciseSearchField(query: $query)
            Picker("", selection: $side) {
                ForEach(BodySide.allCases) { Text($0.titleKey).tag($0) }
            }
            .pickerStyle(.segmented)
            BodyMapView(side: side, selected: $selected).frame(height: 300)
            // Muscoli scelti (anche quelli dell'altro lato) con la X per toglierne uno
            SelectedMuscleChips(selected: $selected)
            // Zone del corpo (30 novembre 2026): un tocco sceglie tutti i muscoli della zona sulla figura.
            RegionChips(selected: $selected)
            // Attrezzi a disposizione sotto la figura, dentro i filtri (9 novembre 2026).
            if AppFlags.homeEquipment { HomeEquipmentSection(tier: tier) }
            KindChips(kind: $kind)
            BodyweightChip(on: $bodyweight)
            EquipmentChips(tier: tier, selected: $equipment)
            EquipmentFilterChip(tier: tier)
            Text(LocalizedStringKey(selected.isEmpty ? "workout.allExercises" : "workout.filtered"))
                .appType(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            if !selected.isEmpty {
                Button("ex.clear") { selected.removeAll() }.appType(.caption)
            }
        }
        .glassCard()
        .onChange(of: selected) { _, _ in shown = CatalogFilter.pageSize }
        .onChange(of: query) { _, _ in shown = CatalogFilter.pageSize }
        .onChange(of: kind) { _, _ in shown = CatalogFilter.pageSize }
        .onChange(of: bodyweight) { _, _ in shown = CatalogFilter.pageSize }
        .onChange(of: equipment) { _, _ in shown = CatalogFilter.pageSize }
        .onChange(of: AppSettings.shared.equipmentFilter) { _, _ in shown = CatalogFilter.pageSize }
        .onChange(of: AppSettings.shared.ownedEquipment) { _, _ in shown = CatalogFilter.pageSize }

        // Sotto i filtri e la ricerca, sopra i risultati (non in "Fai esercizio alternativo": lì recommendations è vuoto)
        recommendedBox

        let items = results
        if selected.count >= 2 && items.contains(where: { WorkoutListLogic.coversAll($0, selected: selected) }) {
            Label("workout.highlightNote", systemImage: "star.fill")
                .appType(.caption).foregroundStyle(Theme.highlight).frame(maxWidth: .infinity, alignment: .leading)
        }
        if !FeatureGate.isAvailable(.catalogFull, for: tier) {
            Label("ex.freeLimit", systemImage: "lock.fill")
                .appType(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        }
        if items.isEmpty {
            Text("ex.none").foregroundStyle(.secondary).glassCard(padding: 16)
        }
        ForEach(items.prefix(shown)) { ex in
            Button {
                // Scelta per la scheda: l'esercizio passa all'editor della scheda.
                if let onSelect { onSelect(ex); return }
                // Anche per l'esercizio alternativo si apre prima l'editor dei parametri
                editTarget = EditTarget(exercise: ex, listID: nil, item: nil)
            } label: {
                BrowseRow(exercise: ex, full: WorkoutListLogic.coversAll(ex, selected: selected),
                          inList: onPick == nil && onSelect == nil && (list?.exerciseIDs.contains(ex.id) ?? false),
                          symbol: onPick == nil && pickingReplacing == nil ? "plus.circle.fill" : "arrow.left.arrow.right.circle.fill")
            }
            .buttonStyle(.plain)
        }
        ShowMoreButton(remaining: items.count - shown) { shown += CatalogFilter.pageSize }
    }

    /// Riquadro "Consigliati per te": chiuso all'inizio, il tocco sull'intestazione lo apre e lo richiude.
    /// Toccando un consiglio si apre l'editor per aggiungerlo all'elenco (come un risultato). Senza consigli non si vede.
    @ViewBuilder
    private var recommendedBox: some View {
        let recs = recommendations
        if !recs.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Button {
                    withAnimation(.snappy) { recommendedOpen.toggle() }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "sparkles").foregroundStyle(Theme.accent)
                        Text("ex.recommended").appType(.cardTitle).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                        Image(systemName: recommendedOpen ? "chevron.up" : "chevron.down")
                            .appFont(.footnote, weight: .semibold).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if recommendedOpen {
                    ForEach(recs, id: \.exercise.id) { rec in
                        Button { editTarget = EditTarget(exercise: rec.exercise, listID: nil, item: nil) } label: {
                            HStack(alignment: .center, spacing: 12) {
                                RecommendationThumbnail(exercise: rec.exercise)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: rec.exercise.name).appType(.secondary, weight: .bold)
                                    Text(LocalizedStringKey(rec.reasonKey)).appType(.caption).foregroundStyle(Theme.accentSoft)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Image(systemName: "plus.circle.fill").appFont(.title3).foregroundStyle(Theme.accent)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard()
        }
    }
}

/// Miniatura di un consiglio: foto della posizione iniziale (come nella spiegazione dell'esercizio), alta 72 pt in 4:3;
/// senza foto, i muscoli sulla figura. Prima era nei "Consigliati per te" della scheda Esercizi.
private struct RecommendationThumbnail: View {
    let exercise: CatalogExercise

    var body: some View {
        if let link = exercise.images.first {
            Color.primary.opacity(0.1)
                .aspectRatio(4 / 3, contentMode: .fit)
                .overlay {
                    AsyncImage(url: URL(string: link)) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else {
                            Image(systemName: "dumbbell.fill").appFont(.title2).foregroundStyle(.secondary)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .frame(height: 72)
        } else {
            MuscleThumbnail(exercise: exercise, height: 72)
        }
    }
}

/// Esercizio da aprire nell'editor: nuovo (item nil) o da modificare.
struct EditTarget: Hashable, Identifiable {
    let id = UUID()
    let exercise: CatalogExercise
    let listID: UUID?
    let item: WorkoutItem?

    static func == (a: EditTarget, b: EditTarget) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// Esercizio da aggiungere. `full` = allena tutti i muscoli scelti (in evidenza, ambra tenue);
/// `inList` = già nell'elenco attuale (spunta e sfondo con l'accento del tema).
private struct BrowseRow: View {
    let exercise: CatalogExercise
    let full: Bool
    let inList: Bool
    /// Icona a destra: "+" per aggiungere, frecce per l'esercizio alternativo.
    var symbol = "plus.circle.fill"

    var body: some View {
        HStack(spacing: 10) {
            MuscleThumbnail(exercise: exercise, height: 46)   // muscoli coinvolti in miniatura
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: exercise.name).appType(.secondary, weight: .semibold)
                if full {
                    Label("workout.allMuscles", systemImage: "star.fill")
                        .appType(.caption, weight: .semibold).foregroundStyle(Theme.highlight)
                }
            }
            Spacer()
            if inList {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                    .accessibilityLabel(Text("workout.inList"))
            }
            Image(systemName: symbol).appFont(.title2).foregroundStyle(Theme.accentSoft)
        }
        // Già in elenco: spunta e sfondo tinto con l'accento del tema scelto (ha la precedenza sull'ambra di `full`).
        .tintedCard(inList ? Theme.accent : (full ? Theme.highlight : nil), padding: 10)
    }
}

/// Scelta dell'elenco attuale tra quelli salvati, o creazione di uno nuovo (Pro).
private struct ListPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(ConsentStore.grantedAtKey) private var consentAt = 0.0
    @State private var newName = ""
    private var store: WorkoutListStore { WorkoutListStore.shared }

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 14) {
                    Text("workout.changeList").appType(.sectionTitle, weight: .bold, uppercase: true)
                    ForEach(store.lists) { list in
                        Button {
                            AppSettings.shared.setCurrentList(list.id)
                            dismiss()
                        } label: {
                            HStack {
                                Text(verbatim: list.name).appType(.cardTitle)
                                Spacer()
                                Text(verbatim: "\(list.items.filter(\.done).count)/\(list.items.count)").foregroundStyle(.secondary)
                            }
                            .tintedCard(list.id == AppSettings.shared.currentListID ? Theme.accent : nil, padding: 16)
                        }
                        .buttonStyle(.plain)
                    }
                    HStack {
                        TextField("lists.newName", text: $newName).textFieldStyle(.plain)
                        Button("lists.create") {
                            let name = newName.trimmingCharacters(in: .whitespaces)
                            let id = store.createList(name: name.isEmpty ? String(localized: "workout.todayList") : name)
                            AppSettings.shared.setCurrentList(id)
                            dismiss()
                        }
                        .buttonStyle(.glassProminent).appType(.button).tint(Theme.accent)
                    }
                    .glassCard(padding: 16)
                    if consentAt == 0 {
                        Text("workout.notSavedNote").appType(.caption).foregroundStyle(.secondary)
                    }
                    Button("info.cancel") { dismiss() }.buttonStyle(.glass).appType(.button)
                }
                .padding(24)
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Parametri di un esercizio dell'elenco

/// Serie, ripetizioni, pausa e peso di un esercizio, con i consigli (piano Pro: adattivi).
/// item nil = esercizio nuovo (precompilato da scheda e ultima sessione), da aggiungere all'elenco attuale
/// (o ad "Allenamento odierno" se non ce n'e' uno); altrimenti si modifica quello esistente.
/// Esercizio alternativo appena scelto: esercizio originale e suoi parametri; in fondo "Solo per questa sessione"
/// o "Sostituisci nell'elenco" al posto di Aggiungi/Salva (9 novembre 2026). `onDone(parametri, asse, definitivo)` lo
/// gestisce la sessione.
struct AlternativeEdit {
    let original: CatalogExercise
    let parameters: WorkoutParameters
    /// Solo per l'esercizio di un elenco (listID e itemID della sessione).
    let canReplace: Bool
    let onDone: (WorkoutParameters, MovementAxis, Bool) -> Void
}

/// Alternativa scelta dalla modifica di una riga dell'elenco ("Fai esercizio alternativo" dalla matita).
struct EditorAlternative {
    let picked: CatalogExercise
    let parameters: WorkoutParameters
    let movement: MovementAxis
    /// true = "Sostituisci nell'elenco".
    let permanent: Bool
    /// Parametri dell'esercizio originale (quelli dell'editor), per "Torna a …".
    let originalParameters: WorkoutParameters
}

/// Icona dell'asse del movimento (selettore nella modifica e pulsante "cambia" durante il conteggio).
extension MovementAxis {
    var symbol: String {
        switch self {
        case .upDown: return "arrow.up.arrow.down"
        case .leftRight: return "arrow.left.arrow.right"
        case .forwardBack: return "arrow.up.left.and.arrow.down.right"
        }
    }
}

struct ItemEditorView: View {
    let exercise: CatalogExercise
    let listID: UUID?
    let item: WorkoutItem?
    /// Aperto da un'altra scheda (Esercizi, schede caricate): dopo l'aggiunta si passa alla scheda Allenamento.
    var switchToWorkout = false
    /// Modalità esercizio alternativo (item = nil: la riga dell'elenco non si modifica da qui).
    var alternative: AlternativeEdit? = nil
    @State private var confirmPermanent = false
    /// "Fai esercizio alternativo" dalla modifica di una riga dell'elenco (9 novembre 2026): lo gestisce l'elenco.
    var onAlternative: ((EditorAlternative) -> Void)? = nil
    @State private var showAlternative = false
    /// Profilo (peso, sesso, età) per il peso di partenza consigliato.
    @Query private var profiles: [HealthProfileRecord]
    /// Movimento da contare (su/giù, sinistra/destra o avanti/indietro): sulla riga si salva solo se diverso dal catalogo.
    @State private var movement: MovementAxis
    @Environment(SubscriptionManager.self) private var subscriptions
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WorkoutSessionRecord.startedAt) private var sessions: [WorkoutSessionRecord]
    @Query(sort: \TrainingPlanRecord.createdAt) private var plans: [TrainingPlanRecord]
    /// Serie dell'esercizio (ripetizioni e peso di ognuna). Free: si usano tutte uguali alla prima.
    /// Righe: ogni riga = N serie uguali (le serie uguali consecutive stanno in una riga sola).
    @State private var groups: [SetGroup] = SetGroup.group(WorkoutItem.defaultParameters.targets)
    @State private var restSeconds = WorkoutItem.defaultParameters.restSeconds
    /// "Ripetizioni" o "Tempo" (19 novembre 2026): a tempo le ripetizioni di ogni serie sono secondi di tenuta.
    @State private var timed = false
    @State private var prefilled = false
    /// Revisione della scheda ogni due settimane (proposta in attesa e copia per tornare indietro).
    private var review: PlanReviewStore { PlanReviewStore.shared }

    init(exercise: CatalogExercise, listID: UUID? = nil, item: WorkoutItem? = nil, switchToWorkout: Bool = false,
         alternative: AlternativeEdit? = nil, onAlternative: ((EditorAlternative) -> Void)? = nil) {
        self.onAlternative = onAlternative
        self.exercise = exercise
        self.listID = alternative == nil ? listID : nil
        self.item = alternative == nil ? item : nil
        self.switchToWorkout = switchToWorkout
        self.alternative = alternative
        _movement = State(initialValue: alternative == nil ? MovementRules.forItem(exercise, item) : exercise.movementAxis)
    }

    private var tier: SubscriptionTier { subscriptions.tier }
    /// Serie diverse (Pro): una riga per serie. Free: serie tutte uguali.
    private var canVary: Bool { FeatureGate.isAvailable(.variedSets, for: tier) }
    private var shown: [SetTarget] {
        let list = rows
        return canVary ? list : Array(repeating: list[0], count: list.count)
    }
    private var current: WorkoutParameters { WorkoutParameters.of(shown, restSeconds: restSeconds, timed: timed) }
    /// Serie di tutte le righe, nell'ordine.
    private var rows: [SetTarget] {
        let r = SetGroup.expand(groups)
        return r.isEmpty ? WorkoutItem.defaultFor(exercise).targets : r
    }

    /// Contatore del valore di ogni serie: ripetizioni o (a tempo) secondi di tenuta a passi di 5.
    @ViewBuilder
    private func valueRow(_ value: Binding<Int>) -> some View {
        if timed {
            CounterRow(title: "counter.seconds", value: value, range: WorkoutParameters.holdRange, step: WorkoutParameters.holdStep)
        } else {
            CounterRow(title: "counter.reps", value: value, range: WorkoutParameters.repsRange)
        }
    }

    /// "Come si conta": Ripetizioni o Tempo. Cambiando modo i valori ripartono da quelli tipici (10 ripetizioni o 30 secondi).
    private var modeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("timed.mode").appType(.cardTitle)
            Picker("timed.mode", selection: Binding(get: { timed }, set: { apply(current.withTimed($0)) })) {
                Text("timed.modeReps").tag(false)
                Text("timed.modeTime").tag(true)
            }
            .pickerStyle(.segmented)
            if timed { Text("timed.modeNote").appType(.caption).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private var adaptive: AdaptiveAdvice? {
        guard FeatureGate.isAvailable(.adaptiveCoaching, for: tier) else { return nil }
        return CoachingService.adaptive(exercise: exercise, sessions: sessions, plans: plans,
                                        defaultSets: current.sets, defaultReps: current.reps)
    }

    // Serie uguali (Free): serie, ripetizioni e peso valgono per tutte le serie (una riga sola).
    private var setsBinding: Binding<Int> {
        Binding(get: { shown.count }, set: { n in groups = [SetGroup(count: max(1, n), reps: shown[0].reps, weightKg: shown[0].weightKg)] })
    }
    private var repsBinding: Binding<Int> {
        Binding(get: { shown[0].reps }, set: { r in groups = [SetGroup(count: shown.count, reps: r, weightKg: shown[0].weightKg)] })
    }
    private var weightBinding: Binding<Double> {
        Binding(get: { shown[0].weightKg }, set: { w in groups = [SetGroup(count: shown.count, reps: shown[0].reps, weightKg: w)] })
    }

    // Serie diverse: numero di serie, ripetizioni e peso della riga `i` (indice controllato: le righe si possono eliminare).
    private func countBinding(_ i: Int) -> Binding<Int> {
        Binding(get: { i < groups.count ? groups[i].count : 1 }, set: { if i < groups.count { groups[i].count = $0 } })
    }
    private func repsBinding(_ i: Int) -> Binding<Int> {
        Binding(get: { i < groups.count ? groups[i].reps : 1 }, set: { if i < groups.count { groups[i].reps = $0 } })
    }
    private func weightBinding(_ i: Int) -> Binding<Double> {
        Binding(get: { i < groups.count ? groups[i].weightKg : 0 }, set: { if i < groups.count { groups[i].weightKg = $0 } })
    }

    /// Numero della prima serie della riga `i` (1 = prima serie dell'esercizio).
    private func firstSet(of i: Int) -> Int { groups.prefix(i).reduce(1) { $0 + $1.count } }

    /// "Serie 1–3" o "Serie 4".
    private func rowTitle(_ i: Int) -> String {
        let from = firstSet(of: i), count = i < groups.count ? groups[i].count : 1
        return count > 1 ? String(localized: "sets.range \(from) \(from + count - 1)") : String(localized: "sets.number \(from)")
    }

    private var fixed: CoachingResult? {
        guard FeatureGate.isAvailable(.fixedCoaching, for: tier),
              !FeatureGate.isAvailable(.adaptiveCoaching, for: tier) else { return nil }
        return CoachingService.fixed(exercise: exercise, sessions: sessions)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                HStack(spacing: 14) {
                    Image(systemName: "dumbbell.fill").foregroundStyle(Theme.accent).frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: exercise.name).appType(.cardTitle)
                        Text(verbatim: exercise.primary.map(\.title).joined(separator: ", ")).appType(.caption).foregroundStyle(.secondary)
                        // Esercizio alternativo: quello che sostituisce
                        if let alternative {
                            Text("alternative.instead \(alternative.original.name)").appType(.caption, weight: .semibold)
                                .foregroundStyle(Theme.accent).lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                    Spacer()
                    if !exercise.steps.isEmpty {
                        NavigationLink { ExerciseDetailView(exercise: exercise) } label: { Text("ex.how").lineLimit(1) }
                            .buttonStyle(.glass).appType(.button)
                    }
                }
                .glassCard(padding: 16)

                if !exercise.images.isEmpty { ExercisePhotosCard(exercise: exercise) }

                // A tempo niente consigli su peso e ripetizioni (i valori sono secondi di tenuta).
                if !timed { adviceSection }

                modeCard

                if canVary {
                    variedSetsCard
                } else {
                    VStack(spacing: 18) {
                        CounterRow(title: "counter.sets", value: setsBinding, range: WorkoutParameters.setsRange)
                        Divider().overlay(Color.primary.opacity(0.15))
                        valueRow(repsBinding)
                        Divider().overlay(Color.primary.opacity(0.15))
                        CounterRow(title: "counter.rest", value: $restSeconds, range: WorkoutParameters.restRange, step: 15)
                        Divider().overlay(Color.primary.opacity(0.15))
                        WeightRow(title: "setup.weight", value: weightBinding)
                        // Piano Free: le serie diverse sono del Pro.
                        LockedNote(key: "sets.locked")
                    }
                    .glassCard()
                }

                // Asse del movimento: a tempo non si conta, quindi non serve.
                if !timed { movementPicker }

                // Fai esercizio alternativo anche dalla matita (solo riga dell'elenco, non durante la scelta di un'alternativa)
                if onAlternative != nil, alternative == nil, item != nil {
                    Button { showAlternative = true } label: {
                        Label("alternative.button", systemImage: "arrow.left.arrow.right")
                            .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass).appType(.button)
                    .tint(Theme.accent)
                }

                if let alternative {
                    // Esercizio alternativo: solo per oggi oppure al posto dell'esercizio dell'elenco (con conferma)
                    Button { alternative.onDone(current.clamped(), movement, false) } label: {
                        Label("alternative.useOnce", systemImage: "play.fill")
                            .appType(.sectionTitle, weight: .bold).lineLimit(1).frame(maxWidth: .infinity).padding(.vertical, 8)
                    }
                    .buttonStyle(.glassProminent).appType(.button)
                    .tint(Theme.accent)
                    if alternative.canReplace {
                        Button { confirmPermanent = true } label: {
                            Label("alternative.makePermanent", systemImage: "checkmark")
                                .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glass).appType(.button)
                        .tint(Theme.accent)
                    }
                } else {
                    Button(action: save) {
                        Label(LocalizedStringKey(item == nil ? "workout.addItem" : "workout.saveItem"), systemImage: item == nil ? "plus" : "checkmark")
                            .appType(.sectionTitle, weight: .bold).lineLimit(1).frame(maxWidth: .infinity).padding(.vertical, 8)
                    }
                    .buttonStyle(.glassProminent).appType(.button)
                    .tint(Theme.accent)
                }
            }
            .padding(20)
        }
        .appScreen()
        .navigationTitle(Text(verbatim: exercise.name))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: prefill)
        .navigationDestination(isPresented: $showAlternative) {
            // Esercizio originale = valori attuali della modifica; si può sempre sostituire nell'elenco
            let original = current.clamped()
            AddExerciseView(alternativeFor: exercise, originalParameters: original, canReplace: true) { picked, p, axis, permanent in
                onAlternative?(EditorAlternative(picked: picked, parameters: p, movement: axis, permanent: permanent,
                                                 originalParameters: original))
            }
        }
        .alert("alternative.permanentTitle", isPresented: $confirmPermanent) {
            Button("alternative.permanentConfirm") { alternative?.onDone(current.clamped(), movement, true) }
            Button("info.cancel", role: .cancel) {}
        } message: {
            if let alternative {
                Text("alternative.permanentBody \(alternative.original.name) \(exercise.name)")
            }
        }
    }

    /// "Movimento da contare": due pillole come quelle della posizione del telefono (Su/giù, Sinistra/destra),
    /// sempre rispetto al pavimento.
    private var movementPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("movement.title").appType(.cardTitle)
            // Tre pillole affiancate (su/giù, sinistra/destra, avanti/indietro): icona sopra, testo sotto che si adatta
            HStack(spacing: 8) {
                ForEach(MovementAxis.allCases, id: \.self) { axis in
                    let on = movement == axis
                    Button { withAnimation(.snappy) { movement = axis } } label: {
                        VStack(spacing: 6) {
                            Image(systemName: axis.symbol)
                                .appFont(.title3, weight: .semibold)
                            Text(LocalizedStringKey(axis.titleKey)).appType(.secondary, weight: .bold)
                                .lineLimit(1).minimumScaleFactor(0.5)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 14)
                        .frame(maxWidth: .infinity)
                        .foregroundStyle(on ? Color.white : Color.secondary)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: 22).fill(Theme.accentGradient)
                            } else {
                                RoundedRectangle(cornerRadius: 22).fill(Color.primary.opacity(0.07))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            Text("movement.hint").appType(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
        .sensoryFeedback(.selection, trigger: movement)
    }

    /// Una riga per gruppo di serie uguali (numero di serie, ripetizioni e peso, cestino se le righe sono piu' di una).
    /// "Aggiungi serie" aggiunge una riga con una serie (stesse ripetizioni e peso dell'ultima). Al massimo 10 serie in
    /// tutto; la pausa e' unica.
    private var variedSetsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("sets.title").appType(.cardTitle)
            Text("sets.hint").appType(.caption).foregroundStyle(.secondary)
            VStack(spacing: 12) {
                ForEach(0..<groups.count, id: \.self) { i in
                    let title = rowTitle(i)
                    // Serie possibili in questa riga: quelle che ha piu' quelle che mancano a 10 in tutto.
                    let maxCount = max(1, countBinding(i).wrappedValue + WorkoutParameters.setsRange.upperBound - rows.count)
                    VStack(spacing: 10) {
                        HStack {
                            Text(verbatim: title).appType(.secondary, weight: .bold).foregroundStyle(Theme.accent)
                            Spacer()
                            if groups.count > 1 {
                                Button { withAnimation(.snappy) { _ = groups.remove(at: i) } } label: {
                                    Image(systemName: "trash").foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text("sets.removeRow \(title)"))
                            }
                        }
                        CounterRow(title: "counter.sets", value: countBinding(i), range: 1...maxCount)
                        valueRow(repsBinding(i))
                        WeightRow(title: "setup.weight", value: weightBinding(i))
                    }
                    .padding(12)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 18))
                }
            }
            .id(groups.count)      // dopo un'eliminazione le righe ripartono dai valori giusti
            if rows.count < WorkoutParameters.setsRange.upperBound {
                Button { withAnimation(.snappy) { if let last = groups.last { groups.append(SetGroup(count: 1, reps: last.reps, weightKg: last.weightKg)) } } } label: {
                    Label("sets.add", systemImage: "plus").lineLimit(1).frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass).appType(.button)
            }
            Divider().overlay(Color.primary.opacity(0.15))
            CounterRow(title: "counter.rest", value: $restSeconds, range: WorkoutParameters.restRange, step: 15)
        }
        .glassCard()
    }

    @ViewBuilder
    private var adviceSection: some View {
        // Revisione della scheda ogni due settimane (Pro): la proposta per questo esercizio va in "Consiglio per oggi".
        if adaptive != nil, let pending = review.pending(in: plans), let change = pending.change(for: exercise.id) {
            PlanReviewAdviceCard(review: pending, change: change, working: review.working, onApply: {
                if review.apply(pending, plans: plans) { apply(change.afterParameters) }
            }, onDiscard: { review.discard() })
        } else if let adaptive {
            // Esercizio mai fatto e senza peso: peso di partenza prudente dal Profilo (9 novembre 2026).
            let noData = adaptive.reasonKeys == ["coach.nodata"]
            let startWeight = noData && current.maxWeightKg == 0 ? StartingWeights.suggest(exercise, profile: healthProfile) : nil
            // Serie diverse: stessa variazione su ogni serie, mantenendo lo schema (col peso di partenza: su ogni serie).
            let proposed = startWeight.map { w in
                WorkoutParameters.of(current.targets.map { SetTarget(reps: $0.reps, weightKg: w) }, restSeconds: current.restSeconds)
            } ?? adaptive.parameters(from: current)
            // "Applica" solo se c'è un risultato e cambia qualcosa; altrimenti la card è solo informativa.
            AdviceCard(title: "advice.adaptiveTitle", reasons: startWeight != nil ? ["advice.startWeight"] : adaptive.reasonKeys,
                       parameters: proposed, before: current,
                       onApply: applyAction(proposed, if: (startWeight != nil || !noData) && proposed != current))
        } else if let fixed {
            let proposed = fixed.applied(to: current)
            AdviceCard(title: "advice.title", reasons: [fixed.reasonKey], parameters: proposed,
                       details: fixed.advice.map { $0.textKey(bodyweight: current.maxWeightKg == 0) },
                       onApply: applyAction(proposed, if: proposed != current))
        } else if FeatureGate.isAvailable(.fixedCoaching, for: tier) {
            Label("advice.noHistory", systemImage: "sparkles")
                .appType(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        } else {
            LockedNote(key: "advice.locked")
        }
        // Scheda aggiornata con "Applica": si puo' tornare alla versione precedente.
        if adaptive != nil, let b = review.backup(in: plans), b.exerciseIDs.contains(exercise.id) {
            PlanReviewUndoCard(appliedAt: b.appliedAt) {
                // Valori di prima di questo esercizio dell'elenco (se c'era), poi si ripristina tutto.
                let old = item.flatMap { i in listID.flatMap { b.listItems[$0] }?.first { $0.id == i.id } }
                review.restore(plans: plans)
                if let old { apply(old.parameters) }
            }
        }
    }

    /// Profilo salvato (con il consenso), per il peso di partenza.
    private var healthProfile: HealthProfile? {
        profiles.first.map { HealthProfile(sex: $0.sex, age: $0.age, heightCm: $0.heightCm, weightKg: $0.weightKg,
                                           goal: $0.goal, goalChosen: $0.goalChosen) }
    }

    /// Azione del pulsante "Applica" (nil = nessun pulsante).
    private func applyAction(_ p: WorkoutParameters, if useful: Bool) -> (() -> Void)? {
        useful ? { apply(p) } : nil
    }

    private func apply(_ p: WorkoutParameters) {
        withAnimation(.snappy) {
            groups = SetGroup.group(p.targets); restSeconds = p.restSeconds; timed = p.timed
        }
    }

    /// Valori iniziali: quelli dell'esercizio da modificare; per uno nuovo, dalla scheda e dall'ultima sessione
    /// (anche con le serie diverse).
    private func prefill() {
        guard !prefilled else { return }
        prefilled = true
        // Esercizio alternativo: stesse serie, ripetizioni e pausa dell'originale (senza peso se a corpo libero);
        // niente valori dalla scheda o dall'ultima sessione.
        // Alternativa: modo dell'alternativa (a tempo per plank e simili).
        if let alternative {
            let p = WorkoutListLogic.alternativeParameters(alternative.parameters, alternative: exercise)
                .withTimed(TimedRules.isTimedByDefault(exercise)).clamped()
            groups = SetGroup.group(p.targets); restSeconds = p.restSeconds; timed = p.timed
            return
        }
        if let item {
            groups = SetGroup.group(item.parameters.targets); restSeconds = item.restSeconds; timed = item.timed
            return
        }
        // Esercizio nuovo: a tempo (3 × 30 s) per plank e simili, altrimenti a ripetizioni.
        var p = WorkoutItem.defaultFor(exercise)
        if let t = CoachingService.planTarget(for: exercise, plans: plans) {
            // Voce della scheda a tempo o a ripetizioni: vale il suo modo (con i suoi valori, se ci sono).
            let base = p.withTimed(t.timed)
            p = t.perSet.isEmpty
                ? WorkoutParameters(sets: t.sets ?? base.sets, reps: t.repsMin ?? base.reps,
                                    restSeconds: t.restSeconds ?? base.restSeconds, weightKg: t.weightKg ?? base.weightKg,
                                    timed: t.timed)
                : .of(t.perSet, restSeconds: t.restSeconds ?? base.restSeconds, timed: t.timed)
        }
        // Scheda aggiornata con la revisione dopo l'ultima sessione: valgono i valori della scheda.
        if let last = sessions.last(where: { $0.exerciseID == exercise.id }),
           !PlanReviewer.prefersPlan(review.state, exerciseID: exercise.id, lastSessionAt: last.startedAt) {
            let rest = last.restSeconds > 0 ? last.restSeconds : p.restSeconds
            // Ultima sessione a tempo o a ripetizioni: si riprende il suo modo.
            let base = p.withTimed(last.timed)
            p = last.isVaried
                ? .of(last.plannedTargets, restSeconds: rest, timed: last.timed)
                : WorkoutParameters(sets: last.plannedSets > 0 ? last.plannedSets : base.sets,
                                    reps: last.plannedReps > 0 ? last.plannedReps : base.reps,
                                    restSeconds: rest, weightKg: last.weightKg, timed: last.timed)
        }
        let c = p.clamped()
        groups = SetGroup.group(c.targets); restSeconds = c.restSeconds; timed = c.timed
    }

    private func save() {
        let store = WorkoutListStore.shared
        let p = current.clamped()
        // Asse del movimento: sulla riga solo se diverso da quello del catalogo (così segue eventuali correzioni)
        let chosen = MovementRules.override(exercise, movement)
        if let item, let listID {
            var updated = item.with(p)
            updated.movement = chosen
            store.updateItem(updated, in: listID)
        } else {
            var added = WorkoutItem(exerciseID: exercise.id).with(p)
            added.movement = chosen
            store.addItem(added, to: Self.ensureCurrentList())
            AddedNotice.shared.show(exercise.name)     // avviso "aggiunto all'elenco"
        }
        dismiss()
        if switchToWorkout { AppSettings.shared.selectedTab = .workout }
    }

    /// Id dell'elenco in cui aggiungere: quello scelto, se esiste ancora; altrimenti ne crea uno nuovo
    /// ("Allenamento odierno") che diventa quello attuale.
    @MainActor
    static func ensureCurrentList() -> UUID {
        let store = WorkoutListStore.shared
        store.reload()
        if let list = store.list(AppSettings.shared.currentListID) { return list.id }
        let id = store.createList(name: String(localized: "workout.todayList"))
        AppSettings.shared.setCurrentList(id)
        return id
    }
}

extension WorkoutParameters {
    /// "3 × 10 · 60 kg · 90 s"; serie diverse: "3 serie: 12/10/8 · 40/45/50 kg · 90 s".
    var summaryText: String {
        // A tempo (19 novembre 2026): "3 × 30 s di tenuta · Corpo libero · 60 s".
        if timed {
            let holds = isVaried
                ? String(localized: "sets.count \(targets.count)") + ": " + targets.map { TimedRules.format($0.reps) }.joined(separator: "/")
                : String(localized: "timed.summary \(sets) \(TimedRules.format(reps))")
            let weights = maxWeightKg > 0 ? maxWeightKg.kgText : String(localized: "setup.bodyweight")
            return "\(holds) · \(weights) · \(restSeconds) s"
        }
        if isVaried {
            let t = targets
            let weights = t.allSatisfy { $0.weightKg <= 0 } ? String(localized: "setup.bodyweight")
                : t.map { $0.weightKg.kgText.replacingOccurrences(of: " kg", with: "") }.joined(separator: "/") + " kg"
            let reps = t.map { "\($0.reps)" }.joined(separator: "/")
            return String(localized: "sets.count \(t.count)") + ": \(reps) · \(weights) · \(restSeconds) s"
        }
        let weight = weightKg > 0 ? weightKg.kgText : String(localized: "setup.bodyweight")
        return "\(sets) × \(reps) · \(weight) · \(restSeconds) s"
    }
}

extension View {
    /// Card (vetro nel tema originale) con una tinta (verde = svolto, ambra = in evidenza); nil = card normale.
    func tintedCard(_ color: Color?, padding: CGFloat = 16) -> some View {
        self.themedCard(tint: color, padding: padding)
            .overlay {
                RoundedRectangle(cornerRadius: 28).stroke((color ?? .clear).opacity(0.6), lineWidth: 1)
            }
    }
}


// MARK: - Avviso "Aggiunto all'elenco"

/// Avviso breve mostrato ogni volta che si aggiunge un esercizio all'elenco, da qualunque scheda.
/// Lo disegna `AddedNoticeBanner` (in ContentView, sopra la barra delle schede) e sparisce da solo dopo qualche secondo.
@MainActor @Observable
final class AddedNotice {
    static let shared = AddedNotice()
    /// Nome dell'esercizio appena aggiunto; nil = nessun avviso.
    private(set) var exerciseName: String?
    /// Cresce a ogni avviso: aggiungendo due esercizi di fila il conto alla rovescia riparte.
    private var serial = 0

    func show(_ name: String) {
        serial += 1
        let mine = serial
        withAnimation(.snappy) { exerciseName = name }
        AccessibilityNotification.Announcement(String(localized: "workout.added \(name)")).post()
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.5))
            if mine == serial { withAnimation(.easeOut) { exerciseName = nil } }
        }
    }
}

/// Pillola dell'avviso, nel colore d'accento del tema scelto.
struct AddedNoticeBanner: View {
    private var notice: AddedNotice { AddedNotice.shared }

    var body: some View {
        if let name = notice.exerciseName {
            Label {
                Text("workout.added \(name)").appType(.secondary, weight: .semibold).lineLimit(1).minimumScaleFactor(0.7)
            } icon: {
                Image(systemName: "checkmark.circle.fill")
            }
            .foregroundStyle(Theme.onAccent)
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background(Theme.accent, in: Capsule())
            .shadow(color: .black.opacity(0.2), radius: 8, y: 3)
            .padding(.horizontal, 16)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .accessibilityHidden(true)     // il testo lo legge già l'annuncio di VoiceOver
        }
    }
}
