import Foundation
import GRDB
import UIKit

// MARK: - Drafts

/// A routine as edited in setup and settings.
struct CareRoutineDraft: Equatable, Identifiable, Sendable {
    /// Stable identity for lists while editing; not stored.
    var id = UUID()
    var routineId: CareRoutine.ID?
    var kind: CareKind
    var title: String
    var emoji: String
    var recurrence: Recurrence
    /// The day it starts; nil means today when saved.
    var startDay: DayKey?
    var windows: [CareWindow]
    var trackedFields: [CareField]
    var stars: Int
    var nudgeAfterMinutes: Int?
    /// The options the household added, in order. Pee and Poo are not here: they are in
    /// `trackedFields`, where builds from before options look for them.
    private(set) var ownOptions: [CareOptionDraft] = []

    /// What a log can tick, in order: Pee and Poo when the routine asks for them, then
    /// the household's own. On the screen it is one list; setting it sorts out which two
    /// live in `trackedFields`.
    var ticks: [CareOptionDraft] {
        get {
            (trackedFields.contains(.pee) ? [CareOptionDraft(.pee)] : []) + (trackedFields.contains(.poo) ? [CareOptionDraft(.poo)] : []) + ownOptions
        }
        set {
            ownOptions = newValue.filter { $0.key != .pee && $0.key != .poo }
            // Only what changed, so a routine whose Pee and Poo stay is stored as it was.
            for (key, field) in [(CareTick.Key.pee, CareField.pee), (.poo, .poo)] {
                let wanted = newValue.contains { $0.key == key }
                if wanted && !trackedFields.contains(field) { trackedFields.append(field) }
                if !wanted { trackedFields.removeAll { $0 == field } }
            }
        }
    }

    init(
        kind: CareKind,
        title: String? = nil,
        emoji: String? = nil,
        recurrence: Recurrence = .daily,
        startDay: DayKey? = nil,
        windows: [CareWindow],
        trackedFields: [CareField] = [],
        stars: Int = 1,
        nudgeAfterMinutes: Int? = nil
    ) {
        self.kind = kind
        self.title = title ?? kind.defaultTitle
        self.emoji = emoji ?? kind.defaultEmoji
        self.recurrence = recurrence
        self.startDay = startDay
        self.windows = windows
        self.trackedFields = trackedFields
        self.stars = stars
        self.nudgeAfterMinutes = nudgeAfterMinutes
    }

    /// - Parameter options: The household's own options, of any routine: this one's that
    ///   are still asked for are taken, in order.
    init(_ routine: CareRoutine, options: [CareOption] = []) {
        self.init(
            kind: routine.kind, title: routine.title, emoji: routine.emoji, recurrence: routine.recurrence,
            startDay: routine.anchorDay.isEmpty ? nil : routine.start, windows: routine.windows, trackedFields: routine.trackedFields,
            stars: routine.stars, nudgeAfterMinutes: routine.nudgeAfterMinutes
        )
        routineId = routine.id
        ownOptions = CareTick.asked(by: routine, options: options).filter { $0.key != .pee && $0.key != .poo }.map(CareOptionDraft.init)
    }

    /// The routine as it would be stored, for previews and the logic.
    func routine(companionId: Companion.ID = .new(), sortOrder: Int = 0) -> CareRoutine {
        var routine = CareRoutine(
            id: routineId ?? .new(), companionId: companionId, kind: kind, title: title, emoji: emoji,
            everyDays: 1, windows: windows, trackedFields: trackedFields,
            stars: stars, nudgeAfterMinutes: nudgeAfterMinutes, sortOrder: sortOrder,
            anchorDay: startDay?.rawValue ?? ""
        )
        routine.recurrence = recurrence
        return routine
    }
}

/// A companion with its routines, as edited in setup and settings.
struct CompanionDraft: Equatable, Sendable {
    var companionId: Companion.ID?
    var name: String = ""
    var species: Species = .dog
    var coat: CoatPreset = .honey
    /// The photo's JPEG, as saved or as just picked; nil shows the drawn face or emoji.
    var photo: Data?
    var about: String = ""
    var birthDate: Date?
    var tone: CompanionTone = .cheeky
    var routines: [CareRoutineDraft] = []

    static func new(species: Species) -> CompanionDraft {
        CompanionDraft(species: species, routines: CompanionPresets.routines(for: species))
    }

