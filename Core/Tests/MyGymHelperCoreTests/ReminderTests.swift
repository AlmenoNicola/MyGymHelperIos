import XCTest
@testable import MyGymHelperCore

/// Promemoria degli allenamenti (30 novembre 2026). Stessi casi di ReminderTests.kt, piu' `upcoming` (solo iOS).
final class ReminderTests: XCTestCase {
    private func hm(_ h: Int, _ m: Int = 0) -> Int { h * 60 + m }

    /// Calendario fisso (Roma) per non dipendere dal fuso del Mac o del simulatore.
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Rome")!
        return c
    }

    private func at(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
    }

    func testNotifyTimeWithLeadAndSevenOClockLimit() {
        XCTAssertEqual(ReminderRules.notifyMinutes(workout: hm(18), lead: 120), hm(16))
        XCTAssertEqual(ReminderRules.notifyMinutes(workout: hm(18), lead: 60), hm(17))
        XCTAssertEqual(ReminderRules.notifyMinutes(workout: hm(18), lead: 30), hm(17, 30))
        // Mai prima delle 7:00.
        XCTAssertEqual(ReminderRules.notifyMinutes(workout: hm(8), lead: 120), hm(7))
        XCTAssertEqual(ReminderRules.notifyMinutes(workout: hm(7, 15), lead: 120), hm(7))
        XCTAssertEqual(ReminderRules.notifyMinutes(workout: hm(7, 30), lead: 30), hm(7))
        // Allenamento alle 7:00 o prima: niente notifica.
        XCTAssertNil(ReminderRules.notifyMinutes(workout: hm(7), lead: 30))
        XCTAssertNil(ReminderRules.notifyMinutes(workout: hm(6, 30), lead: 60))
    }

    func testNextNotification() {
        // Lunedi' 30 novembre 2026, ore 10:00. Allenamenti lunedi' 18:00 e giovedi' 8:00, anticipo 2 ore.
        let monday = at(2026, 11, 30, 10)
        XCTAssertEqual(ReminderRules.isoWeekday(monday, calendar: cal), 1)
        let s = ReminderSettings(enabled: true, times: [1: hm(18), 4: hm(8)], leadMinutes: 120)
        XCTAssertEqual(ReminderRules.next(s, now: monday, calendar: cal),
                       ReminderEvent(at: at(2026, 11, 30, 16), workoutMinutes: hm(18)))
        // Notifica di oggi gia' passata (o appena mandata): la prossima e' giovedi' alle 7:00 (limite).
        XCTAssertEqual(ReminderRules.next(s, now: at(2026, 11, 30, 16), calendar: cal),
                       ReminderEvent(at: at(2026, 12, 3, 7), workoutMinutes: hm(8)))
        // Giovedi' dopo la notifica: si torna al lunedi' dopo.
        XCTAssertEqual(ReminderRules.next(s, now: at(2026, 12, 3, 9), calendar: cal)?.at, at(2026, 12, 7, 16))
        // Un giorno solo, notifica di oggi passata: la stessa giornata della settimana dopo.
        let only = ReminderSettings(enabled: true, times: [1: hm(18)], leadMinutes: 30)
        XCTAssertEqual(ReminderRules.next(only, now: at(2026, 11, 30, 20), calendar: cal)?.at, at(2026, 12, 7, 17, 30))
        // Spento, nessun giorno o solo allenamenti alle 7:00: niente.
        var off = s
        off.enabled = false
        XCTAssertNil(ReminderRules.next(off, now: monday, calendar: cal))
        XCTAssertNil(ReminderRules.next(ReminderSettings(enabled: true, times: [:]), now: monday, calendar: cal))
        XCTAssertNil(ReminderRules.next(ReminderSettings(enabled: true, times: [2: hm(6, 30)]), now: monday, calendar: cal))
    }

    func testSkipWhenAlreadyTrained() {
        let today = at(2026, 11, 30, 12)
        let day: TimeInterval = 86_400
        XCTAssertTrue(ReminderRules.shouldNotify(sessionDates: [], today: today, calendar: cal))
        XCTAssertTrue(ReminderRules.shouldNotify(sessionDates: [today.addingTimeInterval(-day)], today: today, calendar: cal))
        XCTAssertFalse(ReminderRules.shouldNotify(sessionDates: [today.addingTimeInterval(-2 * day), at(2026, 11, 30, 8)],
                                                  today: today, calendar: cal))
    }

    func testSuggestedDaysFromWorkoutsPerWeek() {
        XCTAssertEqual(ReminderRules.suggestedDays(perWeek: 1), [3])
        XCTAssertEqual(ReminderRules.suggestedDays(perWeek: 2), [2, 4])
        XCTAssertEqual(ReminderRules.suggestedDays(perWeek: 3), [1, 3, 5])
        XCTAssertEqual(ReminderRules.suggestedDays(perWeek: 4), [1, 2, 4, 5])
        XCTAssertEqual(ReminderRules.suggestedDays(perWeek: 5), [1, 2, 3, 4, 5])
        XCTAssertEqual(ReminderRules.suggestedDays(perWeek: 6), [1, 2, 3, 4, 5, 6])
        XCTAssertEqual(ReminderRules.suggestedDays(perWeek: 7), Array(1...7))
        XCTAssertEqual(ReminderRules.suggestedDays(perWeek: 0), [])
        XCTAssertEqual(ReminderRules.suggestedDays(perWeek: 8), [])
    }

    func testEncodeAndDecode() {
        XCTAssertEqual(ReminderRules.encodeTimes([3: 480, 1: 1080, 9: 60, 2: 2000]), "1=1080,3=480")
        XCTAssertEqual(ReminderRules.decodeTimes(" 3=480, 1=1080,x=1,8=100,2=-5,4"), [1: 1080, 3: 480])
        XCTAssertEqual(ReminderRules.decodeTimes(nil), [:])
        XCTAssertEqual(ReminderRules.validLead(45), 120)
        XCTAssertEqual(ReminderRules.validLead(30), 30)
    }

    func testUpcomingWeekForIOS() {
        // iOS programma in anticipo le notifiche dei prossimi giorni: lunedi' e giovedi' di questa settimana e lunedi' dopo.
        let s = ReminderSettings(enabled: true, times: [1: hm(18), 4: hm(8)], leadMinutes: 120)
        XCTAssertEqual(ReminderRules.upcoming(s, now: at(2026, 11, 30, 10), calendar: cal).map(\.at),
                       [at(2026, 11, 30, 16), at(2026, 12, 3, 7), at(2026, 12, 7, 16)])
    }
}
