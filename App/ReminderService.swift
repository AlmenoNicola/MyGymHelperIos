import Foundation
import Observation
import SwiftData
import SwiftUI
import UIKit
import UserNotifications
import MyGymHelperCore

/// Promemoria degli allenamenti (30 novembre 2026): una notifica nei giorni di allenamento scelti, 30 minuti, 1 ora o
/// 2 ore prima dell'orario (mai prima delle 7:00, regole in ReminderRules). Come ReminderService.kt su Android, con una
/// differenza: su iOS l'app non si risveglia all'ora della notifica, quindi si programmano in anticipo le notifiche dei
/// prossimi giorni (ReminderRules.upcoming) e si riprogrammano a ogni apertura dell'app e a fine allenamento. Quella di
/// oggi non si programma se oggi ci si e' gia' allenati (storico salvato con il consenso).
@Observable
@MainActor
final class ReminderService: NSObject {
    static let shared = ReminderService()

    /// Prefisso degli identificativi delle notifiche del promemoria (si tolgono tutte prima di riprogrammarle).
    private static let idPrefix = "workout.reminder."

    private(set) var settings: ReminderSettings
    /// Notifiche permesse dalle impostazioni del telefono (si ricontrolla con `refreshPermission`).
    private(set) var allowed = true

    private override init() {
        let d = UserDefaults.standard
        settings = ReminderSettings(enabled: d.bool(forKey: ReminderRules.keyEnabled),
                                    times: ReminderRules.decodeTimes(d.string(forKey: ReminderRules.keyTimes)),
                                    leadMinutes: ReminderRules.validLead(d.object(forKey: ReminderRules.keyLead) as? Int
                                                                         ?? ReminderRules.defaultLead))
        super.init()
    }

    /// Passo "Vuoi un promemoria?" gia' mostrato (o promemoria gia' impostato).
    var asked: Bool {
        get { UserDefaults.standard.bool(forKey: ReminderRules.keyAsked) }
        set { UserDefaults.standard.set(newValue, forKey: ReminderRules.keyAsked) }
    }

    /// Da chiamare all'avvio: la notifica toccata apre la scheda Allenamento.
    func install() {
        UNUserNotificationCenter.current().delegate = self
    }

    /// Salva le impostazioni e riprogramma le notifiche.
    func update(_ s: ReminderSettings) {
        settings = s
        let d = UserDefaults.standard
        d.set(s.enabled, forKey: ReminderRules.keyEnabled)
        d.set(ReminderRules.encodeTimes(s.times), forKey: ReminderRules.keyTimes)
        d.set(s.leadMinutes, forKey: ReminderRules.keyLead)
        if s.enabled { asked = true }
        Task { await schedule() }
    }

    /// Accensione del promemoria: se non c'e' ancora nessun giorno si propongono quelli dell'ultima scheda "Su misura"
    /// (allenamenti a settimana) alle 18:00; si chiede il permesso delle notifiche.
    func enable() {
        var s = settings
        if s.times.isEmpty {
            let perWeek = CustomPlanStore.shared.plans.max { $0.createdAt < $1.createdAt }?.input.daysPerWeek ?? 0
            s.times = Dictionary(uniqueKeysWithValues: ReminderRules.suggestedDays(perWeek: perWeek).map { ($0, ReminderRules.defaultTime) })
        }
        s.enabled = true
        Task {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
            await refreshPermission()
            update(s)
        }
    }

    func refreshPermission() async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        allowed = status == .authorized || status == .provisional || status == .ephemeral
    }

    /// Toglie le notifiche programmate del promemoria e programma quelle dei prossimi giorni.
    func schedule() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(Self.idPrefix) })
        guard settings.enabled else { return }
        await refreshPermission()
        guard allowed else { return }

        let now = Date()
        let calendar = Calendar.current
        // Gia' allenato oggi (storico salvato con il consenso): niente notifica oggi.
        let trainedToday = !ReminderRules.shouldNotify(sessionDates: todaySessionDates(), today: now, calendar: calendar)
        let listName = WorkoutListStore.shared.list(AppSettings.shared.currentListID)?.name
            .trimmingCharacters(in: .whitespaces)
        for event in ReminderRules.upcoming(settings, now: now, calendar: calendar) {
            if trainedToday && calendar.isDate(event.at, inSameDayAs: now) { continue }
            let content = UNMutableNotificationContent()
            content.title = String(localized: "reminder.notif.title")
            let time = timeText(event.workoutMinutes)
            if let listName, !listName.isEmpty {
                content.body = String(format: NSLocalizedString("reminder.notif.bodyList %@ %@", comment: ""), time, listName)
            } else {
                content.body = String(format: NSLocalizedString("reminder.notif.body %@", comment: ""), time)
            }
            content.sound = .default
            content.interruptionLevel = .active
            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: event.at)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            let id = Self.idPrefix + String(Int(event.at.timeIntervalSince1970))
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }
    }

    /// Inizio delle sessioni di oggi nello storico (vuoto senza consenso: lo storico non c'e').
    private func todaySessionDates() -> [Date] {
        guard UserDefaults.standard.double(forKey: ConsentStore.grantedAtKey) > 0 else { return [] }
        let start = Calendar.current.startOfDay(for: Date())
        let descriptor = FetchDescriptor<WorkoutSessionRecord>(predicate: #Predicate { $0.startedAt >= start })
        let rows = (try? PersistenceController.container.mainContext.fetch(descriptor)) ?? []
        return rows.map(\.startedAt)
    }
}

