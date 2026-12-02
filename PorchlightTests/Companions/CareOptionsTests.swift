import Foundation
import GRDB
import Testing
@testable import Porchlight

/// Options a household adds to a routine's logs (docs/design/companion-care.md, "Options"):
/// an emoji and a name, per routine, ticked on a log beside Pee and Poo.
@Suite("Care options")
struct CareOptionsTests {
    private typealias F = CareFixture

    // MARK: The rules for adding one

    @Test("An option is an emoji and a name: the first emoji typed, a trimmed name, and each said once")
    func adding() throws {
        let limping = try CareOptionRules.adding(emoji: " 🩹🩹 ", name: "  Limping ", to: [])
        #expect(limping.title == "🩹 Limping")
        #expect(limping.key == nil, "the household's own, not yet stored")
        #expect(throws: CareOptionRules.Problem.noName) { try CareOptionRules.adding(emoji: "🩹", name: "  ", to: []) }
        #expect(throws: CareOptionRules.Problem.noEmoji) { try CareOptionRules.adding(emoji: " ", name: "Limping", to: []) }
        #expect(throws: CareOptionRules.Problem.nameTooLong) { try CareOptionRules.adding(emoji: "🩹", name: String(repeating: "a", count: 21), to: []) }
        #expect(throws: CareOptionRules.Problem.taken("Limping")) { try CareOptionRules.adding(emoji: "🦵", name: "limping", to: [limping]) }
        #expect(CareOptionRules.Problem.taken("Limping").userMessage == "This routine already has Limping.")
    }

    @Test("Pee and Poo by name are the built-in ones however they are typed, and six is the most")
    func builtInAndLimit() throws {
        let pee = try CareOptionRules.adding(emoji: "", name: "pee", to: [])
        #expect(pee.key == .pee && pee.title == "💧 Pee", "no emoji needed: it is the one a walk has")
        #expect(try CareOptionRules.adding(emoji: "x", name: "POO", to: [pee]).key == .poo)
        #expect(throws: CareOptionRules.Problem.taken("Pee")) { try CareOptionRules.adding(emoji: "💧", name: "Pee", to: [pee]) }

        var six = [CareOptionDraft(.pee), CareOptionDraft(.poo)]
        for name in ["A", "B", "C", "D"] { six.append(try CareOptionRules.adding(emoji: "⭐", name: name, to: six)) }
        #expect(six.count == CareOptionRules.limit)
        #expect(throws: CareOptionRules.Problem.full) { try CareOptionRules.adding(emoji: "⭐", name: "E", to: six) }
    }

    @Test("A routine's draft is one list: Pee and Poo stay in its tracked fields, where older builds look")
    func draftList() throws {
        var draft = CareRoutineDraft(F.walk)
        #expect(draft.ticks.map(\.title) == ["💧 Pee", "💩 Poo"])
        #expect(draft.ticks.map(\.id) == CareRoutineDraft(F.walk).ticks.map(\.id), "each keeps one identity while editing")
        draft.ticks.append(try CareOptionRules.adding(emoji: "🩹", name: "Limping", to: draft.ticks))
        draft.ticks.removeAll { $0.key == .pee }
        #expect(draft.ticks.map(\.name) == ["Poo", "Limping"])
        #expect(!draft.trackedFields.contains(.pee) && draft.trackedFields.contains(.poo))
        #expect(draft.trackedFields.contains(.duration) && draft.trackedFields.contains(.vibe), "duration and vibe are untouched")
        draft.ticks.append(try CareOptionRules.adding(emoji: "", name: "Pee", to: draft.ticks))
        #expect(draft.trackedFields.contains(.pee), "added back by name, it is the built-in again")
    }

    // MARK: Stored

    private struct Home {
        let db: AppDatabase
        let householdId: Household.ID
        let me: Person.ID
        let companionId: Companion.ID
    }

