import SwiftUI
import SwiftData
import MyGymHelperCore

// Record personali, costanza e andamento di un esercizio. Le regole sono nel Core (Records.swift); uguale su Android:
// ui/screens/Records.kt. Record e costanza sono per tutti; il grafico dell'andamento e' del Pro (Feature.profileStats).

extension WorkoutSessionRecord {
    /// Sessione nel formato del Core.
    var log: SessionLog {
        SessionLog(id: DataBackup.id(id), startedAt: ProfileStats.millis(startedAt), endedAt: endedAt.map { ProfileStats.millis($0) },
                   limb: limb, plannedSets: plannedSets, plannedReps: plannedReps, restSeconds: restSeconds, exerciseID: exerciseID,
                   exerciseName: exerciseName, weightKg: weightKg,
                   sets: sets.sorted { $0.number < $1.number }.map {
                       SetLog(number: $0.number, plannedReps: $0.plannedReps, doneReps: $0.doneReps, stoppedEarly: $0.stoppedEarly,
                              durationSeconds: $0.durationSeconds, averagePeak: $0.averagePeak, lowConfidence: $0.lowConfidence,
                              weightKg: $0.setWeightKg)
                   }, timed: timed)
    }
}

extension CatalogStore {
    /// Nome attuale dell'esercizio (nella lingua del telefono) o, se non e' piu' nel catalogo, quello salvato.
    func shownName(_ id: String, saved: String) -> String {
        if let name = exercise(id: id)?.name { return name }
        return saved.isEmpty ? id : saved
    }
}

private func dateText(_ at: Int64) -> String {
    ProfileStats.date(at).formatted(date: .abbreviated, time: .omitted)
}

private func valueText(_ kind: RecordKind, _ value: Double) -> String {
    switch kind {
    case .weight: return value.kgText
    case .oneRepMax: return ((value * 2).rounded() / 2).kgText       // e' una stima: basta il mezzo chilo
    case .reps: return String(localized: "records.reps \(Int(value.rounded()))")
    case .hold: return TimedRules.format(Int(value.rounded()))
    }
}

/// Record con le ripetizioni della serie, se servono a capirlo ("60 kg × 12").
private func recordText(_ r: PersonalRecord) -> String {
    valueText(r.kind, r.value) + (r.kind == .weight && r.reps > 0 ? " × \(r.reps)" : "")
}

/// Riepilogo di fine esercizio: record appena battuti.
struct NewRecordsCard: View {
    let records: [NewRecord]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("records.new", systemImage: "trophy.fill").appType(.cardTitle).foregroundStyle(Theme.accent)
            ForEach(records, id: \.record.kind) { r in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(LocalizedStringKey(r.record.kind.titleKey)).appType(.body)
                        Text("records.before \(recordText(r.previous))").appType(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Text(verbatim: recordText(r.record)).appType(.stat, weight: .bold).foregroundStyle(Theme.accentSoft)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard(tint: Theme.accent, padding: 20)
    }
}

/// Scheda Profilo: settimane di fila con almeno un allenamento e pulsante dei record.
struct StreakCard: View {
    let sessions: [WorkoutSessionRecord]

    var body: some View {
        let streak = TrainingStreak.of(sessions.map(\.log), now: ProfileStats.millis(Date()), zone: .current)
        VStack(alignment: .leading, spacing: 12) {
            Text("streak.title").appType(.cardTitle).lineLimit(1).minimumScaleFactor(0.7)
            HStack(spacing: 8) {
                StatTile(title: "streak.current", value: "\(streak.current)")
                StatTile(title: "streak.best", value: "\(streak.best)")
                StatTile(title: "streak.week", value: "\(streak.daysThisWeek)")
            }
            NavigationLink { RecordsView() } label: {
                Label("records.title", systemImage: "trophy.fill").lineLimit(1).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass).appType(.button)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }
}

struct RecordsView: View {
    @Query(sort: \WorkoutSessionRecord.startedAt) private var sessions: [WorkoutSessionRecord]
    @Environment(CatalogStore.self) private var catalog
    @State private var summaries: [ExerciseSummary] = []

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                ScreenHeader(symbol: "trophy.fill", title: "records.title", subtitle: "records.subtitle")
                if summaries.isEmpty {
                    Text("records.empty").appType(.body).foregroundStyle(.secondary).glassCard()
                }
                ForEach(summaries) { s in
                    NavigationLink { ExerciseProgressView(exerciseID: s.exerciseID) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: catalog.shownName(s.exerciseID, saved: s.name)).appType(.cardTitle)
                                ForEach(s.records, id: \.kind) { r in
                                    Text(verbatim: NSLocalizedString(r.kind.titleKey, comment: "") + ": " + recordText(r))
                                        .appType(.secondary).foregroundStyle(.secondary)
                                }
                            }
                            .multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right").appFont(.footnote).foregroundStyle(.secondary)
                        }
                        .glassCard(padding: 16)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
        }
        .appScreen()
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: sessions, initial: true) { summaries = PersonalRecords.summaries(sessions.map(\.log)) }
    }
}

