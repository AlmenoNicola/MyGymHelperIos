import SwiftUI
import SwiftData
import MyGymHelperCore

/// Catalogo: mappa del corpo (fronte/retro) e blocchi per scegliere i muscoli ed elenco esercizi
/// (i "Consigliati per te" sono in Allenamento > Aggiungi esercizio; le schede in Allenamento e in Elenchi).
/// Piano Free: un esercizio per tipologia.
/// Scelte della schermata Esercizi (3 dicembre 2026): muscoli, lato della figura, ricerca, filtri ed esercizi mostrati
/// restano aprendo un esercizio, guardando il tutorial e tornando indietro, finche' l'app e' aperta. Chiudendo l'app si
/// riparte da zero. Come ExercisesUiState su Android.
@Observable
@MainActor
final class ExercisesUIState {
    static let shared = ExercisesUIState()
    var side: BodySide = .front
    var selected: Set<MuscleGroup> = []
    var query = ""
    var kind: ExerciseKind?
    /// Filtro "Corpo libero": solo esercizi senza attrezzi.
    var bodyweight = false
    /// Pillole "Attrezzo" scelte (piano Pro, 30 novembre 2026).
    var equipment: Set<String> = []
    /// Quasi 900 esercizi: se ne mostrano 40 alla volta (si riparte da 40 cambiando i filtri).
    var shown = CatalogFilter.pageSize
}

struct ExercisesView: View {
    @Environment(CatalogStore.self) private var catalog
    @Environment(SubscriptionManager.self) private var subscriptions
    @Environment(AccountService.self) private var account
    @Bindable private var ui = ExercisesUIState.shared

    private var tier: SubscriptionTier { subscriptions.tier }
    private var pool: [CatalogExercise] { catalog.visible(for: tier) }