    private func home() throws -> Home {
        let db = try AppDatabase.inMemory()
        let household = try db.createHousehold(name: "Home", people: [PersonDraft(name: "James", color: .blue)])
        let me = try #require(try db.snapshot().people.first).id
        var draft = CompanionDraft.new(species: .dog)
        draft.name = "Yo-Yo"
        let calendar = try #require(try db.snapshot().household).calendar
        let midnight = CareLogic.date(DayKey(CompanionClock.now(), calendar: calendar), minute: 0, calendar: calendar)
        let companionId = try db.saveCompanion(draft, householdId: household.id, now: midnight)
        return Home(db: db, householdId: household.id, me: me, companionId: companionId)
    }

    private func snapshot(_ home: Home) throws -> CompanionSnapshot {
        try home.db.writer.read(CompanionSnapshot.fetch)
    }

    /// The companion's draft as the editor opens it, changed and saved.
    private func edit(_ home: Home, routine index: Int, _ change: (inout CareRoutineDraft) throws -> Void) throws {
        let snapshot = try snapshot(home)
        let companion = try #require(snapshot.companions.first)
        var draft = CompanionDraft(companion, routines: snapshot.routines(of: companion.id), photo: nil, options: snapshot.options)
        try change(&draft.routines[index])
        try home.db.saveCompanion(draft, householdId: home.householdId)
    }

    private func add(_ emoji: String, _ name: String, to draft: inout CareRoutineDraft) throws {
        draft.ticks.append(try CareOptionRules.adding(emoji: emoji, name: name, to: draft.ticks))
    }

    private func rows(_ home: Home, _ table: String) throws -> Int {
        try home.db.writer.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \(table)") ?? 0 }
    }

    @Test("A walk asks Pee and Poo then the household's own, a dinner only its own, and saving again writes nothing new")
    func savedWithTheRoutine() throws {
        let home = try home()
        #expect(try rows(home, "careOption") == 0, "a household that adds nothing has no rows")
        try edit(home, routine: 0) { try add("🩹", "Limping", to: &$0) }
        try edit(home, routine: 1) { try add("😋", "Ate it all", to: &$0); try add("🙅", "Left some", to: &$0) }
        var snapshot = try snapshot(home)
        let routines = snapshot.routines(of: home.companionId)
        #expect(snapshot.asked(by: routines[0]).map(\.title) == ["💧 Pee", "💩 Poo", "🩹 Limping"])
        #expect(snapshot.asked(by: routines[1]).map(\.title) == ["😋 Ate it all", "🙅 Left some"])
        #expect(routines[0].trackedFields == CareField.allCases, "Pee and Poo are still the routine's own")

        try edit(home, routine: 0) { _ in }
        try edit(home, routine: 0) { _ in }
        #expect(try rows(home, "careOption") == 3, "the same options, not written again")
        snapshot = try self.snapshot(home)
        #expect(snapshot.asked(by: routines[0]).map(\.name) == ["Pee", "Poo", "Limping"])
    }

    @Test("A log ticks what happened; fixing it changes only what changed; a one-tap log ticks nothing")
    func ticking() throws {
        let home = try home()
        try edit(home, routine: 0) { try add("🩹", "Limping", to: &$0); try add("🐕", "Met a dog", to: &$0) }
        var snapshot = try snapshot(home)
        let walk = snapshot.routines(of: home.companionId)[0]
        let options = snapshot.options(of: walk.id)
        let log = try home.db.logCare(routineId: walk.id, CareLogDraft(
            people: [home.me], occurredAt: .now.addingTimeInterval(-900), durationMinutes: 25, pee: true, poo: false, vibe: .smooth,
            note: nil, options: [options[0].id, options[1].id]
        ))
        snapshot = try self.snapshot(home)
        var entry = try #require(snapshot.entries.first { $0.id == log.id })
        #expect(entry.ticks.map(\.title) == ["💧 Pee", "🩹 Limping", "🐕 Met a dog"], "Pee first, then the routine's order")
        #expect(CareText.ticked(entry) == "💧🩹🐕")
        #expect(CareText.doneDetail(entry, calendar: snapshot.calendar, includeTime: false) == "25 min · 💧🩹🐕")

        var draft = CareLogDraft(entry)
        #expect(draft.options == [options[0].id, options[1].id])
        draft.options = [options[1].id]
        draft.poo = true
        _ = try home.db.updateCareLog(id: log.id, draft)
        entry = try #require(try self.snapshot(home).entries.first { $0.id == log.id })
        #expect(entry.ticks.map(\.name) == ["Pee", "Poo", "Met a dog"])
        #expect(try rows(home, "careLogOption") == 1)

        let quick = try home.db.logCare(routineId: walk.id, CareLogDraft(people: [home.me], occurredAt: .now.addingTimeInterval(-60)))
        let tapped = try #require(try self.snapshot(home).entries.first { $0.id == quick.id })
        #expect(tapped.ticks.isEmpty && !tapped.hasDetails)
    }