    init(companionId: Companion.ID? = nil, name: String = "", species: Species = .dog, coat: CoatPreset = .honey,
         photo: Data? = nil, about: String = "", birthDate: Date? = nil, tone: CompanionTone = .cheeky,
         routines: [CareRoutineDraft] = []) {
        self.companionId = companionId
        self.name = name
        self.species = species
        self.coat = coat
        self.photo = photo
        self.about = about
        self.birthDate = birthDate
        self.tone = tone
        self.routines = routines
    }

    init(_ companion: Companion, routines: [CareRoutine], photo: Data?, options: [CareOption] = []) {
        self.init(
            companionId: companion.id, name: companion.name, species: companion.species, coat: companion.coat,
            photo: photo, about: companion.about, birthDate: companion.birthDate,
            tone: companion.captionTone, routines: routines.map { CareRoutineDraft($0, options: options) }
        )
    }
}

/// What logging one slot did: added a log, or found the slot already logged.
enum CareSlotLog: Equatable, Sendable {
    case logged(CareLog)
    /// Someone logged that slot first; nothing was added.
    case alreadyLogged(CareEntry)
}

/// What someone fills in on the log sheet.
struct CareLogDraft: Equatable, Sendable {
    var people: [Person.ID]
    var occurredAt: Date
    var durationMinutes: Int?
    var pee: Bool?
    var poo: Bool?
    var vibe: CareVibe?
    var note: String?
    /// The household's own options it ticks; Pee and Poo are `pee` and `poo`.
    var options: [CareOption.ID] = []
}

extension CareLogDraft {
    /// The log as it stands, for editing.
    init(_ entry: CareEntry) {
        self.init(
            people: entry.people, occurredAt: entry.log.occurredAt, durationMinutes: entry.log.durationMinutes,
            pee: entry.log.pee, poo: entry.log.poo, vibe: entry.log.vibe, note: entry.log.note,
            options: entry.options.map(\.id)
        )
    }
}

extension CareLog {
    /// Copies the draft's details, keeping only the fields the routine tracks.
    mutating func apply(_ draft: CareLogDraft, note: String?, routine: CareRoutine) {
        durationMinutes = routine.tracks(.duration) ? draft.durationMinutes : nil
        pee = routine.tracks(.pee) ? draft.pee : nil
        poo = routine.tracks(.poo) ? draft.poo : nil
        vibe = routine.tracks(.vibe) ? draft.vibe : nil
        self.note = note
    }
}

// MARK: - Validation

enum CareValidationError: Error, Equatable, LocalizedError {
    case noWindows
    case tooManyWindows(limit: Int)
    case invalidWindow(String)
    case overlappingWindows
    case invalidCadence
    case invalidStars
    case invalidNudge
    case noWalkers
    case invalidDuration
    case noteTooLong(limit: Int)
    case inTheFuture
    case unknownRoutine
    case unknownLog
    /// Someone picked isn't in the routine's household.
    case notInHousehold

    var errorDescription: String? {
        switch self {
        case .noWindows: "Add at least one time of day."
        case let .tooManyWindows(limit): "A routine can have at most \(limit) times a day."
        case let .invalidWindow(label): "\"\(label)\" needs to end after it starts."
        case .overlappingWindows: "Times of day can't overlap."
        case .invalidCadence: "Pick between every 2 and every 60 days."
        case .invalidStars: "Stars go from 0 to 10."
        case .invalidNudge: "Nudges go from 5 minutes to 12 hours."
        case .noWalkers: "Pick who did it."
        case .invalidDuration: "That duration doesn't look right."
        case let .noteTooLong(limit): "Notes can be at most \(limit) characters."
        case .inTheFuture: "That time hasn't happened yet."
        case .unknownRoutine: "That routine no longer exists."
        case .unknownLog: "That log was already removed."
        case .notInHousehold: "Pick someone from this household."
        }
    }
}

enum CareRules {
    static let maxWindows = 6
    static let maxEveryDays = 60
    static let maxStars = 10
    static let noteLimit = 280

    /// Cleans up and checks a routine draft. Returns the routine to store.
    /// Checks a log's people, duration, note and time; returns the trimmed note, nil when empty.
    static func validatedNote(_ draft: CareLogDraft, now: Date) throws -> String? {
        guard !draft.people.isEmpty else { throw CareValidationError.noWalkers }
        if let duration = draft.durationMinutes, !(1...600).contains(duration) { throw CareValidationError.invalidDuration }
        let note = draft.note?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let note, note.count > noteLimit { throw CareValidationError.noteTooLong(limit: noteLimit) }
        guard draft.occurredAt <= now.addingTimeInterval(5 * 60) else { throw CareValidationError.inTheFuture }
        return (note?.isEmpty ?? true) ? nil : note
    }

