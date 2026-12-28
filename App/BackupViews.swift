import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import MyGymHelperCore

// Impostazioni > Copia dei dati: file scelto dall'utente con il selettore di sistema (nessun invio). Formato e regole sono
// nel Core (DataBackup.swift), uguali su Android: la copia fatta su un telefono si ripristina anche sull'altro.

/// Lettura e scrittura dell'archivio nel formato della copia.
@MainActor
enum LocalBackup {
    private static var context: ModelContext { PersistenceController.container.mainContext }

    /// Tutti i dati salvati. Un errore di lettura si segnala: non deve uscirne una copia vuota.
    static func snapshot() throws -> AppData {
        guard !PersistenceController.unreadable else { throw CocoaError(.fileReadCorruptFile) }
        let profile = try context.fetch(FetchDescriptor<HealthProfileRecord>()).first
        let nutrition = try context.fetch(FetchDescriptor<NutritionPlanRecord>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])).first
        return AppData(
            sessions: try context.fetch(FetchDescriptor<WorkoutSessionRecord>(sortBy: [SortDescriptor(\.startedAt)])).map(\.log),
            lists: try context.fetch(FetchDescriptor<ExerciseListRecord>(sortBy: [SortDescriptor(\.createdAt)])).map { r in
                let items = WorkoutItem.decodeList(r.itemsData)
                return ListLog(id: DataBackup.id(r.id), name: r.name, items: items.isEmpty ? r.exerciseIDs.map { WorkoutItem(exerciseID: $0) } : items,
                               createdAt: ProfileStats.millis(r.createdAt), autoNext: r.autoNext)
            },
            trainingPlans: try context.fetch(FetchDescriptor<TrainingPlanRecord>(sortBy: [SortDescriptor(\.createdAt)])).map { r in
                PlanLog(id: DataBackup.id(r.id), name: r.name, createdAt: ProfileStats.millis(r.createdAt),
                        plan: try JSONDecoder().decode(TrainingPlan.self, from: r.data))
            },
            nutritionPlan: try nutrition.map { r in
                NutritionLog(id: DataBackup.id(r.id), createdAt: ProfileStats.millis(r.createdAt),
                             plan: try JSONDecoder().decode(ParsedNutritionPlan.self, from: r.data))
            },
            profile: profile.map { p in
                ProfileLog(sex: p.sex, age: p.age, heightCm: p.heightCm, weightKg: p.weightKg, activity: p.activity, goal: p.goal,
                           diets: p.diets, goalChosen: p.goalChosen)
            },
            lastReviewAt: PlanReviewStore.shared.state.lastCheckAt.map { ProfileStats.millis($0) },
            customPlans: try context.fetch(FetchDescriptor<CustomPlanEntity>()).flatMap { CustomPlanCodec.decodeJSON($0.data) },
            weightLog: try context.fetch(FetchDescriptor<WeightEntryRecord>(sortBy: [SortDescriptor(\.at)]))
                .map { WeightEntry(at: ProfileStats.millis($0.at), kg: $0.kg) })
    }

    /// Aggiunge quello che manca (DataBackup.merge) e restituisce quanti elementi sono stati aggiunti.
    static func restore(_ imported: AppData, importedProfile: Bool) throws -> DataBackup.Counts {
        let current = try snapshot()
        let merged = DataBackup.merge(current, imported, zone: .current, importedProfile: importedProfile)

        let sessions = Set(current.sessions.map(\.id))
        for s in merged.sessions where !sessions.contains(s.id) { insert(s) }
        let lists = Set(current.lists.map(\.id))
        for l in merged.lists where !lists.contains(l.id) {
            let r = ExerciseListRecord(name: l.name, exerciseIDs: l.items.map(\.exerciseID))
            r.id = UUID(uuidString: l.id) ?? UUID()
            r.createdAt = ProfileStats.date(l.createdAt)
            r.itemsData = WorkoutItem.encodeList(l.items)
            r.autoNext = l.autoNext
            context.insert(r)
        }
        let plans = Set(current.trainingPlans.map(\.id))
        for p in merged.trainingPlans where !plans.contains(p.id) {
            let r = TrainingPlanRecord(name: p.name, data: try JSONEncoder().encode(p.plan))
            r.id = UUID(uuidString: p.id) ?? UUID()
            r.createdAt = ProfileStats.date(p.createdAt)
            context.insert(r)
        }
        if current.nutritionPlan == nil, let n = merged.nutritionPlan {
            let r = NutritionPlanRecord(data: try JSONEncoder().encode(n.plan))
            r.id = UUID(uuidString: n.id) ?? UUID()
            r.createdAt = ProfileStats.date(n.createdAt)
            context.insert(r)
        }
        let custom = Set(current.customPlans.map(\.id))
        for c in merged.customPlans where !custom.contains(c.id) {
            context.insert(CustomPlanEntity(id: c.id, createdAt: c.createdAt, data: CustomPlanCodec.encodeJSON([c])))
        }
        if let p = merged.profile, p != current.profile {
            let r: HealthProfileRecord
            if let old = try context.fetch(FetchDescriptor<HealthProfileRecord>()).first { r = old } else {
                r = HealthProfileRecord()
                context.insert(r)
            }
            r.sex = p.sex; r.age = p.age; r.heightCm = p.heightCm; r.weightKg = p.weightKg
            r.activity = p.activity; r.goal = p.goal; r.diets = p.diets; r.goalChosen = p.goalChosen
        }
        ProfileData.replaceWeightLog(with: merged.weightLog)
        if let t = merged.lastReviewAt { PlanReviewStore.shared.restoreLastCheck(ProfileStats.date(t)) }
        context.saveOrWarn()
        WorkoutListStore.shared.reload()
        CustomPlanStore.shared.reload()
        return DataBackup.counts(merged) - DataBackup.counts(current)
    }

    private static func insert(_ s: SessionLog) {
        let r = WorkoutSessionRecord(startedAt: ProfileStats.date(s.startedAt), endedAt: s.endedAt.map { ProfileStats.date($0) }, limb: s.limb,
                                     plannedSets: s.plannedSets, plannedReps: s.plannedReps, restSeconds: s.restSeconds,
                                     exerciseID: s.exerciseID, exerciseName: s.exerciseName, weightKg: s.weightKg, timed: s.timed)
        r.id = UUID(uuidString: s.id) ?? UUID()
        context.insert(r)
        for l in s.sets {
            r.sets.append(SetLogRecord(number: l.number, plannedReps: l.plannedReps, doneReps: l.doneReps, stoppedEarly: l.stoppedEarly,
                                       durationSeconds: l.durationSeconds, averagePeak: l.averagePeak, lowConfidence: l.lowConfidence,
                                       weightKg: l.weightKg))
        }
    }
}