    @Test("An option taken off stays on the logs that ticked it, can be unticked there but not ticked anew, and comes back as itself")
    func stopping() throws {
        let home = try home()
        try edit(home, routine: 0) { try add("🩹", "Limping", to: &$0) }
        var snapshot = try snapshot(home)
        let walk = snapshot.routines(of: home.companionId)[0]
        let limping = try #require(snapshot.options(of: walk.id).first)
        let old = try home.db.logCare(routineId: walk.id, CareLogDraft(
            people: [home.me], occurredAt: .now.addingTimeInterval(-7200), pee: true, poo: true, options: [limping.id]
        ))

        try edit(home, routine: 0) { $0.ticks.removeAll { $0.name == "Limping" } }
        snapshot = try self.snapshot(home)
        #expect(snapshot.asked(by: walk).map(\.name) == ["Pee", "Poo"], "new logs no longer offer it")
        #expect(try rows(home, "careOption") == 1, "stopped, never deleted")
        let entry = try #require(snapshot.entries.first { $0.id == old.id })
        #expect(entry.ticks.map(\.title) == ["💧 Pee", "💩 Poo", "🩹 Limping"], "the old walk still says it")

        // Fixing the old walk offers it, since it is ticked there.
        let fixing = CareLogDay.forSheet(
            routine: walk, options: snapshot.options, editing: entry, catchUpDay: nil, today: DayKey(.now, calendar: snapshot.calendar),
            now: .now, calendar: snapshot.calendar, history: snapshot.entries
        )
        #expect(fixing.asking.map(\.name) == ["Pee", "Poo", "Limping"])

        // A new walk can't tick an option the routine stopped asking for.
        let new = try home.db.logCare(routineId: walk.id, CareLogDraft(people: [home.me], occurredAt: .now.addingTimeInterval(-60), options: [limping.id]))
        #expect(try #require(try self.snapshot(home).entries.first { $0.id == new.id }).ticks.isEmpty)

        try edit(home, routine: 0) { try add("🩹", "limping", to: &$0) }
        snapshot = try self.snapshot(home)
        #expect(snapshot.options(of: walk.id).map(\.id) == [limping.id], "added back by name, it is the same option")
        #expect(try rows(home, "careOption") == 1)
    }

    @Test("Removing a routine takes its options and their ticks with it")
    func cascade() throws {
        let home = try home()
        try edit(home, routine: 0) { try add("🩹", "Limping", to: &$0) }
        let snapshot = try snapshot(home)
        let walk = snapshot.routines(of: home.companionId)[0]
        let limping = try #require(snapshot.options(of: walk.id).first)
        _ = try home.db.logCare(routineId: walk.id, CareLogDraft(people: [home.me], occurredAt: .now.addingTimeInterval(-60), options: [limping.id]))
        #expect(try rows(home, "careLogOption") == 1)
        try home.db.deleteCompanion(id: home.companionId)
        #expect(try rows(home, "careOption") == 0)
        #expect(try rows(home, "careLogOption") == 0)
    }

    // MARK: The form

    private let limping = CareOption(id: 77, careRoutineId: 10, emoji: "🩹", name: "Limping", sortOrder: 0, createdAt: F.date(8))