    /// `today` starts routines that have no start day yet.
    static func validated(_ draft: CareRoutineDraft, companionId: Companion.ID, sortOrder: Int, today: DayKey = DayKey(CompanionClock.now(), calendar: .current)) throws -> CareRoutine {
        let title = try Names.validated(draft.title)
        let emoji = draft.emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        switch draft.recurrence {
        case let .everyNDays(n) where !(1...maxEveryDays).contains(n): throw CareValidationError.invalidCadence
        case let .weekdays(days) where days.filter({ (1...7).contains($0) }).isEmpty: throw CareValidationError.invalidCadence
        case .once: throw CareValidationError.invalidCadence
        default: break
        }
        var windows = try draft.windows.map { window in
            let label = try Names.validated(window.label)
            guard window.start >= 0, window.end <= 24 * 60, window.start < window.end else {
                throw CareValidationError.invalidWindow(label)
            }
            return CareWindow(label, start: window.start, end: window.end)
        }
        guard !windows.isEmpty else { throw CareValidationError.noWindows }
        guard windows.count <= maxWindows else { throw CareValidationError.tooManyWindows(limit: maxWindows) }
        windows.sort { $0.start < $1.start }
        for (earlier, later) in zip(windows, windows.dropFirst()) where later.start < earlier.end {
            throw CareValidationError.overlappingWindows
        }
        guard (0...maxStars).contains(draft.stars) else { throw CareValidationError.invalidStars }
        if let nudge = draft.nudgeAfterMinutes, !(5...720).contains(nudge) { throw CareValidationError.invalidNudge }
        var fieldsSeen = Set<CareField>()
        let fields = draft.trackedFields.filter { fieldsSeen.insert($0).inserted }
        var routine = CareRoutine(
            id: draft.routineId ?? .new(), companionId: companionId, kind: draft.kind, title: title,
            emoji: emoji.isEmpty ? draft.kind.defaultEmoji : String(emoji.prefix(2)),
            everyDays: 1, windows: windows, trackedFields: fields,
            stars: draft.stars, nudgeAfterMinutes: draft.nudgeAfterMinutes, sortOrder: sortOrder,
            anchorDay: (draft.startDay ?? today).rawValue
        )
        routine.recurrence = draft.recurrence
        return routine
    }
}

// MARK: - Writes

extension AppDatabase {
    /// Creates or updates a companion with its photo, and replaces its routines with the
    /// draft's. Routines missing from the draft are deleted along with their logs.
    @discardableResult
    func saveCompanion(_ draft: CompanionDraft, householdId: Household.ID, now: Date = .now) throws -> Companion.ID {
        let name = try Names.validated(draft.name)
        let about = draft.about.trimmingCharacters(in: .whitespacesAndNewlines)
        guard about.count <= 60 else { throw ValidationError.nameTooLong(limit: 60) }
        return try writer.write { db in
            var companion: Companion
            if let id = draft.companionId, let existing = try Companion.fetchOne(db, id: id), existing.householdId == householdId {
                companion = existing
            } else {
                let nextOrder = try Int.fetchOne(
                    db, sql: "SELECT COALESCE(MAX(sortOrder) + 1, 0) FROM companion WHERE householdId = ?", arguments: [householdId]
                ) ?? 0
                companion = Companion(
                    householdId: householdId, name: name, species: draft.species, coat: draft.coat,
                    about: about, captionTone: draft.tone, sortOrder: nextOrder, createdAt: now
                )
            }
            companion.name = name
            companion.species = draft.species
            companion.coat = draft.coat
            companion.about = about
            companion.birthDate = draft.birthDate
            companion.captionTone = draft.tone
            try companion.save(db)
            let companionId = companion.id
            try Self.writePhoto(draft.photo, companionId: companionId, db: db)
            let calendar = try Household.fetchOne(db, id: householdId)?.calendar ?? .current
            let today = DayKey(now, calendar: calendar)

            let existingIds = try Set(CareRoutine.ID.fetchAll(db, sql: "SELECT id FROM careRoutine WHERE companionId = ?", arguments: [companionId]))
            var keptIds = Set<CareRoutine.ID>()
            for (index, routineDraft) in draft.routines.enumerated() {
                var routine = try CareRules.validated(routineDraft, companionId: companionId, sortOrder: index, today: today)
                if existingIds.contains(routine.id) {
                    try routine.update(db)
                    keptIds.insert(routine.id)
                } else {
                    // Never reuse an id from elsewhere: inserting it would replace that row.
                    routine.id = .new()
                    try routine.insert(db)
                }
                try Self.writeOptions(try CareOptionRules.validated(routineDraft.ticks), of: routine.id, now: now, db: db)
            }
            for id in existingIds.subtracting(keptIds) {
                _ = try CareRoutine.deleteOne(db, id: id)
            }
            return companionId
        }
    }