    private var filtered: [CatalogExercise] {
        pillFiltered(pool, tier: tier, bodyweight: ui.bodyweight, kind: ui.kind, equipment: ui.equipment, query: ui.query)
            .filter { ex in ui.selected.isEmpty || !Set(ex.primary).isDisjoint(with: ui.selected) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ScreenHeader(symbol: "figure.strengthtraining.traditional", title: "ex.title", subtitle: "ex.subtitle")
                    .tutorialTarget(TutorialTarget.tabExercises)

                // 9 novembre 2026: tolta da qui la sezione "Le mie schede" (le schede restano in Allenamento e in Elenchi).

                HStack(spacing: 12) {
                    NavigationLink { ExerciseListsView() } label: {
                        Label("ex.lists", systemImage: "list.bullet.rectangle").lineLimit(1).frame(maxWidth: .infinity)
                    }
                    NavigationLink { TrainingPlansView() } label: {
                        Label("ex.plans", systemImage: "doc.text.magnifyingglass").lineLimit(1).frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.glass).appType(.button)
                .tutorialTarget(TutorialTarget.exercisesLinks)

                VStack(spacing: 14) {
                    Picker("", selection: $ui.side) {
                        ForEach(BodySide.allCases) { Text($0.titleKey).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    BodyMapView(side: ui.side, selected: $ui.selected).frame(height: 300)
                    // "Cerca esercizio o muscolo" subito sotto la figura (9 novembre 2026; prima era il primo filtro).
                    ExerciseSearchField(query: $ui.query)
                    // Muscoli scelti (anche quelli dell'altro lato) con la X per toglierne uno
                    SelectedMuscleChips(selected: $ui.selected)
                    // Zone del corpo (30 novembre 2026): un tocco sceglie tutti i muscoli della zona sulla figura.
                    RegionChips(selected: $ui.selected)
                    // Attrezzi a disposizione sotto la figura, dentro i filtri (9 novembre 2026).
                    if AppFlags.homeEquipment {
                        HomeEquipmentSection(tier: tier)
                            .tutorialTarget(TutorialTarget.exercisesEquipment)
                    }
                    KindChips(kind: $ui.kind)
                    BodyweightChip(on: $ui.bodyweight)
                    EquipmentChips(tier: tier, selected: $ui.equipment)
                    EquipmentFilterChip(tier: tier)
                    if !ui.selected.isEmpty {
                        Button("ex.clear") { ui.selected.removeAll() }.appType(.caption)
                    }
                }
                .glassCard()

                // "Consigliati per te" spostato in Allenamento > Aggiungi esercizio (9 novembre 2026).

                if !FeatureGate.isAvailable(.catalogFull, for: tier) {
                    Label("ex.freeLimit", systemImage: "lock.fill")
                        .appType(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                }

                if filtered.isEmpty {
                    Text("ex.none").foregroundStyle(.secondary).glassCard(padding: 16)
                }
                let items = filtered
                ForEach(items.prefix(ui.shown)) { ex in
                    NavigationLink { ExerciseDetailView(exercise: ex) } label: { ExerciseRow(exercise: ex) }
                        .buttonStyle(.plain)
                }
                ShowMoreButton(remaining: items.count - ui.shown) { ui.shown += CatalogFilter.pageSize }
            }
            .padding(20)
        }
        // Si riparte da una pagina solo cambiando i filtri (non tornando da un esercizio).
        .onChange(of: ui.selected) { _, _ in ui.shown = CatalogFilter.pageSize }
        .onChange(of: ui.query) { _, _ in ui.shown = CatalogFilter.pageSize }
        .onChange(of: ui.kind) { _, _ in ui.shown = CatalogFilter.pageSize }
        .onChange(of: ui.bodyweight) { _, _ in ui.shown = CatalogFilter.pageSize }
        .onChange(of: ui.equipment) { _, _ in ui.shown = CatalogFilter.pageSize }
        .onChange(of: AppSettings.shared.equipmentFilter) { _, _ in ui.shown = CatalogFilter.pageSize }
        .onChange(of: AppSettings.shared.ownedEquipment) { _, _ in ui.shown = CatalogFilter.pageSize }
        .tutorialScrollFollow()
        .appScreen()
        .toolbar(.hidden, for: .navigationBar)
        .task {
            let account = self.account
            await catalog.refreshRemote(fallbackBase: account.functionsURL, authToken: { await account.bearerToken() })
        }
    }
}

struct ExerciseRow: View {
    let exercise: CatalogExercise

    var body: some View {
        HStack(spacing: 12) {
            MuscleThumbnail(exercise: exercise)         // muscoli coinvolti in miniatura
            // Solo il nome: i muscoli coinvolti si vedono nella miniatura.
            Text(verbatim: exercise.name).appType(.cardTitle)
            Spacer()
            Image(systemName: "chevron.right").appFont(.footnote).foregroundStyle(.secondary)
        }
        .glassCard(padding: 16)
    }
}

struct ExerciseDetailView: View {
    let exercise: CatalogExercise
    @Environment(SubscriptionManager.self) private var subscriptions
    @State private var showLists = false

    private var canSaveLists: Bool { FeatureGate.isAvailable(.savedExerciseLists, for: subscriptions.tier) }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ScreenHeader(symbol: "dumbbell.fill", title: LocalizedStringKey(exercise.name),
                             subtitle: LocalizedStringKey(exercise.primary.map(\.title).joined(separator: ", ")))

                FlowLayout(spacing: 8) {
                    chip(LocalizedStringKey(exercise.kind.titleKey))
                    chip(exercise.mechanic == .compound ? "mech.compound" : "mech.isolation")
                    if !exercise.equipment.isEmpty { Text(verbatim: equipmentTitle(exercise.equipment)).appType(.caption, weight: .bold).padding(.horizontal, 12).padding(.vertical, 6).background(Color.primary.opacity(0.1), in: Capsule()) }
                    if !exercise.level.isEmpty { Text(LocalizedStringKey("level.\(exercise.level)")).appType(.caption, weight: .bold).padding(.horizontal, 12).padding(.vertical, 6).background(Color.primary.opacity(0.1), in: Capsule()) }
                    ForEach(exercise.secondary, id: \.self) { m in
                        Text(verbatim: m.title).appType(.caption).padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if !exercise.images.isEmpty { ExercisePhotosCard(exercise: exercise) }
                ExerciseMusclesCard(exercise: exercise)

                if !exercise.steps.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("ex.how").appType(.cardTitle)
                        ForEach(Array(exercise.steps.enumerated()), id: \.offset) { i, step in
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text("\(i + 1)").appType(.cardTitle).foregroundStyle(Theme.accent).frame(width: 22)
                                Text(verbatim: step).appType(.body)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard()
                }

                NavigationLink { ItemEditorView(exercise: exercise, switchToWorkout: true) } label: {
                    Label("ex.train", systemImage: "plus.circle.fill").appType(.cardTitle).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent).appType(.button).tint(Theme.accent)

                if canSaveLists {
                    Button { showLists = true } label: {
                        Label("ex.addToList", systemImage: "text.badge.plus").lineLimit(1).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass).appType(.button)
                } else {
                    Label("ex.listsLocked", systemImage: "lock.fill").appType(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
        .appScreen()
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showLists) { AddToListSheet(exercise: exercise) }
    }

    private func chip(_ key: LocalizedStringKey) -> some View {
        Text(key).appType(.caption, weight: .bold).padding(.horizontal, 12).padding(.vertical, 6)
            .background(Theme.accent.opacity(0.35), in: Capsule())
    }
}

struct AddToListSheet: View {
    let exercise: CatalogExercise
    @Environment(\.dismiss) private var dismiss
    private var store: WorkoutListStore { WorkoutListStore.shared }
    @AppStorage(ConsentStore.grantedAtKey) private var consentAt = 0.0
    @State private var newName = ""

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 14) {
                    Text("ex.addToList").appType(.sectionTitle, weight: .bold, uppercase: true)
                    if consentAt == 0 {
                        Label("lists.needConsent", systemImage: "lock.fill").appType(.body).glassCard()
                    } else {
                        ForEach(store.lists) { list in
                            Button {
                                store.addToList(list.id, exercise: exercise)
                                dismiss()
                            } label: {
                                HStack {
                                    Text(verbatim: list.name).appType(.cardTitle)
                                    Spacer()
                                    if list.exerciseIDs.contains(exercise.id) { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent) }
                                }
                                .glassCard(padding: 16)
                            }
                            .buttonStyle(.plain)
                        }
                        HStack {
                            TextField("lists.newName", text: $newName).textFieldStyle(.plain)
                            Button("lists.create") {
                                let name = newName.trimmingCharacters(in: .whitespaces)
                                guard !name.isEmpty else { return }
                                // Esercizio nuovo: a tempo (3 × 30 s) per plank e simili, altrimenti a ripetizioni.
                                store.createList(name: name, items: [WorkoutItem.newFor(exercise)])
                                dismiss()
                            }
                            .buttonStyle(.glassProminent).appType(.button).tint(Theme.accent)
                        }
                        .glassCard(padding: 16)
                    }
                    Button("info.cancel") { dismiss() }.buttonStyle(.glass).appType(.button)
                }
                .padding(24)
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear { store.reload() }
    }
}

/// Elenchi preimpostati (uguali per tutti) ed elenchi salvati dall'utente.
struct ExerciseListsView: View {
    @Environment(CatalogStore.self) private var catalog
    @Environment(SubscriptionManager.self) private var subscriptions
    @AppStorage(ConsentStore.grantedAtKey) private var consentAt = 0.0
    @State private var showNew = false
    private var store: WorkoutListStore { WorkoutListStore.shared }
    @State private var newName = ""
    /// Testo cercato negli elenchi.
    @State private var query = ""

    private var pool: [CatalogExercise] { catalog.visible(for: subscriptions.tier) }
    private var canSave: Bool { FeatureGate.isAvailable(.savedExerciseLists, for: subscriptions.tier) }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ScreenHeader(symbol: "list.bullet.rectangle", title: "lists.title", subtitle: "lists.subtitle")
                // "Cerca": nel nome dell'elenco o negli esercizi che contiene (ListSearch nel Core)
                ExerciseSearchField(query: $query, placeholder: "lists.search")

                let searching = !query.trimmingCharacters(in: .whitespaces).isEmpty
                // Elenchi pronti per zona: con la ricerca solo quelli che corrispondono, con gli esercizi trovati
                let presets: [(BodyRegion, [CatalogExercise])] = BodyRegion.allCases.compactMap { region in
                    let items = pool.filter { ex in ex.primary.contains { $0.region == region } }
                    guard !items.isEmpty, let found = ListSearch.match(listName: region.title, exercises: items, query: query) else { return nil }
                    return (region, found)
                }
                let canShowMine = canSave && consentAt > 0
                let mine: [(WorkoutListStore.WorkoutList, [CatalogExercise])] = canShowMine ? store.lists.compactMap { list in
                    let exercises = list.exerciseIDs.compactMap { catalog.exercise(id: $0) }
                    guard let found = ListSearch.match(listName: list.name, exercises: exercises, query: query) else { return nil }
                    return (list, found)
                } : []

                if !presets.isEmpty {
                    Text("lists.presets").appType(.cardTitle).frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(presets, id: \.0) { region, items in
                    NavigationLink { ExerciseCollectionView(title: region.title, exercises: items) } label: {
                        HStack {
                            Label(region.title, systemImage: region.symbol).appType(.cardTitle)
                            Spacer()
                            Text("\(items.count)").foregroundStyle(.secondary)
                        }
                        .glassCard(padding: 16)
                    }
                    .buttonStyle(.plain)
                }

                // Durante la ricerca la sezione si vede solo con risultati; gli avvisi solo quando non si cerca
                if !searching || !mine.isEmpty {
                    Text("lists.mine").appType(.cardTitle).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                }
                if !canSave {
                    if !searching { Label("ex.listsLocked", systemImage: "lock.fill").appType(.caption).foregroundStyle(.secondary) }
                } else if consentAt == 0 {
                    if !searching { Label("lists.needConsent", systemImage: "lock.fill").appType(.caption).foregroundStyle(.secondary) }
                } else {
                    ForEach(mine, id: \.0.id) { list, found in
                        NavigationLink {
                            ExerciseCollectionView(title: list.name, exercises: found)
                        } label: {
                            HStack {
                                Text(verbatim: list.name).appType(.cardTitle)
                                Spacer()
                                Text("\(found.count)").foregroundStyle(.secondary)
                            }
                            .glassCard(padding: 16)
                        }
                        .buttonStyle(.plain)
                        .contextMenu { Button("history.delete", role: .destructive) { store.deleteList(list.id) } }
                    }
                    if !searching {
                        Button { showNew = true } label: { Label("lists.new", systemImage: "plus").lineLimit(1).frame(maxWidth: .infinity) }
                            .buttonStyle(.glass).appType(.button)
                    }
                }

                if searching && presets.isEmpty && mine.isEmpty {
                    Text("lists.none").foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(padding: 16)
                }
            }
            .padding(20)
        }
        .appScreen()
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.reload() }
        .alert("lists.new", isPresented: $showNew) {
            TextField("lists.newName", text: $newName)
            Button("lists.create") {
                let name = newName.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { store.createList(name: name) }
                newName = ""
            }
            Button("info.cancel", role: .cancel) { newName = "" }
        }
    }
}

