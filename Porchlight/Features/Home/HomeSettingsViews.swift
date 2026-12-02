import PhotosUI
import SwiftUI

private enum HomeSettingsSheet: Identifiable {
    case chore(Chore?)
    case reward(Reward?)
    case photos
    /// A list's name and kind; nil is a new one.
    case list(HomeList?)

    var id: String {
        switch self {
        case let .chore(chore): "chore-\(chore?.id.description ?? "new")"
        case let .reward(reward): "reward-\(reward?.id.description ?? "new")"
        case .photos: "photos"
        case let .list(list): "list-\(list?.id.description ?? "new")"
        }
    }

    var width: CGFloat {
        switch self {
        case .photos: 780
        case .list: 520
        case .chore, .reward: 640
        }
    }
}

/// Chores, rewards, lists, the photo frame and night hours, inside Settings.
struct HomeSettingsSection: View {
    /// Which of Settings' topics this is: each shows its own part.
    enum Part {
        case choresAndRewards, lists, photoFrame
    }

    let part: Part
    @State private var sheet: HomeSettingsSheet?

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            switch part {
            case .choresAndRewards:
                ChoresSettings(present: present)
                RewardsSettings(present: present)
            case .lists:
                ListsSettings(present: present)
            case .photoFrame:
                PhotoFrameSettings(managePhotos: { present(.photos) })
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .wallSheet(item: $sheet, width: sheet?.width ?? 640) { sheet in
            switch sheet {
            case let .chore(chore): ChoreEditor(chore: chore)
            case let .reward(reward): RewardEditor(reward: reward)
            case .photos: PhotoManager()
            case let .list(list): ListSheet(list: list)
            }
        }
    }

    private func present(_ sheet: HomeSettingsSheet) {
        withoutAnimation { self.sheet = sheet }
    }
}

/// A settings group: label with its accessory, then a card of rows. With no title (the
/// topic's own heading already says it) the card stands alone.
struct SettingsGroup<Content: View, Accessory: View>: View {
    var title: String?
    @ViewBuilder var accessory: () -> Accessory
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                HStack {
                    SectionLabel(title)
                    Spacer()
                    accessory()
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .card(padding: 6)
        }
    }
}

/// One row inside a settings card, with a hairline between rows.
struct SettingsRow<Content: View>: View {
    var showsDivider = true
    @ViewBuilder var content: () -> Content

    var body: some View {
        HStack(spacing: 12) { content() }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 56)
            .overlay(alignment: .bottom) {
                if showsDivider { Rectangle().fill(Theme.line).frame(height: 1).padding(.horizontal, 12) }
            }
    }
}

struct SmallButton: View {
    let title: String
    var symbol: String? = nil
    var role: ButtonRole? = nil
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            HStack(spacing: 5) {
                if let symbol { Image(systemName: symbol).font(.system(size: 12, weight: .bold)) }
                Text(title)
            }
        }
        .buttonStyle(SecondaryButtonStyle())
        .foregroundStyle(role == .destructive ? Theme.accent : Theme.ink)
    }
}

private struct EmptyRow: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.body(15))
            .foregroundStyle(Theme.muted)
            .padding(14)
    }
}

// MARK: - Chores

private struct ChoresSettings: View {
    @Environment(HomeStore.self) private var store
    let present: (HomeSettingsSheet) -> Void
    @State private var showArchived = false

    var body: some View {
        let active = store.activeChores
        let archived = store.snapshot.chores.filter(\.archived)
        SettingsGroup(title: "Chores") {
            SmallButton(title: "New chore", symbol: "plus") { present(.chore(nil)) }
        } content: {
            if active.isEmpty {
                EmptyRow(text: "No chores yet. They show up on the Chores board with a column for each person.")
            }
            ForEach(Array(active.enumerated()), id: \.element.id) { index, chore in
                ChoreSettingsRow(chore: chore, showsDivider: index < active.count - 1 || !archived.isEmpty) {
                    present(.chore(chore))
                }
            }
            if !archived.isEmpty {
                Button {
                    withAnimation { showArchived.toggle() }
                } label: {
                    HStack {
                        Text("Archived (\(archived.count))").font(.body(15, weight: 700))
                        Spacer()
                        Image(systemName: showArchived ? "chevron.up" : "chevron.down").font(.system(size: 13, weight: .bold))
                    }
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 12)
                    .frame(height: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if showArchived {
                    ForEach(Array(archived.enumerated()), id: \.element.id) { index, chore in
                        ChoreSettingsRow(chore: chore, showsDivider: index < archived.count - 1) { present(.chore(chore)) }
                            .opacity(0.7)
                    }
                }
            }
        }
    }
}

private struct ChoreSettingsRow: View {
    @Environment(HomeStore.self) private var store
    let chore: Chore
    let showsDivider: Bool
    let onEdit: () -> Void

