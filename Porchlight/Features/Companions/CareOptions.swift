import Foundation
import GRDB

// Options a household adds to a routine's logs (docs/design/companion-care.md, "Options").
//
// A routine has a short list of options, each an emoji and a name, and a log ticks the ones
// that happened. Pee and Poo are the two a dog's walk starts with, and they stay where they
// have always been: which routines ask for them in `careRoutine.trackedFields`, and whether
// they happened in the log's own `pee` and `poo` columns. So no row written before this
// changes, and a device on an older build shows every walk as it did. The options a
// household adds are rows of two new tables. `CareTick` is the one shape everything above
// the database sees, built-in or added.

// MARK: - Records

/// An option a household added to a routine. Never deleted while its routine lives: one no
/// longer asked for is stopped, so the logs that ticked it still say what it was.
struct CareOption: Codable, Equatable, Identifiable, Sendable, FetchableRecord, PersistableRecord {
    typealias ID = Porchlight.ID<CareOption>

    var id: ID = .new()
    var careRoutineId: CareRoutine.ID
    var emoji: String
    var name: String
    var sortOrder: Int
    /// When the household stopped asking for it; nil while new logs offer it.
    var stoppedAt: Date?
    var createdAt: Date

    var isAsked: Bool { stoppedAt == nil }
}

/// An option ticked on a log.
struct CareLogOption: Codable, Equatable, Identifiable, Sendable, FetchableRecord, PersistableRecord {
    typealias ID = Porchlight.ID<CareLogOption>

    /// Derived from the log and the option, so ticking one twice (here and on another
    /// device) is one row.
    var id: ID
    var careLogId: CareLog.ID
    /// A plain id, not a foreign key: the option may arrive after the tick in a sync.
    var optionId: CareOption.ID

    init(careLogId: CareLog.ID, optionId: CareOption.ID) {
        id = Self.id(careLogId: careLogId, optionId: optionId)
        self.careLogId = careLogId
        self.optionId = optionId
    }

    static func id(careLogId: CareLog.ID, optionId: CareOption.ID) -> ID {
        .derived(careLogId.description, optionId.description)
    }
}

// MARK: - What a log can tick

/// Something a log can tick: Pee or Poo, or an option the household added.
struct CareTick: Hashable, Identifiable, Sendable {
    enum Key: Hashable, Sendable {
        case pee, poo
        case option(CareOption.ID)
    }

    var key: Key
    var emoji: String
    var name: String

    var id: Key { key }
    /// "💧 Pee", as a pill says it.
    var title: String { "\(emoji) \(name)" }

    static let pee = CareTick(key: .pee, emoji: "💧", name: "Pee")
    static let poo = CareTick(key: .poo, emoji: "💩", name: "Poo")

    init(key: Key, emoji: String, name: String) {
        self.key = key
        self.emoji = emoji
        self.name = name
    }

    init(_ option: CareOption) {
        self.init(key: .option(option.id), emoji: option.emoji, name: option.name)
    }

    /// The built-in ticks a routine asks for, Pee before Poo.
    static func builtIn(for routine: CareRoutine) -> [CareTick] {
        (routine.tracks(.pee) ? [pee] : []) + (routine.tracks(.poo) ? [poo] : [])
    }

    /// What a routine's new logs offer: its built-in ticks, then the options the household
    /// added and still asks for, in the order they were added.
    static func asked(by routine: CareRoutine, options: [CareOption]) -> [CareTick] {
        builtIn(for: routine) + options
            .filter { $0.careRoutineId == routine.id && $0.isAsked }
            .sorted { ($0.sortOrder, $0.createdAt, $0.id.description) < ($1.sortOrder, $1.createdAt, $1.id.description) }
            .map(CareTick.init)
    }

    /// "💧💩🩹", or "💧 💩 🩹" spaced for a line of its own.
    static func emoji(_ ticks: [CareTick], spaced: Bool = false) -> String {
        ticks.map(\.emoji).joined(separator: spaced ? " " : "")
    }
}

extension CareEntry {
    /// What this log ticked: Pee and Poo first, then the household's options in their order.
    /// An option the household stopped asking for still shows on the logs that have it.
    var ticks: [CareTick] {
        (log.pee == true ? [.pee] : []) + (log.poo == true ? [.poo] : []) + options.map(CareTick.init)
    }

    /// Whether anything about how it went was written down, which a log from one tap, a
    /// widget or Siri never has. Only these say what a routine's logs usually tick.
    var hasDetails: Bool {
        log.pee != nil || log.poo != nil || log.durationMinutes != nil || log.vibe != nil || !options.isEmpty
    }
}

