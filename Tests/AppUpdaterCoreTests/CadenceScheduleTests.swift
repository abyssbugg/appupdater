import Foundation
import Testing
@testable import AppUpdaterCore

@Suite("Calendar cadence scheduling")
struct CadenceScheduleTests {
    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.second = 0
        return Calendar.current.date(from: components) ?? Date()
    }

    @Test func dailyFiresAtChosenLocalTime() {
        let engine = ScheduleEngine(fire: { _ in 0 })
        let policy = SchedulePolicy(cadence: "daily", timeOfDayMinutes: 11 * 60)
        let morning = date(2026, 12, 24, 9, 0)
        let next = engine.nextFire(at: nil, policy: policy, from: morning)
        #expect(next == date(2026, 12, 24, 11, 0))

        let afternoon = date(2026, 12, 24, 12, 0)
        let tomorrow = engine.nextFire(at: nil, policy: policy, from: afternoon)
        #expect(tomorrow == date(2026, 12, 25, 11, 0))
    }

    @Test func dailyAdvancesFromLastFire() {
        let engine = ScheduleEngine(fire: { _ in 0 })
        let policy = SchedulePolicy(cadence: "daily", timeOfDayMinutes: 11 * 60)
        let last = date(2026, 12, 24, 11, 0)
        let next = engine.nextFire(at: last, policy: policy, from: date(2026, 12, 24, 12, 0))
        #expect(next == date(2026, 12, 25, 11, 0))
    }

    @Test func weeklyKeepsWeekdayAndTime() {
        let engine = ScheduleEngine(fire: { _ in 0 })
        let policy = SchedulePolicy(cadence: "weekly", timeOfDayMinutes: 9 * 60 + 30)
        let last = date(2026, 12, 24, 9, 30)
        let next = engine.nextFire(at: last, policy: policy, from: date(2026, 12, 24, 10, 0))
        #expect(next == date(2026, 12, 31, 9, 30))
    }

    @Test func monthlyKeepsDayAndTime() {
        let engine = ScheduleEngine(fire: { _ in 0 })
        let policy = SchedulePolicy(cadence: "monthly", timeOfDayMinutes: 8 * 60)
        let last = date(2026, 12, 24, 8, 0)
        let next = engine.nextFire(at: last, policy: policy, from: date(2026, 12, 24, 9, 0))
        #expect(next == date(2027, 1, 24, 8, 0))
    }

    @Test func manualCadenceIsOff() {
        let engine = ScheduleEngine(fire: { _ in 0 })
        let policy = SchedulePolicy(cadence: "manual", timeOfDayMinutes: 9 * 60)
        #expect(engine.nextFire(at: nil, policy: policy, from: Date()) == nil)
        #expect(!policy.isScheduled)
    }

    @Test func skippedCalendarSlotAdvancesToNextOccurrence() {
        let policy = SchedulePolicy(cadence: "daily", timeOfDayMinutes: 11 * 60)
        let slot = date(2026, 12, 24, 11, 0)
        let now = date(2026, 12, 24, 12, 0)
        let next = ScheduleEngine.nextSlot(after: slot, policy: policy, relativeTo: now)
        #expect(next == date(2026, 12, 25, 11, 0))
    }

    @Test func clampedCadenceAndTime() {
        let invalid = SchedulePolicy(intervalMinutes: 60, cadence: "hourly", timeOfDayMinutes: 5000)
        let clamped = RuleStore.clamped(invalid)
        #expect(clamped.cadence == nil)
        #expect(clamped.timeOfDayMinutes == 1_439)

        let negative = SchedulePolicy(intervalMinutes: 60, cadence: "daily", timeOfDayMinutes: -5)
        #expect(RuleStore.clamped(negative).timeOfDayMinutes == 0)
    }
}