    var body: some View {
        SettingsRow(showsDivider: showsDivider) {
            OwnerAvatar(owner: chore.owner, size: 32)
            Button(action: onEdit) {
                VStack(alignment: .leading, spacing: 2) {
                    Text([chore.emoji, chore.title].compactMap { $0 }.joined(separator: " "))
                        .font(.body(16, weight: 700))
                        .foregroundStyle(Theme.ink)
                    Text(details)
                        .font(.body(13, weight: 600))
                        .foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if chore.archived {
                SmallButton(title: "Restore") { store.setArchived(chore, false) }
                SmallButton(title: "Delete", role: .destructive) { store.delete(chore) }
            } else {
                // Archiving is in the editor, so a row offers one thing.
                SmallButton(title: "Edit", action: onEdit)
                    .accessibilityLabel("Edit \(chore.title)")
            }
        }
    }

    private var details: String {
        var parts = [ChoreSchedule.describe(chore, today: store.today, calendar: store.calendar)]
        if let time = chore.timeOfDay {
            parts.append(ChoreSchedule.timeText(time))
        } else if let hint = chore.timeHint {
            parts.append(hint)
        }
        parts.append("+\(chore.stars) \(chore.stars == 1 ? "star" : "stars")")
        return parts.joined(separator: " · ")
    }
}

// MARK: - Rewards

private struct RewardsSettings: View {
    @Environment(AppModel.self) private var model
    @Environment(HomeStore.self) private var store
    let present: (HomeSettingsSheet) -> Void

    var body: some View {
        let rewards = store.snapshot.rewards
        let board = store.board(people: model.people)
        let earned = Dictionary(
            board.columns.flatMap(\.rewards).map { ($0.id, $0.earned) },
            uniquingKeysWith: { first, _ in first }
        )
        SettingsGroup(title: "Rewards") {
            SmallButton(title: "New reward", symbol: "plus") { present(.reward(nil)) }
        } content: {
            if rewards.isEmpty {
                EmptyRow(text: "Add a treat to earn stars toward, for one person or a shared goal for everyone.")
            }
            ForEach(Array(rewards.enumerated()), id: \.element.id) { index, reward in
                SettingsRow(showsDivider: index < rewards.count - 1) {
                    OwnerAvatar(owner: reward.owner, size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text([reward.emoji, reward.title].compactMap { $0 }.joined(separator: " "))
                            .font(.body(16, weight: 700))
                        Text(reward.archived
                            ? "Archived · \(reward.targetStars) stars"
                            : "\(earned[reward.id] ?? 0) of \(reward.targetStars) stars\(reward.isShared ? " together" : "")")
                            .font(.body(13, weight: 600))
                            .foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .opacity(reward.archived ? 0.7 : 1)
                    SmallButton(title: "Edit") { present(.reward(reward)) }
                    if reward.archived {
                        SmallButton(title: "Delete", role: .destructive) { store.delete(reward) }
                    }
                }
            }
        }
    }
}

// MARK: - Lists

/// The household's lists, each on a line that says what it holds. A list's name is plain
/// text here and is changed in its sheet, as a chore's is.
private struct ListsSettings: View {
    @Environment(HomeStore.self) private var store
    let present: (HomeSettingsSheet) -> Void

    var body: some View {
        let lists = store.snapshot.lists
        SettingsGroup(title: nil) {
            EmptyView()
        } content: {
            ForEach(lists) { list in
                SettingsRow {
                    Image(systemName: list.kind == .grocery ? "cart" : "checklist")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(list.title).font(.body(16, weight: 700))
                        Text(ListsSettings.detail(items: store.items(in: list).count, kind: list.kind))
                            .font(.body(13, weight: 600))
                            .foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    SmallButton(title: "Edit") { present(.list(list)) }
                        .accessibilityLabel("Edit \(list.title)")
                }
            }
            Button { present(.list(nil)) } label: {
                SettingsRow(showsDivider: false) {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 32)
                    Text("Add a list")
                        .font(.body(16, weight: 700))
                        .foregroundStyle(Theme.accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("new-list")
        }
    }

    /// "6 items · Grocery".
    static func detail(items: Int, kind: ListKind) -> String {
        "\(items) \(items == 1 ? "item" : "items") · \(kind == .grocery ? "Grocery" : "To-do")"
    }
}

/// A list's name and, for a new one, its kind; an existing list can be deleted here, after
/// one more tap that says what goes with it.
private struct ListSheet: View {
    let list: HomeList?
    @Environment(HomeStore.self) private var store
    @Environment(\.closeWallSheet) private var close
    @State private var title = ""
    @State private var kind = ListKind.todo
    @State private var confirmingDelete = false

    private var trimmed: String { title.trimmingCharacters(in: .whitespaces) }

    /// Compact enough to stay whole above the keyboard on the wall's 834 pt height.
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(list == nil ? "New list" : "Edit list").font(.display(30))
            TextField("List name", text: $title)
                .font(.body(18, weight: 600))
                .submitLabel(.done)
                .onSubmit(save)
                .fieldStyle()
                .accessibilityIdentifier("list-name")
            if list == nil {
                Picker("Kind", selection: $kind) {
                    ForEach(ListKind.allCases, id: \.self) { kind in
                        Text(kind == .grocery ? "Grocery" : "To-do").tag(kind)
                    }
                }
                .pickerStyle(.segmented)
            }
            if confirmingDelete, let list {
                Text(ListSheet.deleteQuestion(title: list.title, items: store.items(in: list).count))
                    .font(.body(15, weight: 600))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    Button("Delete list") {
                        store.delete(list)
                        close()
                    }
                    .buttonStyle(DestructiveButtonStyle())
                    .accessibilityIdentifier("confirm-delete-list")
                    Button("Keep it") { confirmingDelete = false }
                        .buttonStyle(SecondaryButtonStyle())
                }
            } else {
                HStack(spacing: 12) {
                    Button(list == nil ? "Add" : "Save", action: save)
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(trimmed.isEmpty)
                        .accessibilityIdentifier("save-list")
                    Button("Cancel") { close() }
                        .buttonStyle(SecondaryButtonStyle())
                    Spacer(minLength: 0)
                    if list != nil {
                        Button("Delete…") { confirmingDelete = true }
                            .font(.body(15, weight: 700))
                            .foregroundStyle(Theme.danger)
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("delete-list")
                    }
                }
            }
        }
        .onAppear {
            title = list?.title ?? ""
            kind = list?.kind ?? .todo
        }
    }

    /// "Delete Groceries and the 6 items on it? This can't be undone."
    static func deleteQuestion(title: String, items: Int) -> String {
        switch items {
        case 0: "Delete \(title)? It's empty. This can't be undone."
        case 1: "Delete \(title) and the 1 item on it? This can't be undone."
        default: "Delete \(title) and the \(items) items on it? This can't be undone."
        }
    }

    private func save() {
        guard !trimmed.isEmpty else { return }
        let saved = if let list { trimmed == list.title || store.rename(list, to: trimmed) } else { store.createList(title: trimmed, kind: kind) }
        if saved { close() }
    }
}

// MARK: - Photo frame

/// Settings > Photo frame: what the idle wall shows, the photos, and night hours.
private struct PhotoFrameSettings: View {
    var managePhotos: () -> Void

    @Environment(HomeStore.self) private var store
    /// Held here and written through, rather than read back with `@AppStorage`: with
    /// `@AppStorage` the picker sometimes showed the new choice while the rows under it
    /// still followed the old one (the photo list stayed under "Porch view").
    @State private var show = FrameShow(rawValue: UserDefaults.standard.string(forKey: AmbientSettings.showKey) ?? "") ?? .photos
    @AppStorage(DisplaySettings.ambientMinutesKey) private var ambientMinutes = DisplaySettings.defaultAmbientMinutes
    @AppStorage(AmbientSettings.nightEnabledKey) private var nightEnabled = true
    @AppStorage(AmbientSettings.nightStartKey) private var nightStart = NightWindow.default.start
    @AppStorage(AmbientSettings.nightEndKey) private var nightEnd = NightWindow.default.end

    var body: some View {
        SettingsGroup(title: nil) {
            EmptyView()
        } content: {
            idleRow
            divider
            showRow
            if show == .photos {
                divider
                photosRow
            }
            divider
            nightRow
        }
        .onChange(of: show) { _, value in
            UserDefaults.standard.set(value.rawValue, forKey: AmbientSettings.showKey)
        }
    }

    private var divider: some View {
        Rectangle().fill(Theme.line).frame(height: 1).padding(.horizontal, 12)
    }

    /// How long without a touch before the frame starts. Pills, so every choice shows.
    private var idleRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Start after")
                    .font(.body(17, weight: 600))
                Text("This long without a touch, and the wall shows the photo frame with the clock.")
                    .font(.body(14))
                    .foregroundStyle(Theme.muted)
            }
            Picker("Photo frame when idle", selection: $ambientMinutes) {
                ForEach(IdleChoice.all(including: ambientMinutes), id: \.self) { minutes in
                    Text(IdleChoice.label(minutes)).tag(minutes)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("idle-minutes")
        }
        .padding(12)
    }

    private var showRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Show")
                    .font(.body(17, weight: 600))
                Text("What the wall shows when nobody's using it.")
                    .font(.body(14))
                    .foregroundStyle(Theme.muted)
            }
            FrameShowPicker(selection: $show)
        }
        .padding(12)
    }

    private var photosRow: some View {
        let count = store.snapshot.photos.count
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(count == 0 ? "No photos yet" : "\(count) photo\(count == 1 ? "" : "s")")
                    .font(.body(17, weight: 600))
                    .accessibilityIdentifier("photoCount")
                Text(count == 0 ? "Add a few favorites. Meal photos from the food diary join in too." : "Plus meal photos from the food diary.")
                    .font(.body(14))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
            if count > 0 {
                Button("Manage", action: managePhotos)
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier("managePhotos")
            }
            AddPhotosButton()
        }
        .padding(12)
    }

    private var nightRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $nightEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Dim at night")
                        .font(.body(17, weight: 600))
                    Text("Between these hours the photo frame becomes a dim clock and the screen turns down.")
                        .font(.body(14))
                        .foregroundStyle(Theme.muted)
                }
            }
            .tint(Theme.good)
            if nightEnabled {
                HoursField(
                    start: $nightStart,
                    end: $nightEnd,
                    allowsNextDay: true,
                    startSuggestions: [21 * 60, 22 * 60, 23 * 60],
                    endSuggestions: [6 * 60, 7 * 60, 8 * 60],
                    accessibilityLabel: "Night",
                    identifier: "night"
                ) {
                    Text("From").font(.body(15, weight: 700))
                }
            }
        }
        .padding(12)
    }
}

