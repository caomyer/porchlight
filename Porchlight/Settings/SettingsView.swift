import SwiftUI

/// The wall's Settings: a list of topics on the left, each saying what is true now, and the
/// one that is open on the right (docs/proposals/wall-settings.html). Each feature owns its
/// topic's page; this owns the list, which topic is open, and what each line says.
///
/// Things are read first and changed on a tap: a name, a colour or a list's title is plain
/// text until its sheet opens, so a page for rare changes never looks like a form.
struct SettingsView: View {
    /// Opens on the household, as "Invite phones now" at the end of setup does.
    var focusFamily = false

    @Environment(AppModel.self) private var model
    @Environment(SyncController.self) private var sync
    @Environment(HouseholdSharingModel.self) private var sharing
    @Environment(DeviceSettings.self) private var device
    @Environment(CalendarStore.self) private var calendars
    @Environment(CompanionStore.self) private var companions
    @Environment(FoodStore.self) private var food
    @Environment(HomeStore.self) private var home

    @AppStorage(DisplaySettings.keepAwakeKey) private var keepAwake = true
    @AppStorage(DisplaySettings.ambientMinutesKey) private var ambientMinutes = DisplaySettings.defaultAmbientMinutes
    @AppStorage(AmbientSettings.nightEnabledKey) private var nightEnabled = true
    @AppStorage(AmbientSettings.nightStartKey) private var nightStart = NightWindow.default.start

    @State private var topic = SettingsView.startTopic

    /// The list's width; the page takes the rest.
    static let listWidth: CGFloat = 300
    /// The page's one column, the same for every topic so edges line up.
    static let pageWidth: CGFloat = 640

    var body: some View {
        HStack(spacing: 0) {
            list
                .frame(width: Self.listWidth)
            Rectangle().fill(Theme.line).frame(width: 1).ignoresSafeArea(.container, edges: .vertical)
            page
        }
        .onAppear { if focusFamily { topic = .household } }
    }

