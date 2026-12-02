import SwiftUI

/// Settings › the household (journeys A3 and D2): its name and where it lives, everyone in
/// it with how they use Porchlight, and the two ways in, an invite or a code to scan.
///
/// There is one list of people. A person's row opens their sheet: name, colour, their own
/// devices (which the owner can remove) and leaving the household.
struct FamilySection: View {
    /// Opens the iCloud sync topic, when sync being off is what stops inviting.
    var showSync: () -> Void = {}

    @Environment(AppModel.self) private var model
    @Environment(HouseholdSharingModel.self) private var sharing
    @Environment(DeviceSettings.self) private var device
    @Environment(SyncController.self) private var sync

    @State private var sheet: FamilySheet?
    @State private var invite: HouseholdInvite?
    @State private var failure: String?

    private var roster: FamilyRoster {
        FamilyRoster(
            snapshot: model.snapshot, members: sharing.members, thisDevice: model.thisDeviceId,
            thisUserName: sync.userName ?? sharing.userName, onSharedScreen: device.role == .sharedScreen
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            nameCard
            people
            ways
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("family-settings")
        .wallSheet(item: $sheet, width: sheet?.width ?? 560) { sheet in
            switch sheet {
            case .code: JoinCodeWallSheet()
            case let .remove(row): RemoveDevicesSheet(row: row)
            case .rename: RenameHouseholdSheet()
            case let .person(row):
                PersonSheet(row: row, canLeave: model.people.count > 1) { present(.remove($0)) }
            }
        }
        .sheet(item: $invite) { InviteSheet(invite: $0, onDone: { invite = nil }) }
    }

    private var nameCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(showsDivider: false) {
                tile("🏡")
                VStack(alignment: .leading, spacing: 2) {
                    Text("Household name").font(.body(16, weight: 700))
                    if let household = model.household {
                        Text("\(household.name) · \(home.whereText(device: device.model))")
                            .font(.body(13.5, weight: 600))
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("household-home")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button("Rename") { present(.rename) }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier("rename-household")
            }
        }
        .card(padding: 6)
    }

    private var people: some View {
        let rows = roster.rows
        let screens = roster.sharedScreens
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel("People")
                Spacer()
                Text(roster.summary)
                    .font(.body(13, weight: 700))
                    .foregroundStyle(Theme.muted)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rows) { row in
                    FamilyRowView(row: row) { present(.person(row)) }
                }
                ForEach(screens) { screen in
                    SettingsRow {
                        tile("🖼️")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(screen.name).font(.body(16, weight: 700))
                            Text("Shared screen · asks who did it")
                                .font(.body(13.5, weight: 600))
                                .foregroundStyle(Theme.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                Button { present(.person(nil)) } label: {
                    SettingsRow(showsDivider: false) {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 40, height: 40)
                            .background(Theme.surface2, in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Add someone")
                                .font(.body(16, weight: 700))
                                .foregroundStyle(Theme.accent)
                            Text("A name and a color. Invite their phone after, or not at all.")
                                .font(.body(13.5, weight: 600))
                                .foregroundStyle(Theme.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("add-person")
            }
            .card(padding: 6)
        }
    }

    /// Where a join code can be shown, and whether this device may add people at all.
    private var codeAvailability: JoinCodeAvailability {
        .decide(
            isOwner: sharing.members.isOwner, supportsSeats: sharing.service.supportsJoinSeats,
            ownerName: sharing.ownerName(people: model.everyone, devices: model.devices)
        )
    }

    /// The two ways a phone gets in, and what stops them when something does.
    private var ways: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel("Phones")
            VStack(alignment: .leading, spacing: 12) {
                PublicLinkNotice()
                // Only the owner can add people to the share; a member's device says so.
                if sharing.members.isOwner {
                    HStack(spacing: 12) {
                        Button("Invite someone", action: openInvite)
                            .buttonStyle(PrimaryButtonStyle())
                            .accessibilityIdentifier("invite")
                        if codeAvailability == .available {
                            Button("Show a code to join") { present(.code) }
                                .buttonStyle(SecondaryButtonStyle())
                                .accessibilityIdentifier("show-code")
                        }
                    }
                    .disabled(blocker != nil)
                }
                if case let .elsewhere(text) = codeAvailability {
                    JoinCodeElsewhere(text: text)
                }
                if let reason = blocker ?? failure {
                    HStack(spacing: 10) {
                        Text(reason)
                            .font(.body(14, weight: 600))
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("invite-blocker")
                        if blocker != nil && home.turnsOnWithTheSwitch {
                            Button("Go to iCloud sync", action: showSync)
                                .font(.body(14, weight: 700))
                                .foregroundStyle(Theme.accent)
                                .frame(minHeight: 44)
                                .accessibilityIdentifier("go-to-sync")
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(padding: 16)
        }
    }

    private func tile(_ emoji: String) -> some View {
        Text(emoji)
            .font(.system(size: 18))
            .frame(width: 40, height: 40)
            .background(Theme.surface2, in: Circle())
            .accessibilityHidden(true)
    }

    /// Where the household lives now, from sync's state and the share.
    private var home: HouseholdHome {
        HouseholdHome.from(
            sync.status, isOwner: sharing.members.isOwner,
            ownerName: sharing.ownerName(people: model.everyone, devices: model.devices),
            onSharedScreen: device.role == .sharedScreen
        )
    }

    /// Why inviting can't work now: sync's state first, then the sharing itself.
    private var blocker: String? {
        home.inviteBlocker(device: device.model) ?? sharing.unavailableReason
    }

    private func present(_ sheet: FamilySheet) {
        withoutAnimation { self.sheet = sheet }
    }

    private func openInvite() {
        guard let household = model.household else { return }
        failure = nil
        Task {
            do {
                invite = try await sharing.service.invite(household)
            } catch {
                failure = error.userMessage
            }
        }
    }
}

private enum FamilySheet: Identifiable {
    case code
    case remove(FamilyRoster.Row)
    case rename
    /// A person's sheet; nil is someone new.
    case person(FamilyRoster.Row?)

    var id: String {
        switch self {
        case .code: "code"
        case let .remove(row): "remove-\(row.id)"
        case .rename: "rename"
        case let .person(row): "person-\(row?.id ?? "new")"
        }
    }

    var width: CGFloat {
        switch self {
        case .code, .rename: 520
        case .remove, .person: 560
        }
    }
}

/// Someone on the household's list: avatar, name, how they use Porchlight, and a status
/// pill. The whole row opens their sheet.
private struct FamilyRowView: View {
    let row: FamilyRoster.Row
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            SettingsRow {
                Group {
                    if let person = row.person {
                        Avatar(person: person, size: 40)
                    } else {
                        Image(systemName: "envelope")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 40, height: 40)
                            .background(Theme.surface2, in: Circle())
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title)
                        .font(.body(16, weight: 700))
                        .foregroundStyle(Theme.ink)
                    Text(row.detail)
                        .font(.body(13.5, weight: 600))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                FamilyStatePill(state: row.state)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens \(row.title.possessive) name, color and devices")
        .accessibilityIdentifier("family-\(row.title)")
    }
}

/// "Joined", "Invited", "No phone".
struct FamilyStatePill: View {
    let state: FamilyRoster.Row.State

    var body: some View {
        let (text, ink, fill): (String, Color, Color) = switch state {
        case .joined: ("Joined", Theme.goodInk, Theme.goodSoft)
        case .invited: ("Invited", Theme.accent, Theme.accentSoft)
        case .noPhone: ("No phone", Theme.muted, Theme.surface2)
        }
        Text(text)
            .font(.body(13, weight: 800))
            .foregroundStyle(ink)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(fill, in: Capsule())
            .fixedSize()
    }
}

/// The household's name, changed in a sheet so the page shows it as plain text.
private struct RenameHouseholdSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.closeWallSheet) private var close
    @State private var name = ""

    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Household name").font(.display(30))
            TextField("Household name", text: $name)
                .font(.body(18, weight: 600))
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
                .onSubmit(save)
                .fieldStyle()
                .accessibilityIdentifier("household-name")
            Text("It shows on every device in the household.")
                .font(.body(14, weight: 600))
                .foregroundStyle(Theme.muted)
            HStack(spacing: 12) {
                Button("Save", action: save)
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(trimmed.isEmpty)
                    .accessibilityIdentifier("save-household-name")
                Button("Cancel") { close() }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .onAppear { name = model.household?.name ?? "" }
    }

    private func save() {
        guard !trimmed.isEmpty else { return }
        if trimmed == model.household?.name || model.renameHousehold(to: trimmed) { close() }
    }
}

/// One person: their name and colour, their own devices, and leaving the household. With no
/// row it adds someone new. Compact enough to stay whole above the keyboard on the wall's
/// 834 pt height.
private struct PersonSheet: View {
    let row: FamilyRoster.Row?
    /// False for the last person, who can't be removed.
    let canLeave: Bool
    let removeDevices: (FamilyRoster.Row) -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.closeWallSheet) private var close
    @State private var name = ""
    @State private var color = PersonColor.blue
    @State private var confirmingLeave = false

    private var person: Person? { row?.person }
    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Avatar(initial: trimmed.first.map { String($0).uppercased() } ?? "?", color: color.color, size: 44)
                Text(row == nil ? "Someone new" : (trimmed.isEmpty ? row?.title ?? "" : trimmed))
                    .font(.display(30))
                    .lineLimit(1)
            }
            if row == nil || person != nil {
                TextField("Name", text: $name)
                    .font(.body(18, weight: 600))
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
                    .onSubmit(save)
                    .fieldStyle()
                    .accessibilityIdentifier("person-name")
                ColorChoice(selection: $color)
            }
            if let row { devices(row) }
            if confirmingLeave, let person {
                Text("Remove \(person.name) from the household? Their chores become anyone's and their rewards are put away. What they did stays in the history.")
                    .font(.body(15, weight: 600))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    Button("Remove \(person.name)") {
                        if model.removePerson(person) { close() }
                    }
                    .buttonStyle(DestructiveButtonStyle())
                    .accessibilityIdentifier("confirm-remove-person")
                    Button("Keep \(person.name)") { confirmingLeave = false }
                        .buttonStyle(SecondaryButtonStyle())
                }
            } else {
                HStack(spacing: 12) {
                    if row == nil || person != nil {
                        Button(row == nil ? "Add" : "Save", action: save)
                            .buttonStyle(PrimaryButtonStyle())
                            .disabled(trimmed.isEmpty)
                            .accessibilityIdentifier("save-person")
                        Button("Cancel") { close() }
                            .buttonStyle(SecondaryButtonStyle())
                    } else {
                        Button("Done") { close() }
                            .buttonStyle(PrimaryButtonStyle())
                    }
                    Spacer(minLength: 0)
                    if person != nil && canLeave {
                        Button("Remove from the household…") { confirmingLeave = true }
                            .font(.body(15, weight: 700))
                            .foregroundStyle(Theme.danger)
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("remove-person")
                    }
                }
            }
        }
        .onAppear {
            name = person?.name ?? ""
            color = person?.color ?? .suggested(for: model.people.count)
        }
    }

    /// How they use Porchlight, and for the owner a way to take their devices out.
    private func devices(_ row: FamilyRoster.Row) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.detail)
                    .font(.body(15, weight: 600))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if row.removable != nil {
                Button("Remove…") { removeDevices(row) }
                    .font(.body(14, weight: 700))
                    .foregroundStyle(Theme.accent)
                    .frame(minHeight: 44)
                    .accessibilityLabel("Remove \(row.title.possessive) devices")
            }
            FamilyStatePill(state: row.state)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Theme.surface2.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func save() {
        guard !trimmed.isEmpty else { return }
        let saved: Bool
        if let person {
            saved = (trimmed == person.name && color == person.color) || model.updatePerson(person, name: trimmed, color: color)
        } else {
            saved = model.addPerson(PersonDraft(name: trimmed, color: color))
        }
        if saved { close() }
    }
}