    /// Makes a routine's own options what the draft lists (Pee and Poo are the routine's
    /// `trackedFields`, written with it). An option left out is stopped, never deleted, so
    /// the logs that ticked it keep saying what it was; one that didn't change isn't
    /// written again, so saving a companion sends iCloud only what changed.
    private static func writeOptions(_ drafts: [CareOptionDraft], of routineId: CareRoutine.ID, now: Date, db: Database) throws {
        let existing = try CareOption.filter(Column("careRoutineId") == routineId).fetchAll(db)
        var kept = Set<CareOption.ID>()
        var order = 0
        for draft in drafts {
            guard draft.key != .pee, draft.key != .poo else { continue }
            defer { order += 1 }
            // The option it was, or one of the same name: a draft saved twice, or an option
            // taken off and added back, is the same option, and its old logs know it again.
            let known: CareOption? = if case let .option(id)? = draft.key, let same = existing.first(where: { $0.id == id }) {
                same
            } else {
                existing.first { !kept.contains($0.id) && $0.name.caseInsensitiveCompare(draft.name) == .orderedSame }
            }
            if var option = known {
                kept.insert(option.id)
                let before = option
                option.emoji = draft.emoji
                option.name = draft.name
                option.sortOrder = order
                option.stoppedAt = nil
                if option != before { try option.update(db) }
            } else {
                try CareOption(careRoutineId: routineId, emoji: draft.emoji, name: draft.name, sortOrder: order, createdAt: now).insert(db)
            }
        }
        for var option in existing where !kept.contains(option.id) && option.stoppedAt == nil {
            option.stoppedAt = now
            try option.update(db)
        }
    }

    /// Makes a log tick exactly `wanted`, of its routine's own options: one it already
    /// ticks keeps its row untouched, as a person on it does (`updateCareLog`). An option
    /// the routine no longer asks for can stay ticked or be unticked, never newly ticked.
    private static func writeTicks(_ wanted: [CareOption.ID], of logId: CareLog.ID, routineId: CareRoutine.ID, in db: Database) throws {
        let options = try CareOption.filter(Column("careRoutineId") == routineId).fetchAll(db)
        let current = try CareLogOption.filter(Column("careLogId") == logId).fetchAll(db)
        let ticked = Set(current.map(\.optionId))
        let allowed = Set(options.filter { $0.isAsked || ticked.contains($0.id) }.map(\.id))
        let wanted = Set(wanted).intersection(allowed)
        for row in current where !wanted.contains(row.optionId) {
            _ = try row.delete(db)
        }
        for id in wanted.subtracting(ticked).sorted(by: { $0.description < $1.description }) {
            try CareLogOption(careLogId: logId, optionId: id).insert(db)
        }
    }

    /// Sets a companion's photo, or removes it for nil. The same photo again writes nothing,
    /// so saving as you type never sends it to iCloud twice.
    private static func writePhoto(_ photo: Data?, companionId: Companion.ID, db: Database) throws {
        guard let photo else {
            _ = try CompanionPhoto.deleteOne(db, key: companionId)
            return
        }
        let saved = try Data.fetchOne(db, sql: "SELECT image FROM companionPhoto WHERE companionId = ?", arguments: [companionId])
        if saved != photo {
            try CompanionPhoto(companionId: companionId, image: photo).upsert(db)
        }
    }

    /// A companion's photo, nil when it has none.
    func companionPhoto(id: Companion.ID) throws -> Data? {
        try writer.read { db in
            try Data.fetchOne(db, sql: "SELECT image FROM companionPhoto WHERE companionId = ?", arguments: [id])
        }
    }

    /// Removes a companion with its photo, routines and logs.
    func deleteCompanion(id: Companion.ID) throws {
        try writer.write { db in
            guard let companion = try Companion.fetchOne(db, id: id) else { return }
            _ = try Companion.deleteOne(db, id: id)
            let rest = try Companion
                .filter(Column("householdId") == companion.householdId)
                .order(Column("sortOrder"), Column("createdAt"), Column("id"))
                .fetchAll(db)
            for (index, var other) in rest.enumerated() where other.sortOrder != index {
                other.sortOrder = index
                try other.update(db)
            }
        }
    }