struct ExerciseCollectionView: View {
    let title: String
    let exercises: [CatalogExercise]
    @State private var kind: ExerciseKind?
    @State private var shown = CatalogFilter.pageSize

    var body: some View {
        let items = CatalogFilter.byKind(exercises, kind: kind)
        ScrollView {
            VStack(spacing: 12) {
                if exercises.count > CatalogFilter.pageSize { KindChips(kind: $kind) }
                if items.isEmpty { Text("ex.none").foregroundStyle(.secondary).glassCard(padding: 16) }
                ForEach(items.prefix(shown)) { ex in
                    NavigationLink { ExerciseDetailView(exercise: ex) } label: { ExerciseRow(exercise: ex) }
                        .buttonStyle(.plain)
                }
                ShowMoreButton(remaining: items.count - shown) { shown += CatalogFilter.pageSize }
            }
            .padding(20)
        }
        .onChange(of: kind) { _, _ in shown = CatalogFilter.pageSize }
        .appScreen()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Immagine dei muscoli coinvolti: la figura anatomica con i muscoli principali (arancio pieno) e secondari
/// (arancio tenue). Si mostrano solo i lati (fronte, retro) dove si vede almeno un muscolo dell'esercizio.
/// Stessa scheda dell'app Android (ExerciseMusclesCard in Exercises.kt).
struct ExerciseMusclesCard: View {
    let exercise: CatalogExercise

    private var primary: Set<MuscleGroup> { Set(exercise.primary) }
    private var secondary: Set<MuscleGroup> { Set(exercise.secondary).subtracting(primary) }
    private var sides: [Bool] { figureSides(primary.union(secondary)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("ex.musclesWorked").appType(.cardTitle)
            HStack(spacing: 24) {
                ForEach(sides, id: \.self) { front in
                    VStack(spacing: 6) {
                        MuscleFigure(front: front, highlight: { m in
                            primary.contains(m) ? .primary : (secondary.contains(m) ? .secondary : .idle)
                        })
                        .frame(height: 250)
                        Text(front ? BodySide.front.titleKey : BodySide.back.titleKey).appType(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            legend(AnyShapeStyle(Theme.accentGradient), "ex.primaryMuscles", exercise.primary)
            if !secondary.isEmpty {
                legend(AnyShapeStyle(Theme.accent.opacity(0.45)), "ex.secondaryMuscles",
                       exercise.secondary.filter { secondary.contains($0) })
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
        .accessibilityElement(children: .combine)
    }

    private func legend(_ style: AnyShapeStyle, _ title: LocalizedStringKey, _ muscles: [MuscleGroup]) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle().fill(style).frame(width: 12, height: 12)
            // Titolo e due punti affiancati senza spazio (il "+" tra Text è deprecato da iOS 26)
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(title)
                Text(verbatim: ": ")
            }
            .appType(.caption, weight: .bold)
            Text(verbatim: muscles.map(\.title).joined(separator: ", ")).appType(.caption).foregroundStyle(.secondary)
        }
    }
}

/// Filtro testuale "Cerca esercizio" (in Esercizi sotto la figura dei muscoli; in Aggiungi esercizio, Esercizio
/// alternativo ed Elenchi primo dei filtri): mostra solo gli esercizi il cui nome
/// contiene il testo (maiuscole/minuscole indifferenti). La X svuota il campo.
/// Come ExerciseSearchField su Android.
struct ExerciseSearchField: View {
    @Binding var query: String
    /// Testo segnaposto (Elenchi usa "lists.search").
    var placeholder: LocalizedStringKey = "ex.search"

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(placeholder, text: $query)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("ex.searchClear"))
            }
        }
        .padding(14)
        .glassEffect(.regular, in: .capsule)
    }
}

/// Filtro per tipo di esercizio: Tutti, Forza, Pliometria, Stretching, Cardio (come KindChips su Android).
struct KindChips: View {
    @Binding var kind: ExerciseKind?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                chip("kind.all", on: kind == nil) { kind = nil }
                ForEach(ExerciseKind.allCases) { k in
                    chip(LocalizedStringKey(k.titleKey), on: kind == k) { kind = (kind == k) ? nil : k }
                }
            }
        }
    }

    private func chip(_ title: LocalizedStringKey, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .appType(.secondary, weight: .semibold)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .foregroundStyle(on ? Color.white : Color.primary)
                .background(on ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Color.primary.opacity(0.10)), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Zone del corpo (30 novembre 2026): un tocco sceglie (o toglie) tutti i muscoli della zona sulla figura.
struct RegionChips: View {
    @Binding var selected: Set<MuscleGroup>

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(BodyRegion.allCases, id: \.self) { region in
                    let all = Set(region.muscles)
                    let on = all.isSubset(of: selected)
                    FilterPill(text: region.title, on: on) {
                        if on { selected.subtract(all) } else { selected.formUnion(all) }
                    }
                }
            }
        }
    }
}