/// File della copia per il selettore di sistema.
struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

private struct PendingRestore: Identifiable {
    let id = UUID()
    let content: DataBackup.Content
    let current: AppData
}

/// Solo i tipi presenti, uno per riga: "Esercizi svolti: 42".
private func countsText(_ c: DataBackup.Counts) -> String {
    var lines: [String] = []
    if c.exercises > 0 { lines.append(String(localized: "backup.count.exercises \(c.exercises)")) }
    if c.lists > 0 { lines.append(String(localized: "backup.count.lists \(c.lists)")) }
    if c.plans > 0 { lines.append(String(localized: "backup.count.plans \(c.plans)")) }
    if c.weights > 0 { lines.append(String(localized: "backup.count.weights \(c.weights)")) }
    return lines.joined(separator: "\n")
}

/// Impostazioni: "Salva copia" e "Ripristina" (solo con il consenso ai dati sulla salute).
struct BackupCard: View {
    @State private var document: BackupDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var busy = false
    @State private var message: String?
    @State private var pending: PendingRestore?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("backup.title").appType(.cardTitle)
            Text("backup.note").appType(.caption).foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Button(action: save) { Text("backup.save").lineLimit(1).frame(maxWidth: .infinity) }
                    .fileExporter(isPresented: $exporting, document: document, contentType: .json,
                                  defaultFilename: DataBackup.fileName(now: ProfileStats.millis(Date()), zone: .current)) { result in
                        document = nil
                        switch result {
                        case .success: message = String(localized: "backup.saved")
                        case .failure: message = String(localized: "backup.saveFailed")
                        }
                    }
                // Alcuni servizi di archiviazione non riconoscono il tipo JSON: si accetta tutto, poi si controlla il contenuto.
                Button { importing = true } label: { Text("backup.restore").lineLimit(1).frame(maxWidth: .infinity) }
                    .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .data]) { result in
                        switch result {
                        case .success(let url): open(url)
                        case .failure: message = String(localized: "backup.readFailed")
                        }
                    }
            }
            .buttonStyle(.glass).appType(.button).disabled(busy)
            if let message { Text(verbatim: message).appType(.body) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
        .sheet(item: $pending) { p in
            RestoreSheet(pending: p) { message = $0; pending = nil }
        }
    }

    private func save() {
        message = nil
        do {
            document = BackupDocument(data: try DataBackup.encode(LocalBackup.snapshot(), now: ProfileStats.millis(Date())))
            exporting = true
        } catch { message = String(localized: PersistenceController.unreadable ? "trouble.unreadable" : "backup.saveFailed") }
    }

    private func open(_ url: URL) {
        busy = true
        message = nil
        Task {
            defer { busy = false }
            let now = ProfileStats.millis(Date())
            // Lettura fuori dal thread principale: il file puo' arrivare da iCloud o da un altro servizio.
            let result = await Task.detached { () -> Result<DataBackup.Content, DataBackup.Problem>? in
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > DataBackup.maxBytes { return .failure(.notABackup) }
                guard let data = try? Data(contentsOf: url) else { return nil }
                return DataBackup.decode(data, now: now)
            }.value
            switch result {
            case .success(let content):
                if let current = try? LocalBackup.snapshot() { pending = PendingRestore(content: content, current: current) }
                else { message = String(localized: "trouble.unreadable") }
            case .failure(.notABackup): message = String(localized: "backup.notABackup")
            case .failure(.tooNew): message = String(localized: "backup.tooNew")
            case nil: message = String(localized: "backup.readFailed")
            }
        }
    }
}