extension CompanionSnapshot {
    /// What a routine's new logs offer to tick.
    func asked(by routine: CareRoutine) -> [CareTick] {
        CareTick.asked(by: routine, options: options)
    }

    /// The options a household added to a routine and still asks for, in order.
    func options(of routineId: CareRoutine.ID) -> [CareOption] {
        options.filter { $0.careRoutineId == routineId && $0.isAsked }
            .sorted { ($0.sortOrder, $0.createdAt, $0.id.description) < ($1.sortOrder, $1.createdAt, $1.id.description) }
    }
}

// MARK: - Editing

/// An option as edited with its routine. Pee and Poo are in the same list: on the screen an
/// option is an option, and only saving knows which two live in the routine itself.
struct CareOptionDraft: Equatable, Identifiable, Sendable {
    /// Stable identity for lists while editing; not stored.
    var id = UUID()
    var key: CareTick.Key?
    var emoji: String
    var name: String

    init(emoji: String, name: String) {
        self.emoji = emoji
        self.name = name
    }

    init(_ tick: CareTick) {
        key = tick.key
        emoji = tick.emoji
        name = tick.name
        // Pee and Poo are made anew each time the list is read, so they keep one identity.
        switch tick.key {
        case .pee: id = UUID(uuidString: "00000000-0000-0000-0000-0000000000A1") ?? id
        case .poo: id = UUID(uuidString: "00000000-0000-0000-0000-0000000000A2") ?? id
        case .option: break
        }
    }

    var title: String { "\(emoji) \(name)" }
}

enum CareOptionRules {
    /// The most a routine asks for, Pee and Poo included: a row to glance at, not a form.
    static let limit = 6
    static let nameLimit = 20

    enum Problem: Error, Equatable, LocalizedError {
        case noName
        case nameTooLong
        case noEmoji
        case taken(String)
        case full

        var errorDescription: String? {
            switch self {
            case .noName: "Give it a name first."
            case .nameTooLong: "Keep the name to \(nameLimit) letters."
            case .noEmoji: "Give it an emoji: it is what the diary shows."
            case let .taken(name): "This routine already has \(name)."
            case .full: "\(limit) is the most a routine asks for. Remove one to add another."
            }
        }
    }

    /// The option to add to `existing`, cleaned up: its emoji is the first one typed, and
    /// "pee" or "poo" by name is the built-in one, however it was typed.
    static func adding(emoji: String, name: String, to existing: [CareOptionDraft]) throws -> CareOptionDraft {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw Problem.noName }
        guard name.count <= nameLimit else { throw Problem.nameTooLong }
        guard existing.count < limit else { throw Problem.full }
        if let taken = existing.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            throw Problem.taken(taken.name)
        }
        for builtIn in [CareTick.pee, .poo] where builtIn.name.caseInsensitiveCompare(name) == .orderedSame {
            return CareOptionDraft(builtIn)
        }
        guard let first = emoji.trimmingCharacters(in: .whitespacesAndNewlines).first else { throw Problem.noEmoji }
        return CareOptionDraft(emoji: String(first), name: name)
    }

    /// The options to store for a routine, checked again where they are written.
    static func validated(_ drafts: [CareOptionDraft]) throws -> [CareOptionDraft] {
        var kept: [CareOptionDraft] = []
        for draft in drafts {
            var cleaned = try adding(emoji: draft.emoji, name: draft.name, to: kept)
            // Pee and Poo by name are the built-in ones; anything else keeps its own row.
            if cleaned.key == nil { cleaned.key = draft.key.flatMap { if case .option = $0 { $0 } else { nil } } }
            cleaned.id = draft.id
            kept.append(cleaned)
        }
        return kept
    }
}

// MARK: - Migration

extension AppDatabase {
    static let careOptionMigration = "companions v5: options a household adds to a routine's logs"

    /// Adds the two option tables. It writes no rows: Pee and Poo stay in the columns they
    /// have (docs/design/sync-icloud.md, "Data changes after sync is on").
    static func registerCareOptionMigrations(_ migrator: inout DatabaseMigrator) {
        migrator.registerMigration(careOptionMigration) { db in
            for table in SyncSchema.careOptionTables {
                try db.execute(sql: "CREATE TABLE \"\(table.name)\" (\(table.columns)) STRICT")
            }
            try db.execute(sql: """
                CREATE INDEX "careOption_on_careRoutineId" ON "careOption"("careRoutineId");
                CREATE INDEX "careLogOption_on_careLogId" ON "careLogOption"("careLogId");
                CREATE INDEX "careLogOption_on_optionId" ON "careLogOption"("optionId");
                """)
        }
    }
}