struct ExerciseProgressView: View {
    let exerciseID: String
    @Query private var sessions: [WorkoutSessionRecord]
    @Environment(CatalogStore.self) private var catalog
    @Environment(SubscriptionManager.self) private var subscriptions

    init(exerciseID: String) {
        self.exerciseID = exerciseID
        _sessions = Query(filter: #Predicate<WorkoutSessionRecord> { $0.exerciseID == exerciseID }, sort: \.startedAt)
    }

    var body: some View {
        let logs = sessions.map(\.log)
        let records = PersonalRecords.of(logs)
        ScrollView {
            VStack(spacing: 16) {
                Text(verbatim: catalog.shownName(exerciseID, saved: sessions.last?.exerciseName ?? ""))
                    .appType(.screenTitle, weight: .bold).frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 12) {
                    Text("records.title").appType(.cardTitle)
                    if records.isEmpty { Text("records.empty").appType(.body).foregroundStyle(.secondary) }
                    ForEach(records, id: \.kind) { r in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(LocalizedStringKey(r.kind.titleKey)).appType(.body, weight: .semibold)
                                Text(verbatim: dateText(r.at)).appType(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            Text(verbatim: recordText(r)).appType(.stat, weight: .bold).lineLimit(1).minimumScaleFactor(0.6)
                        }
                    }
                    if records.contains(where: { $0.kind == .oneRepMax }) {
                        Text("records.estimateNote").appType(.caption).foregroundStyle(.secondary)
                    }
                    if records.contains(where: { $0.kind == .reps || $0.kind == .hold }) {
                        Text("records.targetNote").appType(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard()

                if !records.isEmpty {
                    if FeatureGate.isAvailable(.profileStats, for: subscriptions.tier) {
                        ForEach(records, id: \.kind) { r in
                            ProgressCard(kind: r.kind, points: PersonalRecords.progress(logs, exerciseID: exerciseID, kind: r.kind))
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("records.progress").appType(.cardTitle)
                            LockedNote(key: "records.progressLocked")
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard()
                    }
                }
            }
            .padding(20)
        }
        .appScreen()
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Andamento di una misura: un punto per allenamento, distanziati secondo la data. Toccando si legge il punto piu' vicino.
private struct ProgressCard: View {
    let kind: RecordKind
    let points: [ProgressPoint]
    @State private var selected: Int?
    private let edge: CGFloat = 10

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LocalizedStringKey(kind.titleKey)).appType(.body, weight: .bold)
            if points.count >= 2, let first = points.first, let last = points.last {
                let index = selected.flatMap { points.indices.contains($0) ? $0 : nil }
                let shown = points[index ?? points.count - 1]
                Text(verbatim: dateText(shown.at) + ": " + valueText(kind, shown.value)).appType(.secondary).foregroundStyle(.secondary)
                chart(index).frame(height: 150)
                    .accessibilityElement()
                    .accessibilityLabel(Text("records.chart \(NSLocalizedString(kind.titleKey, comment: "")) \(valueText(kind, first.value)) \(valueText(kind, last.value))"))
                HStack {
                    Text(verbatim: dateText(first.at))
                    Spacer()
                    Text(verbatim: dateText(last.at))
                }
                .appType(.caption).foregroundStyle(.secondary)
            } else {
                Text("records.needTwo").appType(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
        .onChange(of: points) { selected = nil }
    }

    /// Posizione orizzontale tra 0 (primo allenamento) e 1 (ultimo).
    private func fraction(_ p: ProgressPoint) -> CGFloat {
        guard let first = points.first, let last = points.last, last.at > first.at else { return 0 }
        return CGFloat(Double(p.at - first.at) / Double(last.at - first.at))
    }

    private func position(_ p: ProgressPoint, in size: CGSize) -> CGPoint {
        let lo = points.map(\.value).min() ?? 0, hi = points.map(\.value).max() ?? 0
        let pad = max((hi - lo) * 0.15, 0.5)
        return CGPoint(x: edge + fraction(p) * (size.width - 2 * edge),
                       y: size.height * CGFloat(1 - (p.value - lo + pad) / (hi - lo + 2 * pad)))
    }

    private func chart(_ selectedIndex: Int?) -> some View {
        GeometryReader { geo in
            Canvas { ctx, size in
                ctx.fill(Path(CGRect(x: 0, y: size.height - 1, width: size.width, height: 1)), with: .color(Color.primary.opacity(0.12)))
                let positions = points.map { position($0, in: size) }
                var line = Path()
                line.addLines(positions)
                ctx.stroke(line, with: .color(Theme.accent), lineWidth: 2)
                for (i, c) in positions.enumerated() {
                    // Con molti allenamenti i punti si toccherebbero: resta la linea, con il punto scelto.
                    if points.count > 40 && i != selectedIndex { continue }
                    let r: CGFloat = i == selectedIndex ? 6 : 4
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - r - 2, y: c.y - r - 2, width: 2 * (r + 2), height: 2 * (r + 2))), with: .color(Theme.bgTop))
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(Theme.accent))
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { p in
                let x = (p.x - edge) / max(geo.size.width - 2 * edge, 1)
                selected = points.indices.min { abs(fraction(points[$0]) - x) < abs(fraction(points[$1]) - x) }
            }
        }
    }
}