    // MARK: The list

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Settings")
                    .font(.display(34))
                    .padding(.leading, 8)
                    .padding(.bottom, 2)
                ForEach(Array(SettingsTopic.groups.enumerated()), id: \.offset) { _, group in
                    VStack(alignment: .leading, spacing: 2) {
                        if let title = group.title {
                            SectionLabel(title == "This device" ? "This \(device.model)" : title)
                                .padding(.horizontal, 8)
                                .padding(.bottom, 4)
                        }
                        ForEach(group.topics) { topic in
                            row(topic)
                        }
                    }
                }
                // Which build this wall runs, quietly, last.
                Text(AppVersion.text)
                    .font(.body(12, weight: 600))
                    .foregroundStyle(Theme.muted)
                    .textSelection(.enabled)
                    .padding(.horizontal, 8)
                    .accessibilityIdentifier("app-version")
            }
            .padding(.leading, Theme.pagePadding)
            .padding(.trailing, 14)
            .padding(.vertical, Theme.pagePadding + 4)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func row(_ item: SettingsTopic) -> some View {
        let isOpen = item == topic
        let flagged = item == .sync && sync.needsAttention
        return Button {
            withoutAnimation { topic = item }
        } label: {
            HStack(spacing: 10) {
                Text(item.emoji)
                    .font(.system(size: 17))
                    .frame(width: 34, height: 34)
                    .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title(item))
                        .font(.body(15, weight: 700))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text(summary(item))
                        .font(.body(12.5, weight: 600))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if flagged {
                    Circle().fill(Theme.warn).frame(width: 9, height: 9).accessibilityHidden(true)
                }
            }
            .padding(8)
            .frame(minHeight: 54)
            .background {
                if isOpen { SurfaceShape(cornerRadius: 14, elevation: 0.7) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title(item))
        .accessibilityValue(flagged ? "\(summary(item)). Needs a look" : summary(item))
        .accessibilityAddTraits(isOpen ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("settings-topic-\(item.rawValue)")
    }

    private func title(_ item: SettingsTopic) -> String {
        item.title(household: model.household?.name, device: device.model)
    }

    private func summary(_ item: SettingsTopic) -> String {
        switch item {
        case .household:
            FamilyRoster(
                snapshot: model.snapshot, members: sharing.members, thisDevice: model.thisDeviceId,
                thisUserName: sync.userName ?? sharing.userName, onSharedScreen: device.role == .sharedScreen
            ).summary
        case .sync:
            sync.status.short(device: device.model)
        case .calendars:
            SettingsSummary.calendars(allowed: calendars.access == .granted, shown: calendars.mappings.filter(\.source.isShown).count)
        case .companions:
            SettingsSummary.companions(
                companions.snapshot.companions.map(\.name),
                routinesOfTheOnlyOne: companions.snapshot.companions.first.map { companions.snapshot.routines(of: $0.id).count } ?? 0
            )
        case .food:
            SettingsSummary.food(isOn: food.isEnabled, meals: food.slots.count)
        case .chores:
            SettingsSummary.chores(home.activeChores.count, rewards: home.snapshot.rewards.filter { !$0.archived }.count)
        case .lists:
            SettingsSummary.lists(home.snapshot.lists.map(\.title))
        case .photoFrame:
            SettingsSummary.photoFrame(idleMinutes: ambientMinutes, dims: nightEnabled, nightStart: nightStart)
        case .thisDevice:
            SettingsSummary.thisDevice(sharedScreen: device.role == .sharedScreen, keepsAwake: keepAwake)
        }
    }

    // MARK: The open topic

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(title(topic))
                    .font(.display(30))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("settings-page-title")
                content
                if let error = model.lastError {
                    Text(error)
                        .font(.body(14, weight: 600))
                        .foregroundStyle(Theme.accent)
                }
            }
            .frame(maxWidth: Self.pageWidth, alignment: .leading)
            .padding(.horizontal, Theme.pagePadding + 8)
            .padding(.vertical, Theme.pagePadding + 4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.basedOnSize)
        // A topic starts at its top, whatever the one before it was scrolled to.
        .id(topic)
    }

    @ViewBuilder private var content: some View {
        switch topic {
        case .household: FamilySection(showSync: { withoutAnimation { topic = .sync } })
        case .sync: SyncSettingsSection()
        case .calendars: CalendarSettingsSection()
        case .companions: CompanionSettingsSection()
        case .food: FoodSettingsSection()
        case .chores: HomeSettingsSection(part: .choresAndRewards)
        case .lists: HomeSettingsSection(part: .lists)
        case .photoFrame: HomeSettingsSection(part: .photoFrame)
        case .thisDevice: ThisDeviceSection()
        }
    }

    /// `-settingsTopic photoFrame` opens a topic at launch, for screenshots; a person taps it.
    private static var startTopic: SettingsTopic {
        #if DEBUG
        if let name = UserDefaults.standard.string(forKey: "settingsTopic"), let topic = SettingsTopic(rawValue: name) { return topic }
        #endif
        return .household
    }
}

/// Settings › This iPad: its name and role, and how the screen behaves.
struct ThisDeviceSection: View {
    @AppStorage(DisplaySettings.keepAwakeKey) private var keepAwake = true
    @AppStorage(WeatherStore.enabledKey) private var showWeather = true
    @Environment(WeatherStore.self) private var weather
    @Environment(DeviceSettings.self) private var device

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ThisDeviceCard()
            VStack(alignment: .leading, spacing: 0) {
                SettingsRow {
                    Toggle(isOn: $keepAwake) {
                        words("Keep the screen on", "The \(device.model) never sleeps while Porchlight is open.")
                    }
                    .tint(Theme.good)
                }
                SettingsRow(showsDivider: false) {
                    Toggle(isOn: $showWeather) {
                        words("Show local weather", "Uses an approximate location (about 1 km) for a forecast from Open-Meteo. No account needed.")
                    }
                    .tint(Theme.good)
                    .onChange(of: showWeather) { _, isOn in
                        if isOn { weather.start() } else { weather.stop() }
                    }
                }
            }
            .card(padding: 6)
            Text("To lock the \(device.model) to Porchlight, use Guided Access: triple-click the Home or top button.")
                .font(.body(13.5, weight: 600))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    private func words(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.body(17, weight: 600))
            Text(detail)
                .font(.body(14))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