/// Our photos or the porch view, as two big halves with a line on what each does.
private struct FrameShowPicker: View {
    @Binding var selection: FrameShow

    var body: some View {
        HStack(spacing: 3) {
            option(.photos, title: "Our photos", detail: "Shuffled, slow drift")
            option(.porchView, title: "Porch view", detail: "A quiet sky, follows the day")
        }
        .padding(3)
        .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func option(_ value: FrameShow, title: String, detail: String) -> some View {
        let isOn = selection == value
        return Button {
            withAnimation(.easeOut(duration: 0.15)) { selection = value }
        } label: {
            VStack(spacing: 2) {
                Text(title)
                    .font(.body(15, weight: 700))
                    .foregroundStyle(isOn ? Theme.ink : Theme.muted)
                Text(detail)
                    .font(.body(12, weight: 600))
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .background {
                if isOn {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.surface)
                        .shadow(color: .black.opacity(0.1), radius: 1.5, y: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("show-\(value.rawValue)")
    }
}

/// Picks photos from the iPad's library (up to 30 at a time) and adds them to the frame.
private struct AddPhotosButton: View {
    var title = "Add photos"

    @Environment(HomeStore.self) private var store
    @State private var picked: [PhotosPickerItem] = []
    @State private var importing = false

    var body: some View {
        // Read here, on the main actor: the picker's label closure isn't isolated to it.
        let isImporting = importing
        let title = title
        PhotosPicker(selection: $picked, maxSelectionCount: 30, matching: .images) {
            HStack(spacing: 6) {
                if isImporting {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "plus").font(.system(size: 12, weight: .bold))
                }
                Text(isImporting ? "Adding" : title)
            }
        }
        .buttonStyle(SecondaryButtonStyle())
        .disabled(importing)
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            Task { await importPicked(items) }
        }
    }

    private func importPicked(_ items: [PhotosPickerItem]) async {
        importing = true
        var datas: [Data] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self) {
                datas.append(data)
            }
        }
        await store.importPhotos(datas)
        picked = []
        importing = false
    }
}

/// Every photo in the frame, newest first: add more, or select several and remove them.
private struct PhotoManager: View {
    @Environment(HomeStore.self) private var store
    @State private var selecting = false
    @State private var selected: Set<AmbientPhoto.ID> = []

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)

