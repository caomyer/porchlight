import Foundation
import Testing
@testable import Porchlight

/// What each topic of the wall's Settings says on its line in the list
/// (docs/proposals/wall-settings.html, "A row says its state").
@Suite("Settings: what each topic's line says")
struct SettingsSummaryTests {
    @Test("Every topic is in the list once, under a heading or none")
    func groups() {
        let listed = SettingsTopic.groups.flatMap(\.topics)
        #expect(listed.count == SettingsTopic.allCases.count)
        #expect(Set(listed) == Set(SettingsTopic.allCases))
        #expect(SettingsTopic.groups.first?.title == nil, "the household and its sync come first, unheaded")
    }

    @Test("The household's topic carries its name, and this device's its kind")
    func titles() {
        #expect(SettingsTopic.household.title(household: "The Lake House", device: "iPad") == "The Lake House")
        #expect(SettingsTopic.household.title(household: nil, device: "iPad") == "Household")
        #expect(SettingsTopic.thisDevice.title(household: nil, device: "iPad") == "This iPad")
        #expect(SettingsTopic.chores.title(household: nil, device: "iPad") == "Pitch in and Glow")
    }

    @Test("Companions: nobody, one with its routines, two by name, more counted")
    func companions() {
        #expect(SettingsSummary.companions([], routinesOfTheOnlyOne: 0) == "None yet")
        #expect(SettingsSummary.companions(["Yo-Yo"], routinesOfTheOnlyOne: 2) == "Yo-Yo · 2 routines")
        #expect(SettingsSummary.companions(["Yo-Yo"], routinesOfTheOnlyOne: 1) == "Yo-Yo · 1 routine")
        #expect(SettingsSummary.companions(["Yo-Yo", "Miso"], routinesOfTheOnlyOne: 2) == "Yo-Yo and Miso")
        #expect(SettingsSummary.companions(["Yo-Yo", "Miso", "Fern", "Basil"], routinesOfTheOnlyOne: 2) == "Yo-Yo, Miso and 2 more")
    }

    @Test("Food, chores and lists count in words that agree with their numbers")
    func counts() {
        #expect(SettingsSummary.food(isOn: true, meals: 3) == "On · 3 meals")
        #expect(SettingsSummary.food(isOn: true, meals: 1) == "On · 1 meal")
        #expect(SettingsSummary.food(isOn: false, meals: 3) == "Off")
        #expect(SettingsSummary.chores(9, rewards: 3) == "9 chores · 3 rewards")
        #expect(SettingsSummary.chores(1, rewards: 1) == "1 chore · 1 reward")
        #expect(SettingsSummary.lists([]) == "None yet")
        #expect(SettingsSummary.lists(["Groceries"]) == "Groceries")
        #expect(SettingsSummary.lists(["Groceries", "House"]) == "Groceries · House")
        #expect(SettingsSummary.lists(["Groceries", "House", "Trip", "Gifts"]) == "Groceries, House and 2 more")
    }

    @Test("Calendars say how many show, or that access hasn't been given")
    func calendars() {
        #expect(SettingsSummary.calendars(allowed: false, shown: 4) == "Not allowed yet")
        #expect(SettingsSummary.calendars(allowed: true, shown: 0) == "None shown")
        #expect(SettingsSummary.calendars(allowed: true, shown: 5) == "5 shown")
    }

    @Test("The photo frame: when it starts and when it dims, or that it never starts")
    func photoFrame() {
        #expect(SettingsSummary.photoFrame(idleMinutes: 5, dims: true, nightStart: 22 * 60) == "After 5 min · dims 10 PM")
        #expect(SettingsSummary.photoFrame(idleMinutes: 10, dims: false, nightStart: 22 * 60) == "After 10 min")
        #expect(SettingsSummary.photoFrame(idleMinutes: 0, dims: true, nightStart: 22 * 60) == "Never starts")
        #expect(SettingsSummary.hour(0) == "12 AM")
        #expect(SettingsSummary.hour(6 * 60 + 30) == "6:30 AM")
        #expect(SettingsSummary.hour(12 * 60 + 5) == "12:05 PM")
        #expect(SettingsSummary.hour(21 * 60) == "9 PM")
    }

    @Test("This device: how it is used and whether it stays awake")
    func thisDevice() {
        #expect(SettingsSummary.thisDevice(sharedScreen: true, keepsAwake: true) == "Shared screen · stays awake")
        #expect(SettingsSummary.thisDevice(sharedScreen: false, keepsAwake: false) == "Just me · sleeps as usual")
    }

    @Test("Sync in a few words: off names the device, trouble says what kind")
    func sync() {
        #expect(SyncStatus.off(.switchedOff).short(device: "iPad") == "Off · only on this iPad")
        #expect(SyncStatus.upToDate(lastSynced: nil).short(device: "iPad") == "On · up to date")
        #expect(SyncStatus.iCloudFull.short(device: "iPad") == "Paused · iCloud is full")
        #expect(SyncStatus.notAccepted(count: 1).short(device: "iPad") == "1 change waiting")
        #expect(SyncStatus.notAccepted(count: 3).short(device: "iPad") == "3 changes waiting")
        #expect(SyncStatus.needsDecision(.restoredCopy).short(device: "iPad") == "Needs a choice")
        #expect(SyncStatus.account(.restricted).short(device: "iPad") == "iCloud isn't allowed here")
    }

    @Test("The photo frame's waits: the five offered, and a saved one that is none of them")
    func idle() {
        #expect(IdleChoice.all(including: 10) == [0, 2, 5, 10, 30])
        #expect(IdleChoice.all(including: 15) == [0, 2, 5, 10, 15, 30])
        #expect(IdleChoice.label(0) == "Never")
        #expect(IdleChoice.label(30) == "30 min")
    }
}