/// Settings › This iPad: its name and how it is used, with the sheet that changes them.
struct ThisDeviceCard: View {
    @Environment(AppModel.self) private var model
    @Environment(DeviceSettings.self) private var device
    @State private var changing: ChangingDevice?

    private struct ChangingDevice: Identifiable {
        let id = "this-device"
    }

    private var me: Person? {
        model.household.flatMap { device.me(in: $0.id) }.flatMap(model.people.person)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(showsDivider: false) {
                Image(systemName: "house")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 40, height: 40)
                    .background(Theme.surface2, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(device.name(me: me)).font(.body(16, weight: 700))
                    Text(roleText)
                        .font(.body(13.5, weight: 600))
                        .foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button("Change") { withoutAnimation { changing = ChangingDevice() } }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityLabel("Change this device's name and role")
                    .accessibilityIdentifier("change-this-device")
            }
        }
        .card(padding: 6)
        .wallSheet(item: $changing, width: 560) { _ in ThisDeviceSheet() }
    }

    private var roleText: String {
        switch device.role {
        case .sharedScreen: "Shared screen · asks who did it"
        case .personal: "Just me · credits \(me?.name ?? "its owner")"
        }
    }
}

/// The code to scan, on the wall (journey A3).
private struct JoinCodeWallSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.closeWallSheet) private var close

    var body: some View {
        let name = model.household?.name ?? "the household"
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                SectionLabel("Scan to join")
                Text("Join \(name)")
                    .font(.display(30))
                    .multilineTextAlignment(.center)
            }
            JoinCodeCard(size: 280)
            Text("Point an iPhone camera here. The first person who scans joins \(name), so show it only to family.")
                .font(.body(16, weight: 500))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("Done") { close() }
                .buttonStyle(PrimaryButtonStyle())
        }
        .frame(maxWidth: .infinity)
    }
}