/// Conferma del ripristino: cosa c'e' nella copia e, se i profili sono diversi, quale tenere.
private struct RestoreSheet: View {
    let pending: PendingRestore
    let onDone: (String) -> Void
    @State private var importedProfile = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let imported = pending.content.data
        let date = pending.content.exportedAt.map { ProfileStats.date($0).formatted(date: .abbreviated, time: .omitted) }
            ?? String(localized: "backup.unknownDate")
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("backup.confirmTitle").appType(.sectionTitle, weight: .bold)
                    Text(verbatim: String(localized: "backup.confirmFrom \(date)") + "\n" + countsText(DataBackup.counts(imported)))
                    if pending.content.discarded > 0 {
                        Text("backup.discarded \(pending.content.discarded)").foregroundStyle(.orange)
                    }
                    Text("backup.confirmBody")
                    if DataBackup.profilesDiffer(pending.current, imported) {
                        Text("backup.whichProfile")
                        Picker("backup.whichProfile", selection: $importedProfile) {
                            Text("backup.profileHere").tag(false)
                            Text("backup.profileCopy").tag(true)
                        }
                        .pickerStyle(.segmented)
                        if let p = importedProfile ? imported.profile : pending.current.profile {
                            let kg = p.weightKg.formatted(.number.precision(.fractionLength(0...1)))
                            Text(verbatim: NSLocalizedString(p.sex == "female" ? "profile.female" : "profile.male", comment: "") + " · "
                                 + String(localized: "profile.data.summary \(Int(p.heightCm.rounded())) \(kg) \(p.age)"))
                                .appType(.secondary).foregroundStyle(.secondary)
                        }
                    }
                    Text("backup.notIncluded").appType(.caption).foregroundStyle(.secondary)
                    Button(action: restore) { Text("backup.restore").frame(maxWidth: .infinity).padding(.vertical, 6) }
                        .buttonStyle(.glassProminent).appType(.button).tint(Theme.accent)
                }
                .appType(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .appScreen()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("info.cancel") { dismiss() } } }
        }
    }

    private func restore() {
        guard let added = try? LocalBackup.restore(pending.content.data, importedProfile: importedProfile) else {
            onDone(String(localized: "backup.readFailed"))
            return
        }
        if added.total > 0 {
            onDone(String(localized: "backup.restored") + "\n" + countsText(added))
        } else {
            onDone(importedProfile ? String(localized: "backup.profileRestored") : String(localized: "backup.nothingNew"))
        }
    }
}
