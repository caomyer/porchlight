import Foundation

/// The wall's Settings, as a list of topics beside the one that is open
/// (docs/proposals/wall-settings.html). Each topic's line in the list says what is true
/// now, so most visits end at the list with nothing opened.
enum SettingsTopic: String, CaseIterable, Identifiable {
    case household, sync, calendars, companions, food, chores, lists, photoFrame, thisDevice

    var id: String { rawValue }

    /// The topics in the order the list shows them, under their headings; the first group
    /// has none.
    static let groups: [(title: String?, topics: [SettingsTopic])] = [
        (nil, [.household, .sync]),
        ("What the wall keeps", [.calendars, .companions, .food, .chores, .lists]),
        ("This device", [.photoFrame, .thisDevice]),
    ]

    var emoji: String {
        switch self {
        case .household: "🏡"
        case .sync: "☁️"
        case .calendars: "📅"
        case .companions: "🐾"
        case .food: "🍴"
        case .chores: "✅"
        case .lists: "📝"
        case .photoFrame: "🖼️"
        case .thisDevice: "📱"
        }
    }

    /// The topic's name, in the list and over its page. The household's is its own name.
    func title(household: String?, device: String) -> String {
        switch self {
        case .household: household ?? "Household"
        case .sync: "iCloud sync"
        case .calendars: "Calendars"
        case .companions: "Companions"
        case .food: "Food diary"
        case .chores: "Pitch in and Glow"
        case .lists: "Lists"
        case .photoFrame: "Photo frame"
        case .thisDevice: "This \(device)"
        }
    }
}

/// What each topic's line says. Pure, so every wording is tested without a screen
/// (`SettingsSummaryTests`).
enum SettingsSummary {
    /// "Yo-Yo · 2 routines", "Yo-Yo and Miso", "Yo-Yo, Miso and 2 more", "None yet".
    static func companions(_ names: [String], routinesOfTheOnlyOne: Int) -> String {
        switch names.count {
        case 0: "None yet"
        case 1: "\(names[0]) · \(routinesOfTheOnlyOne) \(routinesOfTheOnlyOne == 1 ? "routine" : "routines")"
        case 2: "\(names[0]) and \(names[1])"
        default: "\(names[0]), \(names[1]) and \(names.count - 2) more"
        }
    }

    /// "On · 3 meals", "Off".
    static func food(isOn: Bool, meals: Int) -> String {
        isOn ? "On · \(meals) \(meals == 1 ? "meal" : "meals")" : "Off"
    }

    /// "9 chores · 3 rewards".
    static func chores(_ chores: Int, rewards: Int) -> String {
        "\(chores) \(chores == 1 ? "chore" : "chores") · \(rewards) \(rewards == 1 ? "reward" : "rewards")"
    }

    /// "Groceries · To do", "Groceries, To do and 2 more", "None yet".
    static func lists(_ titles: [String]) -> String {
        switch titles.count {
        case 0: "None yet"
        case 1: titles[0]
        case 2: "\(titles[0]) · \(titles[1])"
        default: "\(titles[0]), \(titles[1]) and \(titles.count - 2) more"
        }
    }

    /// "3 shown", "None shown", "Not allowed yet".
    static func calendars(allowed: Bool, shown: Int) -> String {
        guard allowed else { return "Not allowed yet" }
        return shown == 0 ? "None shown" : "\(shown) shown"
    }

    /// "After 5 min · dims 10 PM", "After 5 min", "Never starts".
    static func photoFrame(idleMinutes: Int, dims: Bool, nightStart: Int) -> String {
        guard idleMinutes > 0 else { return "Never starts" }
        let after = "After \(idleMinutes) min"
        return dims ? "\(after) · dims \(hour(nightStart))" : after
    }

    /// "Shared screen · stays awake", "Just me · sleeps as usual".
    static func thisDevice(sharedScreen: Bool, keepsAwake: Bool) -> String {
        "\(sharedScreen ? "Shared screen" : "Just me") · \(keepsAwake ? "stays awake" : "sleeps as usual")"
    }

    /// "10 PM", "6:30 AM", from minutes after midnight.
    static func hour(_ minutes: Int) -> String {
        let hour24 = (minutes / 60) % 24, minute = minutes % 60
        let hour = hour24 % 12 == 0 ? 12 : hour24 % 12
        let half = hour24 < 12 ? "AM" : "PM"
        return minute == 0 ? "\(hour) \(half)" : "\(hour):\(minute < 10 ? "0" : "")\(minute) \(half)"
    }
}

extension SyncStatus {
    /// A few words for the list of topics; `summary` is the whole sentence on the page.
    func short(device: String) -> String {
        switch self {
        case .off: "Off · only on this \(device)"
        case .account(.signedOut), .account(.needsSignIn): "iCloud needs signing in"
        case .account(.restricted): "iCloud isn't allowed here"
        case .account(.couldNotCheck): "Can't check iCloud yet"
        case .upToDate: "On · up to date"
        case .notChecked: "On · checking"
        case .syncing: "On · syncing"
        case .waiting: "On · can't reach iCloud"
        case .iCloudFull: "Paused · iCloud is full"
        case let .notAccepted(count): "\(count) \(count == 1 ? "change" : "changes") waiting"
        case .needsDecision: "Needs a choice"
        }
    }
}