/// "Remove Mia's iPhone?" (journey A6, the owner's side), worded once for the wall's sheet
/// and the phone's: what changes, and that the person and their history stay.
struct RemoveDevicesWords {
    let row: FamilyRoster.Row
    let householdName: String

    /// "Mia's iPhone", or "Mia's devices" for more than one.
    var what: String {
        row.devices.count == 1 ? row.devices[0].name : "\(row.title.possessive) devices"
    }

    /// "Mia · Mia's iPhone", over the title.
    var label: String { ([row.title] + row.devices.map(\.name)).joined(separator: " · ") }

    var title: String { "Remove \(what)?" }

    var body: String {
        "\(row.devices.count == 1 ? "It stops" : "They stop") seeing \(householdName). \(row.title) stays in the household with the same color and history, and can still pitch in on a shared screen. You can invite \(row.title) again any time."
    }

    static func failure(device: String) -> String {
        "Couldn't remove them. Check that this \(device) is online, then try again."
    }
}

/// The wall's sheet for removing someone's devices.
private struct RemoveDevicesSheet: View {
    let row: FamilyRoster.Row
    @Environment(AppModel.self) private var model
    @Environment(HouseholdSharingModel.self) private var sharing
    @Environment(\.closeWallSheet) private var close
    @State private var failure: String?
    @State private var isRemoving = false