/// Orario nel formato del telefono (18:00 o 6:00 PM) dai minuti dalla mezzanotte.
func timeText(_ minutes: Int) -> String {
    let date = Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
    return date.formatted(date: .omitted, time: .shortened)
}

extension ReminderService: UNUserNotificationCenterDelegate {
    /// Con l'app aperta la notifica si vede lo stesso (in alto).
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification)
        async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    /// Notifica toccata: si va su Allenamento.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.notification.request.identifier.hasPrefix("workout.reminder.") else { return }
        await MainActor.run { AppSettings.shared.selectedTab = .workout }
    }
}

// MARK: - Schermate

/// Impostazioni > Promemoria (30 novembre 2026).
struct RemindersView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ScreenHeader(symbol: "alarm.fill", title: "reminder.title", subtitle: "reminder.subtitle")
                ReminderEditor()
            }
            .padding(20)
        }
        .appScreen()
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Passo "Vuoi un promemoria?" per chi installa l'app (prima del tutorial): "Imposta" accende il promemoria e mostra
/// giorni, orari e anticipo; "Non ora" passa oltre (si imposta poi da Impostazioni > Promemoria).
struct ReminderSetupStep: View {
    var onDone: () -> Void
    @State private var editing = false

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 16) {
                ScreenHeader(symbol: "alarm.fill", title: "reminder.ask.title", subtitle: "reminder.subtitle")
                ScrollView {
                    VStack(spacing: 16) {
                        if editing {
                            ReminderEditor()
                        } else {
                            Text("reminder.ask.body").appType(.body).frame(maxWidth: .infinity, alignment: .leading).glassCard()
                        }
                    }
                }
                if editing {
                    Button(action: onDone) {
                        Text("common.done").appType(.cta).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.glassProminent).appType(.button).tint(Theme.accent)
                } else {
                    Button { ReminderService.shared.enable(); editing = true } label: {
                        Text("reminder.ask.setup").appType(.cta).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.glassProminent).appType(.button).tint(Theme.accent)
                    Button(action: onDone) {
                        Text("reminder.ask.later").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass).appType(.button)
                }
            }
            .padding(20)
        }
        .interactiveDismissDisabled()
    }
}

/// Interruttore, giorni con orario, anticipo e avviso se le notifiche sono bloccate.
struct ReminderEditor: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    private var service: ReminderService { ReminderService.shared }

    var body: some View {
        let s = service.settings
        VStack(spacing: 16) {
            Toggle(isOn: Binding(get: { s.enabled }, set: { on in
                if on { service.enable() } else { var n = s; n.enabled = false; service.update(n) }
            })) {
                Text("reminder.enable").appType(.cardTitle)
            }
            .tint(Theme.accent)
            .glassCard(padding: 16)

            if s.enabled {
                // Le notifiche si possono bloccare dalle impostazioni del telefono: si ricontrolla tornando nell'app.
                if !service.allowed {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("reminder.blocked").appType(.body).foregroundStyle(.orange)
                        Button("reminder.openSettings") {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                        }
                        .tint(Theme.accent)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard(padding: 16)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("reminder.days").appType(.cardTitle)
                    ForEach(1...7, id: \.self) { day in
                        if day > 1 { Divider().overlay(Color.primary.opacity(0.12)) }
                        dayRow(day, settings: s)
                    }
                    if s.times.isEmpty {
                        Text("reminder.noDays").appType(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard()

                VStack(alignment: .leading, spacing: 10) {
                    Text("reminder.lead").appType(.cardTitle)
                    Picker("reminder.lead", selection: Binding(get: { s.leadMinutes }, set: { var n = s; n.leadMinutes = $0; service.update(n) })) {
                        ForEach(ReminderRules.leadChoices, id: \.self) { m in
                            Text(LocalizedStringKey("reminder.lead.\(m)")).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    Text("reminder.note").appType(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard()
            }
        }
        .task { await service.refreshPermission() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await service.refreshPermission() } }
        }
    }

    /// Giorno (pillola: tocco = scelto o tolto) e, se scelto, l'orario dell'allenamento.
    private func dayRow(_ day: Int, settings s: ReminderSettings) -> some View {
        let minutes = s.times[day]
        return HStack {
            FilterPill(text: dayName(day), on: minutes != nil) {
                var n = s
                if minutes != nil { n.times[day] = nil } else { n.times[day] = ReminderRules.defaultTime }
                service.update(n)
            }
            Spacer()
            if let minutes {
                DatePicker("", selection: Binding(get: { dateFor(minutes) }, set: { d in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                    var n = s
                    n.times[day] = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                    service.update(n)
                }), displayedComponents: .hourAndMinute)
                .labelsHidden()
            }
        }
    }

    private func dateFor(_ minutes: Int) -> Date {
        Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
    }

    /// Nome del giorno nella lingua del telefono (1 = lunedi'), con l'iniziale maiuscola.
    private func dayName(_ day: Int) -> String {
        let names = Calendar.current.standaloneWeekdaySymbols     // 0 = domenica
        return names[day % 7].capitalized
    }
}