    /// Records that people did a routine.
    @discardableResult
    func logCare(routineId: CareRoutine.ID, _ draft: CareLogDraft, now: Date = .now) throws -> CareLog {
        let note = try CareRules.validatedNote(draft, now: now)
        return try writer.write { db in
            guard let routine = try CareRoutine.fetchOne(db, id: routineId) else { throw CareValidationError.unknownRoutine }
            return try insertLog(draft, note: note, routine: routine, now: now, in: db)
        }
    }

    /// Records that people did one slot of a routine on a day, unless it was already done.
    ///
    /// The slot is read again inside the write, so a screen that is a little behind (or a
    /// reminder acted on late) never adds a second log for a slot someone already did. It
    /// gets that log back instead, to say who did it ("never confidently out of date").
    func logCare(routineId: CareRoutine.ID, slot index: Int, on day: DayKey, _ draft: CareLogDraft, now: Date = .now) throws -> CareSlotLog {
        let note = try CareRules.validatedNote(draft, now: now)
        return try writer.write { db in
            guard let routine = try CareRoutine.fetchOne(db, id: routineId) else { throw CareValidationError.unknownRoutine }
            let calendar = try Household.fetchOne(db, sql: """
                SELECT household.* FROM household JOIN companion ON companion.householdId = household.id
                WHERE companion.id = ?
                """, arguments: [routine.companionId])?.calendar ?? .current
            let start = day.startDate(in: calendar)
            let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
            let logs = try CareLog
                .filter(Column("careRoutineId") == routineId && Column("occurredAt") >= start && Column("occurredAt") < end)
                .order(Column("occurredAt"), Column("createdAt"), Column("id"))
                .fetchAll(db)
            let links = try CareLogPerson.filter(logs.map(\.id).contains(Column("careLogId"))).fetchAll(db)
            let entries = logs.map { log in
                CareEntry(log: log, people: links.filter { $0.careLogId == log.id }.map(\.personId))
            }
            let slots = CareLogic.slots(for: routine, on: day, byDay: CareLogic.byDay(entries, calendar: calendar), now: now, calendar: calendar)
            if let done = slots[safe: index]?.entry { return .alreadyLogged(done) }
            let slot = routine.effectiveWindows.indices.contains(index) ? index : nil
            return .logged(try insertLog(draft, note: note, routine: routine, slot: slot, now: now, in: db))
        }
    }

    /// Adds people to a log, for "I went too". People already on it stay once.
    func addPeople(_ people: [Person.ID], toCareLog id: CareLog.ID) throws {
        try writer.write { db in
            guard let log = try CareLog.fetchOne(db, id: id) else { throw CareValidationError.unknownLog }
            guard let routine = try CareRoutine.fetchOne(db, id: log.careRoutineId) else { throw CareValidationError.unknownRoutine }
            _ = try Self.household(of: routine, crediting: people, in: db)
            try Self.replacePeople(of: id, with: people, in: db)
        }
    }

    /// Takes people off a log, undoing "I went too". Never leaves a log with nobody on it.
    func removePeople(_ people: [Person.ID], fromCareLog id: CareLog.ID) throws {
        try writer.write { db in
            let remaining = try CareLogPerson.filter(Column("careLogId") == id).fetchAll(db)
                .filter { !people.contains($0.personId) }
            guard !remaining.isEmpty else { throw CareValidationError.noWalkers }
            for personId in people {
                _ = try CareLogPerson.deleteOne(db, id: CareLogPerson.id(careLogId: id, personId: personId))
            }
        }
    }

    /// The one place a care log is added, stamped with the device that wrote it.
    /// The people must live in the routine's household: a log never credits someone from
    /// another household (journey A5).
    private func insertLog(_ draft: CareLogDraft, note: String?, routine: CareRoutine, slot: Int? = nil, now: Date, in db: Database) throws -> CareLog {
        let householdId = try Self.household(of: routine, crediting: draft.people, in: db)
        var log = CareLog(careRoutineId: routine.id, occurredAt: draft.occurredAt, stars: routine.stars, createdAt: now, deviceId: stamp(in: householdId), slot: slot)
        log.apply(draft, note: note, routine: routine)
        try log.insert(db)
        try Self.replacePeople(of: log.id, with: draft.people, in: db)
        try Self.writeTicks(draft.options, of: log.id, routineId: routine.id, in: db)
        return log
    }