    var body: some View {
        let words = RemoveDevicesWords(row: row, householdName: model.household?.name ?? "the household")
        VStack(alignment: .leading, spacing: 16) {
            SectionLabel(words.label)
            Text(words.title).font(.display(30))
            Text(words.body)
                .font(.body(16, weight: 500))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            if let failure {
                Text(failure).font(.body(14, weight: 600)).foregroundStyle(Theme.accent)
            }
            HStack(spacing: 12) {
                Button("Remove", action: remove)
                    .buttonStyle(DestructiveButtonStyle())
                    .disabled(isRemoving)
                Button("Cancel") { close() }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private func remove() {
        guard let household = model.household, let participant = row.removable else { return }
        isRemoving = true
        Task {
            do {
                try await sharing.remove(participant, from: household)
                close()
            } catch {
                failure = RemoveDevicesWords.failure(device: "iPad")
                isRemoving = false
            }
        }
    }
}

/// A primary button for an action that can't be undone, in the atlas's brick red.
struct DestructiveButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body(16, weight: 700))
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .padding(.vertical, 13)
            .background(Theme.danger, in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
    }
}

/// This device's name and how it is used (the role step of A1, from Settings).
private struct ThisDeviceSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(DeviceSettings.self) private var device
    @Environment(\.closeWallSheet) private var close
    @State private var name = ""
    @State private var role: DeviceRole = .sharedScreen

    private var me: Person? {
        model.household.flatMap { device.me(in: $0.id) }.flatMap(model.people.person)
    }

    /// Compact enough to stay whole above the keyboard on the wall's 834 pt height.
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("This \(device.model)")
                .font(.display(30))
                .accessibilityIdentifier("this-device-title")
            VStack(alignment: .leading, spacing: 6) {
                SectionLabel("Name")
                TextField(device.name(me: me), text: $name)
                    .font(.body(18, weight: 600))
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
                    .onSubmit(save)
                    .fieldStyle()
                    .accessibilityIdentifier("device-name")
            }
            VStack(alignment: .leading, spacing: 8) {
                SectionLabel("How it's used")
                DeviceRoleChoice(role: $role, model: device.model, compact: true)
            }
            HStack(spacing: 12) {
                Button("Save", action: save)
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("save-device")
                Button("Cancel") { close() }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .onAppear {
            name = device.customName ?? ""
            role = device.role
        }
    }

    private func save() {
        device.setName(name)
        device.setRole(role)
        close()
    }
}

/// "A shared screen" or "Just me" (journey A1's role step, also in Settings).
struct DeviceRoleChoice: View {
    @Binding var role: DeviceRole
    let model: String
    /// One line each, for a sheet.
    var compact = false

    var body: some View {
        VStack(spacing: compact ? 8 : 12) {
            option(.sharedScreen, emoji: "🖼️", title: "A shared screen",
                   detail: "On a wall or a counter. Anyone in the family can tap, so it asks who did something.")
            option(.personal, emoji: "🙋", title: "Just me",
                   detail: "Your own \(model). What you log is credited to you, like on your phone.")
        }
    }

    private func option(_ value: DeviceRole, emoji: String, title: String, detail: String) -> some View {
        let isOn = role == value
        return Button { role = value } label: {
            HStack(alignment: .top, spacing: 14) {
                Text(emoji).font(.system(size: compact ? 22 : 28)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.body(compact ? 16 : 19, weight: 700))
                    Text(detail)
                        .font(.body(compact ? 13.5 : 15, weight: 600))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, compact ? 14 : 18)
            .padding(.vertical, compact ? 11 : 18)
            .background(isOn ? Theme.accentSoft : Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(isOn ? Theme.accent : Theme.line, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("role-\(value.rawValue)")
    }
}