    var body: some View {
        let photos = Array(store.snapshot.photos.reversed())
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Our photos")
                        .font(.display(28))
                    Text(photos.isEmpty ? "No photos yet" : "\(photos.count) photo\(photos.count == 1 ? "" : "s") · newest first")
                        .font(.body(14))
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
                AddPhotosButton(title: "Add")
                Button(selecting ? "Cancel" : "Select") {
                    selecting.toggle()
                    selected = []
                }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(photos.isEmpty)
                .accessibilityIdentifier("selectPhotos")
            }
            // Room for the sheet's close button.
            .padding(.trailing, 44)

            ScrollView {
                LazyVGrid(columns: Self.columns, spacing: 8) {
                    ForEach(photos) { photo in
                        tile(photo)
                    }
                }
            }
            .frame(height: 440)
            .scrollIndicators(.automatic)

            if selecting {
                HStack(spacing: 12) {
                    Text(selected.isEmpty ? "Tap photos to select them." : "\(selected.count) selected")
                        .font(.body(15, weight: 600))
                        .foregroundStyle(Theme.muted)
                    Spacer(minLength: 0)
                    Button(selected.isEmpty ? "Remove" : "Remove \(selected.count)") {
                        store.remove(photos.filter { selected.contains($0.id) })
                        selected = []
                        selecting = false
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(selected.isEmpty)
                    .accessibilityIdentifier("removePhotos")
                }
            }
        }
    }

    private func tile(_ photo: AmbientPhoto) -> some View {
        let isSelected = selected.contains(photo.id)
        return Button {
            guard selecting else { return }
            if isSelected { selected.remove(photo.id) } else { selected.insert(photo.id) }
        } label: {
            PhotoThumbnail(url: store.photoLibrary.url(for: photo.fileName), aspectRatio: 1)
                .overlay(alignment: .topLeading) {
                    if let caption = photo.caption {
                        Text(caption)
                            .font(.body(10.5, weight: 700))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Color.black.opacity(0.4), in: Capsule())
                            .padding(5)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if selecting {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 22, weight: .semibold))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, isSelected ? Theme.accent : Color.black.opacity(0.25))
                            .padding(6)
                    }
                }
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Theme.accent, lineWidth: 3)
                    }
                }
        }
        .buttonStyle(.plain)
        .allowsHitTesting(selecting)
        .accessibilityLabel(photo.caption.map { "Photo, \($0)" } ?? "Photo")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("framePhoto")
    }
}

private struct PhotoThumbnail: View {
    let url: URL
    var aspectRatio: CGFloat = 4 / 3
    @State private var image: UIImage?

    var body: some View {
        Color(Theme.surface2)
            .aspectRatio(aspectRatio, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .task(id: url) {
                image = await AmbientPhotoLibrary.loadForDisplay(url, maxPixelSize: 400)
            }
    }
}

/// How long the wall waits before the photo frame, as Settings offers and words it.
enum IdleChoice {
    static let offered = [0, 2, 5, 10, 30]

    /// The offered waits, with the saved one among them when it is none of those.
    static func all(including saved: Int) -> [Int] {
        offered.contains(saved) ? offered : (offered + [saved]).sorted()
    }

    /// "Never", "5 min".
    static func label(_ minutes: Int) -> String {
        minutes == 0 ? "Never" : "\(minutes) min"
    }
}