    /// Fixes a logged routine: who, when, how long and the details. The routine and
    /// the stars it earned stay as they were.
    func updateCareLog(id: CareLog.ID, _ draft: CareLogDraft, now: Date = .now) throws -> CareLog {
        let note = try CareRules.validatedNote(draft, now: now)
        return try writer.write { db in
            guard var log = try CareLog.fetchOne(db, id: id) else { throw CareValidationError.unknownLog }
            guard let routine = try CareRoutine.fetchOne(db, id: log.careRoutineId) else { throw CareValidationError.unknownRoutine }
            _ = try Self.household(of: routine, crediting: draft.people, in: db)
            // A log keeps the slot it was made for unless its new time lies in another
            // slot's window: then that time places it again.
            if log.occurredAt != draft.occurredAt, let slot = log.slot {
                let calendar = try Household.fetchOne(db, sql: """
                    SELECT household.* FROM household JOIN companion ON companion.householdId = household.id
                    WHERE companion.id = ?
                    """, arguments: [routine.companionId])?.calendar ?? .current
                let minute = CareLogic.minuteOfDay(draft.occurredAt, calendar: calendar)
                if CareLogic.slot(forMinute: minute, intended: slot, in: routine.effectiveWindows) != slot { log.slot = nil }
            }
            log.occurredAt = draft.occurredAt
            log.apply(draft, note: note, routine: routine)
            try log.update(db)
            // Only who changed: a person still on it keeps their row untouched, so a fixed
            // time sends no person rows at all, and a row is never deleted and inserted
            // again under the same id in one write (docs/design/companion-care.md).
            let wanted = Set(draft.people)
            let current = try CareLogPerson.filter(Column("careLogId") == id).fetchAll(db)
            for row in current where !wanted.contains(row.personId) {
                _ = try row.delete(db)
            }
            let kept = Set(current.map(\.personId))
            try Self.replacePeople(of: id, with: draft.people.filter { !kept.contains($0) }, in: db)
            try Self.writeTicks(draft.options, of: id, routineId: routine.id, in: db)
            return log
        }
    }

    /// The routine's household, once everyone credited is checked to live there: adding,
    /// fixing or joining a log never credits someone from another household (journey A5),
    /// whichever household the device is showing.
    private static func household(of routine: CareRoutine, crediting people: [Person.ID], in db: Database) throws -> Household.ID {
        guard let householdId = try Household.ID.fetchOne(db, sql: "SELECT householdId FROM companion WHERE id = ?", arguments: [routine.companionId]) else {
            throw CareValidationError.unknownRoutine
        }
        let residents = try Set(Person.ID.fetchAll(db, sql: "SELECT id FROM person WHERE householdId = ?", arguments: [householdId]))
        guard people.allSatisfy(residents.contains) else { throw CareValidationError.notInHousehold }
        return householdId
    }

    private static func replacePeople(of logId: CareLog.ID, with people: [Person.ID], in db: Database) throws {
        var seen = Set<Person.ID>()
        for personId in people where seen.insert(personId).inserted {
            try CareLogPerson(careLogId: logId, personId: personId).upsert(db)
        }
    }

    func deleteCareLog(id: CareLog.ID) throws {
        try writer.write { db in
            _ = try CareLog.deleteOne(db, id: id)
        }
    }

    /// Persists a new companion order, given ids in display order.
    func reorderCompanions(householdId: Household.ID, ids: [Companion.ID]) throws {
        try writer.write { db in
            for (index, id) in ids.enumerated() {
                try db.execute(
                    sql: "UPDATE companion SET sortOrder = ? WHERE id = ? AND householdId = ?",
                    arguments: [index, id, householdId]
                )
            }
        }
    }
}

// MARK: - Photos

/// Companion photos are small: a face in a circle never needs more.
enum CompanionPhotos {
    static let maxPoints: CGFloat = 800

    /// Picked image data as a JPEG no larger than `maxPoints` on its long side.
    /// Safe to call off the main actor.
    static func prepared(_ data: Data) throws -> Data {
        guard let image = UIImage(data: data) else { throw CocoaError(.fileReadCorruptFile) }
        let scale = min(1, maxPoints / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let jpeg = resized.jpegData(compressionQuality: 0.85) else { throw CocoaError(.fileWriteUnknown) }
        return jpeg
    }
}