    private func entry(_ id: CareLog.ID, pee: Bool? = nil, poo: Bool? = nil, minutes: Int? = nil, limping ticked: Bool = false) -> CareEntry {
        var entry = F.entry(id, day: 6, 8, minutes: minutes, pee: pee, poo: poo)
        if ticked { entry.options = [limping] }
        return entry
    }

    @Test("A new log starts with what most of the last ten detailed logs ticked; Pee and Poo start ticked before any log says")
    func usual() {
        let asking = CareTick.asked(by: F.walk, options: [limping])
        #expect(asking.map(\.name) == ["Pee", "Poo", "Limping"])
        #expect(CareLogFields.usual(asking, history: []) == [.pee, .poo], "as a walk always started")

        // One-tap logs say nothing either way.
        let taps = (1...8).map { entry(CareLog.ID(integerLiteral: $0)) }
        #expect(CareLogFields.usual(asking, history: taps) == [.pee, .poo])

        // Mostly no poo, mostly limping.
        let lately = [
            entry(20, pee: true, poo: false, limping: true), entry(21, pee: true, poo: false, limping: true),
            entry(22, pee: true, poo: true, limping: false),
        ]
        #expect(CareLogFields.usual(asking, history: taps + lately) == [.pee, .option(limping.id)])

        // Half and half keeps Pee and Poo ticked, and leaves the household's own unticked.
        let even = [entry(30, pee: true, poo: false, limping: true), entry(31, pee: false, poo: true, limping: false)]
        #expect(CareLogFields.usual(asking, history: even) == [.pee, .poo])

        // Only the last ten count.
        let older = (40..<50).map { entry(CareLog.ID(integerLiteral: $0), pee: false, poo: false) }
        let newer = (50..<60).map { entry(CareLog.ID(integerLiteral: $0), pee: true, poo: true, limping: true) }
        #expect(CareLogFields.usual(asking, history: older + newer) == [.pee, .poo, .option(limping.id)])
    }

    @Test("The form ticks and unticks, Nothing clears them all, and the log keeps only what the routine asks")
    func form() {
        let asking = CareTick.asked(by: F.walk, options: [limping])
        let day = CareLogDay(routine: F.walk, asking: asking, day: F.key(7), today: F.key(7), now: F.date(18, 0), calendar: F.calendar, history: [])
        var fields = CareLogFields.new(people: [F.mia], for: day, catchUpSlot: nil)
        #expect(fields.pee && fields.poo && !fields.ticked.contains(.option(limping.id)))
        fields.toggle(asking[2])
        fields.toggle(.poo)
        var draft = fields.draft(for: day)
        #expect(draft.pee == true && draft.poo == false && draft.options == [limping.id])

        fields.tickNothing()
        draft = fields.draft(for: day)
        #expect(draft.pee == false && draft.poo == false && draft.options.isEmpty, "asked and not ticked is a no, as it always was")

        // Something ticked that this routine doesn't ask never reaches the log.
        fields.ticked = [.pee, .option(CareOption.ID(integerLiteral: 999))]
        #expect(fields.draft(for: day).options.isEmpty)

        let fixing = CareLogFields(editing: entry(5, pee: false, poo: true, minutes: 30, limping: true), people: [F.james])
        #expect(fixing.ticked == [.poo, .option(limping.id)], "fixing a log opens on what it ticked")
    }

    // MARK: The week

    @Test("The week counts each thing ticked, and its tile shows the first three the routine asks")
    func week() {
        let entries = [
            entry(1, pee: true, poo: true, limping: true), entry(2, pee: true, poo: false, limping: false),
            entry(3, pee: true, poo: nil, limping: true),
        ]
        let stats = CareLogic.weekStats(for: F.walk, entries: entries, days: [F.key(6)], now: F.date(18, 0), calendar: F.calendar, since: nil)
        #expect(stats.pee == 3 && stats.poo == 1)
        #expect(stats.ticked[.option(limping.id)] == 2)
    }
}