/// Pillole "Attrezzo" (piano Pro, 30 novembre 2026): scelta multipla tra gli attrezzi del catalogo (il corpo libero ha
/// la sua pillola). Nessuna scelta = tutti. Con il piano Free non compaiono.
struct EquipmentChips: View {
    let tier: SubscriptionTier
    @Binding var selected: Set<String>

    var body: some View {
        if FeatureGate.isAvailable(.equipmentPills, for: tier) {
            VStack(alignment: .leading, spacing: 6) {
                Text("ex.equipment").appType(.caption).foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(CatalogFilter.equipmentChoices, id: \.self) { raw in
                            let on = selected.contains(raw)
                            FilterPill(text: equipmentTitle(raw), on: on) {
                                if on { selected.remove(raw) } else { selected.insert(raw) }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Pillola di un filtro con testo gia' tradotto (stesso aspetto di KindChips).
struct FilterPill: View {
    let text: String
    let on: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(verbatim: text)
                .appType(.secondary, weight: .semibold).lineLimit(1)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .foregroundStyle(on ? Color.white : Color.primary)
                .background(on ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Color.primary.opacity(0.10)), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Filtri comuni delle ricerche con le pillole (Esercizi, Aggiungi esercizio, esercizio alternativo, scelta dal
/// catalogo): attrezzi a disposizione, corpo libero, tipo, attrezzo (solo Pro) e "Cerca esercizio o muscolo" (nome
/// dell'esercizio, dei muscoli principali o della zona, nella lingua del telefono). I muscoli della figura vanno a parte.
@MainActor
func pillFiltered(_ pool: [CatalogExercise], tier: SubscriptionTier, bodyweight: Bool, kind: ExerciseKind?,
                  equipment: Set<String>, query: String) -> [CatalogExercise] {
    let pills = FeatureGate.isAvailable(.equipmentPills, for: tier) ? equipment : []
    let base = CatalogFilter.byEquipment(CatalogFilter.byKind(CatalogFilter.bodyweightOnly(equipmentFiltered(pool, tier: tier),
                                                                                           on: bodyweight), kind: kind),
                                         selected: pills)
    if query.trimmingCharacters(in: .whitespaces).isEmpty { return base }
    return base.filter { CatalogFilter.matchesSearch($0, query: query, muscleName: { $0.title }, regionName: { $0.title }) }
}

/// Filtro "Corpo libero" (per tutti i piani): acceso, esclude tutti gli esercizi che usano un attrezzo.
/// Come BodyweightChip su Android.
struct BodyweightChip: View {
    @Binding var on: Bool

    var body: some View {
        Button { on.toggle() } label: {
            Text("ex.bodyweight")
                .appType(.secondary, weight: .semibold).lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .foregroundStyle(on ? Color.white : Color.primary)
                .background(on ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Color.primary.opacity(0.10)), in: Capsule())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Attrezzi a disposizione (solo piano Pro)
// Si possono spegnere con AppFlags.homeEquipment = false.

/// Esercizi filtrati per gli attrezzi a disposizione: solo se la funzione e' accesa, il filtro e' attivo e il piano e' Pro.
@MainActor
func equipmentFiltered(_ list: [CatalogExercise], tier: SubscriptionTier) -> [CatalogExercise] {
    let settings = AppSettings.shared
    return HomeEquipment.filter(list, owned: settings.ownedEquipment,
                                enabled: AppFlags.homeEquipment && settings.equipmentFilter
                                    && FeatureGate.isAvailable(.homeEquipment, for: tier))
}

/// Sezione "Attrezzi a disposizione" (prima card "Attrezzi in casa"), dentro il riquadro dei filtri sotto le pillole
/// dei muscoli scelti (Esercizi, Aggiungi esercizio ed Esercizio alternativo), senza card propria.
/// Piano Pro: mostra gli attrezzi segnati (in evidenza con il filtro "Solo attrezzi disponibili" acceso) e apre
/// l'elenco per aggiungerli o toglierli. Altri piani: invito ai piani. Come HomeEquipmentSection su Android.
struct HomeEquipmentSection: View {
    let tier: SubscriptionTier
    @State private var editing = false
    private var settings: AppSettings { AppSettings.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "house.fill").appFont(.footnote).foregroundStyle(Theme.accent)
                Text("equipment.home.title").appType(.secondary, weight: .bold).lineLimit(1).minimumScaleFactor(0.6)
            }
            if !FeatureGate.isAvailable(.homeEquipment, for: tier) {
                LockedNote(key: "equipment.home.locked")
            } else {
                let owned = HomeEquipment.choices.filter { settings.ownedEquipment.contains($0) }
                if owned.isEmpty {
                    Text("equipment.home.none").appType(.caption).foregroundStyle(.secondary)
                } else {
                    // Filtro acceso: attrezzi segnati in evidenza (accento pieno, testo onAccent); spento: accento tenue
                    let lit = settings.equipmentFilter
                    FlowLayout(spacing: 8) {
                        ForEach(owned, id: \.self) { name in
                            Text(verbatim: equipmentTitle(name)).appType(.caption, weight: .bold)
                                .foregroundStyle(lit ? Theme.onAccent : Color.primary)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(lit ? Theme.accent : Theme.accent.opacity(0.35), in: Capsule())
                        }
                    }
                }
                Button { editing = true } label: {
                    Label("equipment.home.edit", systemImage: "pencil").lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass).appType(.button)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $editing) { HomeEquipmentSheet() }
    }
}

/// Elenco di tutti gli attrezzi: un tocco aggiunge o toglie l'attrezzo da quelli a disposizione.
private struct HomeEquipmentSheet: View {
    @Environment(\.dismiss) private var dismiss
    private var settings: AppSettings { AppSettings.shared }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(HomeEquipment.choices, id: \.self) { name in
                        let on = settings.ownedEquipment.contains(name)
                        Button { settings.toggleOwnedEquipment(name) } label: {
                            HStack {
                                Text(verbatim: equipmentTitle(name)).foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: on ? "checkmark.circle.fill" : "plus.circle")
                                    .foregroundStyle(on ? Theme.accent : .secondary)
                            }
                        }
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                } footer: {
                    Text("equipment.home.bodyweightNote")
                }
            }
            .navigationTitle("equipment.home.sheetTitle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("equipment.home.done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Filtro "Solo attrezzi disponibili" accanto agli altri filtri: compare solo con il piano Pro (come EquipmentFilterChip su Android).
struct EquipmentFilterChip: View {
    let tier: SubscriptionTier
    private var settings: AppSettings { AppSettings.shared }

    var body: some View {
        if AppFlags.homeEquipment && FeatureGate.isAvailable(.homeEquipment, for: tier) {
            let on = settings.equipmentFilter
            Button { settings.setEquipmentFilter(!on) } label: {
                Label("equipment.home.filter", systemImage: "house")
                    .appType(.secondary, weight: .semibold).lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .foregroundStyle(on ? Color.white : Color.primary)
                    .background(on ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Color.primary.opacity(0.10)), in: Capsule())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(on ? .isSelected : [])
        }
    }
}

/// Pulsante "Mostra altri" sotto gli elenchi lunghi (gli esercizi si mostrano a pagine).
struct ShowMoreButton: View {
    let remaining: Int
    let action: () -> Void

    var body: some View {
        if remaining > 0 {
            Button(action: action) {
                Label("ex.showMore \(remaining)", systemImage: "chevron.down").lineLimit(1).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass).appType(.button)
        }
    }
}

/// Attrezzo tradotto (chiave equipment.<nome>); per le fonti esterne con nomi liberi si mostra il testo così com'è.
func equipmentTitle(_ raw: String) -> String {
    Bundle.main.localizedString(forKey: "equipment.\(raw)", value: raw.capitalized, table: nil)
}

/// Foto dell'esercizio (posizione iniziale e finale, dal Free Exercise DB), scaricate solo quando si apre la scheda.
/// Stessa scheda dell'app Android (ExercisePhotosCard in Exercises.kt).
struct ExercisePhotosCard: View {
    let exercise: CatalogExercise

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("ex.photos").appType(.cardTitle)
            HStack(spacing: 10) {
                ForEach(Array(exercise.images.prefix(2).enumerated()), id: \.offset) { i, link in
                    VStack(spacing: 6) {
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
                        Text(LocalizedStringKey(i == 0 ? "ex.photoStart" : "ex.photoEnd")).appType(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            Text("ex.photosCredit").appType(.caption).foregroundStyle(.secondary)   // nessun testo sotto la caption (prima 8,8 pt)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }
}
