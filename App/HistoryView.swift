import SwiftUI
import SwiftData
import MyGymHelperCore

/// Storico degli allenamenti salvati sul telefono (solo con il consenso ai dati sulla salute), per giorno: toccando un
/// esercizio si vedono le serie, i record e il pulsante per eliminarlo. Uguale su Android: ui/screens/History.kt.
struct HistoryView: View {
    @Query(sort: \WorkoutSessionRecord.startedAt, order: .reverse) private var sessions: [WorkoutSessionRecord]
    @Environment(\.modelContext) private var context
    @Environment(CatalogStore.self) private var catalog
    @AppStorage(ConsentStore.grantedAtKey) private var consentAt = 0.0
    @State private var logs: [SessionLog] = []
    @State private var query = ""
    @State private var openID: String?
    @State private var toDelete: SessionLog?

    var body: some View {
        ScrollView {
            // "Pigra": con anni di allenamenti si disegnano solo le righe visibili.
            LazyVStack(spacing: 12) {
                ScreenHeader(symbol: "clock.arrow.circlepath", title: "history.title", subtitle: "history.subtitle")
                if consentAt == 0 {
                    Text("history.noConsent").appType(.body).glassCard()
                } else if sessions.isEmpty {
                    Text("history.empty").appType(.body).foregroundStyle(.secondary).glassCard()
                } else {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("history.search", text: $query).autocorrectionDisabled().submitLabel(.done)
                    }
                    .padding(14)
                    .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
                    let days = HistoryDays.of(logs, zone: .current, query: query) { name($0) }
                    if days.isEmpty && !logs.isEmpty {
                        Text("history.noResults").appType(.body).foregroundStyle(.secondary)
                    }
                    ForEach(days) { day in
                        header(day)
                        ForEach(day.sessions) { card($0) }
                    }
                }
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.immediately)
        .appScreen()
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: sessions, initial: true) { logs = sessions.map(\.log) }
        .confirmationDialog("history.deleteConfirm", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                            titleVisibility: .visible, presenting: toDelete) { s in
            Button("history.delete", role: .destructive) { delete(s) }
            Button("info.cancel", role: .cancel) { }
        }
    }

    private func name(_ s: SessionLog) -> String {
        s.exerciseID.isEmpty ? s.exerciseName : catalog.shownName(s.exerciseID, saved: s.exerciseName)
    }

    private func delete(_ s: SessionLog) {
        guard let row = sessions.first(where: { DataBackup.id($0.id) == s.id }) else { return }
        context.delete(row)
        context.saveOrWarn()
    }

    private func header(_ day: HistoryDay) -> some View {
        HStack {
            Text(day.date, format: .dateTime.weekday(.wide).day().month(.wide).year())
                .appType(.cardTitle).lineLimit(1).minimumScaleFactor(0.6)
            Spacer(minLength: 8)
            Text(verbatim: String(localized: "sets.count \(day.totals.sets)") + (day.totals.volumeKg > 0 ? " · " + day.totals.volumeKg.kgText : ""))
                .appType(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(.top, 8)
    }

    /// Serie diverse: pesi di ogni serie ("40/45/50 kg").
    private func weights(_ s: SessionLog) -> String {
        let all = s.sets.map(\.weightKg)
        if Set(all).count > 1 { return " · " + all.map { $0.kgText.replacingOccurrences(of: " kg", with: "") }.joined(separator: "/") + " kg" }
        let kg = all.first ?? s.weightKg
        return kg > 0 ? " · " + kg.kgText : ""
    }

    private func card(_ s: SessionLog) -> some View {
        let open = openID == s.id
        return VStack(alignment: .leading, spacing: 10) {
            Button { openID = open ? nil : s.id } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        let title = name(s)
                        if title.isEmpty {
                            Text(SensorPosition.fromLegacy(s.limb).titleKey).appType(.cardTitle)
                        } else {
                            Text(verbatim: title).appType(.cardTitle).multilineTextAlignment(.leading)
                        }
                        Text(verbatim: ProfileStats.date(s.startedAt).formatted(date: .omitted, time: .shortened) + weights(s))
                            .appType(.secondary).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Text("history.sets \(s.sets.count) \(s.plannedSets)").appType(.sectionTitle, weight: .bold)
                    Image(systemName: open ? "chevron.up" : "chevron.down").appFont(.footnote).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                ForEach(s.sets, id: \.number) { set in
                    HStack {
                        Text("history.setLine \(set.number)").foregroundStyle(.secondary)
                        Spacer()
                        Text(verbatim: reps(set, timed: s.timed)).foregroundStyle(set.doneReps < set.plannedReps ? .secondary : .primary)
                    }
                    .appType(.secondary)
                }
                HStack {
                    if !s.exerciseID.isEmpty {
                        NavigationLink { ExerciseProgressView(exerciseID: s.exerciseID) } label: {
                            Text("history.openProgress").lineLimit(1).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glass).appType(.button)
                    } else {
                        Spacer()
                    }
                    Button("history.delete", systemImage: "trash", role: .destructive) { toDelete = s }
                        .labelStyle(.iconOnly).buttonStyle(.borderless).tint(.red).padding(8)
                }
            }
        }
        .glassCard(padding: 16)
    }

    private func reps(_ set: SetLog, timed: Bool) -> String {
        let count = timed ? TimedRules.format(set.doneReps) + " / " + TimedRules.format(set.plannedReps) : "\(set.doneReps) / \(set.plannedReps)"
        return count + (set.weightKg > 0 ? " × " + set.weightKg.kgText : "")
    }
}
