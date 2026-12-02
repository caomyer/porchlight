import PhotosUI
import SwiftUI

// Setting up companions: the onboarding step, the Settings section, and the
// shared editor (species, name, look, routines, caption personality, preview).

// MARK: - Onboarding

/// "Who else lives here?" Edits save as you go once the companion has a name,
/// so the host's Continue button needs no hook. Skipping is just not typing a name.
struct CompanionOnboardingEditor: View {
    @Environment(CompanionStore.self) private var store
    @Environment(AppModel.self) private var model

    @State private var draft = CompanionDraft.new(species: .dog)
    @State private var routinesEdited = false
    @State private var saveTask: Task<Void, Never>?
    @State private var didStart = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            OnboardingHeading(title: "Who else lives here?", subtitle: "Pets, plants, anything that needs looking after. Skip if it's just humans.")
            if store.companions.count > (draft.companionId == nil ? 0 : 1) {
                savedRow
            }
            CompanionEditorForm(draft: $draft, routinesEdited: $routinesEdited, compact: true)
            HStack(spacing: 12) {
                Button(action: addAnother) {
                    Label("Add another companion", systemImage: "plus")
                }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(draft.companionId == nil)
                if let error = store.lastError, !draft.name.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(error).font(.body(13, weight: 600)).foregroundStyle(Theme.accent)
                }
            }
        }
        // Win the host's spare height over its Spacer, so the routine list shows in full.
        .frame(maxHeight: .infinity, alignment: .top)
        .layoutPriority(1)
        .onAppear(perform: start)
        .onChange(of: draft) { _, _ in scheduleSave() }
        .onDisappear { saveNow() }
    }

    /// Companions already added in this step (or before), tap to edit.
    private var savedRow: some View {
        HStack(spacing: 8) {
            ForEach(store.snapshot.companions.filter { $0.id != draft.companionId }) { companion in
                Button { edit(companion) } label: {
                    HStack(spacing: 8) {
                        CompanionFace(look: store.snapshot.look(of: companion), size: 26)
                        Text(companion.name).font(.body(14, weight: 700))
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.good)
                    }
                    .padding(.leading, 5)
                    .padding(.trailing, 12)
                    .padding(.vertical, 4)
                    .background(Theme.surface, in: Capsule())
                    .overlay(Capsule().stroke(Theme.line))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func start() {
        guard !didStart else { return }
        didStart = true
        // Resume the first companion if setup was interrupted, else start a fresh dog.
        if let first = store.snapshot.companions.first {
            draft = store.draft(of: first)
            routinesEdited = true
        } else {
            draft = .new(species: .dog)
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            saveNow()
        }
    }

    private func saveNow() {
        saveTask?.cancel()
        guard !draft.name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        if let id = store.save(draft) {
            if draft.companionId == nil {
                // Keep routine ids in sync so later saves update rather than duplicate.
                draft.companionId = id
                draft.routines = store.snapshot.routines(of: id).map { CareRoutineDraft($0, options: store.snapshot.options) }
            }
        }
    }

    private func addAnother() {
        saveNow()
        draft = .new(species: .dog)
        routinesEdited = false
    }

    private func edit(_ companion: Companion) {
        saveNow()
        draft = store.draft(of: companion)
        routinesEdited = true
    }
}

// MARK: - Settings

struct CompanionSettingsList: View {
    @Environment(CompanionStore.self) private var store
    @Environment(AppModel.self) private var model

    @State private var editing: EditingCompanion?
    @State private var removing: Companion?

    struct EditingCompanion: Identifiable {
        var draft: CompanionDraft
        var id: String { draft.companionId.map { "c\($0)" } ?? "new" }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(store.snapshot.companions) { companion in
                    row(companion)
                }
                HStack(spacing: 12) {
                    Button {
                        CompanionCover.instantly {
                            editing = EditingCompanion(draft: .new(species: .dog))
                        }
                    } label: {
                        Label(store.companions.isEmpty ? "Add a pet or plant" : "Add a companion", systemImage: "plus")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    if store.companions.isEmpty {
                        Text("Pets, plants, anything that needs looking after.")
                            .font(.body(14))
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .wallCover(item: $editing) { item in
            CompanionEditSheet(initial: item.draft) {
                CompanionCover.instantly { editing = nil }
            }
        }
        .confirmationDialog(
            "Remove \(removing?.name ?? "")?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            titleVisibility: .visible
        ) {
            Button("Remove and delete history", role: .destructive) {
                if let id = removing?.id { store.delete(companionId: id) }
                removing = nil
            }
        } message: {
            Text("Their routines and every logged walk or meal go too. This can't be undone.")
        }
        #if DEBUG
        .onAppear {
            if ["editor", "routine"].contains(UserDefaults.standard.string(forKey: "debugCompanionSheet")), let first = store.snapshot.companions.first {
                CompanionCover.instantly { editing = EditingCompanion(draft: store.draft(of: first)) }
            }
        }
        #endif
    }

    private func row(_ companion: Companion) -> some View {
        let routines = store.snapshot.routines(of: companion.id)
        return HStack(spacing: 14) {
            CompanionFace(look: store.snapshot.look(of: companion), size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(companion.name).font(.body(17, weight: 700))
                Text(([companion.about.isEmpty ? companion.species.label : companion.about]
                      + routines.map { "\($0.emoji) \($0.title) \($0.cadenceText(calendar: model.calendar))" }).joined(separator: " · "))
                    .font(.body(13.5, weight: 600))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Button("Edit") {
                CompanionCover.instantly {
                    editing = EditingCompanion(draft: store.draft(of: companion))
                }
            }
            .buttonStyle(SecondaryButtonStyle())
            Button { removing = companion } label: {
                Image(systemName: "trash")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 38, height: 38)
                    .background(Theme.surface2, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(companion.name)")
        }
        .padding(12)
        .background(SurfaceShape(cornerRadius: Theme.smallRadius + 4, elevation: 0.7))
    }
}

/// The companion editor with Save and Cancel: a sheet on the wall, the page itself on a
/// phone (You › Household › Companions), where it also offers removing the companion.
struct CompanionEditSheet: View {
    let initial: CompanionDraft
    let onClose: () -> Void

    @Environment(CompanionStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var draft: CompanionDraft
    @State private var confirmRemove = false
    @State private var routinesEdited: Bool
    @State private var isShown = false

    init(initial: CompanionDraft, onClose: @escaping () -> Void) {
        self.initial = initial
        self.onClose = onClose
        _draft = State(initialValue: initial)
        _routinesEdited = State(initialValue: initial.companionId != nil)
    }

    var body: some View {
        if sizeClass == .compact {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    title
                    CompanionEditorForm(draft: $draft, routinesEdited: $routinesEdited, compact: false)
                    if let error = store.lastError {
                        Text(error).font(.body(14, weight: 600)).foregroundStyle(Theme.accent)
                    }
                    Button("Save", action: save)
                        .buttonStyle(PrimaryButtonStyle())
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("save-companion")
                    if let id = initial.companionId {
                        Button("Remove \(initial.name)", role: .destructive) { confirmRemove = true }
                            .buttonStyle(SecondaryButtonStyle())
                            .foregroundStyle(Theme.accent)
                            .confirmationDialog("Remove \(initial.name)?", isPresented: $confirmRemove, titleVisibility: .visible) {
                                Button("Remove and delete history", role: .destructive) {
                                    store.delete(companionId: id)
                                    onClose()
                                }
                            } message: {
                                Text("Their routines and every logged walk or meal go too. This can't be undone.")
                            }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .onAppear { store.lastError = nil }
        } else {
            WallSheet(width: 1000, onClose: cancel) {
                VStack(alignment: .leading, spacing: 16) {
                    title
                    CompanionEditorForm(draft: $draft, routinesEdited: $routinesEdited, compact: false)
                    HStack {
                        if let error = store.lastError {
                            Text(error).font(.body(14, weight: 600)).foregroundStyle(Theme.accent)
                        }
                        Spacer()
                        Button("Cancel", action: cancel).buttonStyle(SecondaryButtonStyle())
                        Button("Save", action: save)
                            .buttonStyle(PrimaryButtonStyle())
                            .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                .frame(maxHeight: 720)
            }
            .opacity(isShown ? 1 : 0)
            .onAppear {
                store.lastError = nil
                withAnimation(.easeOut(duration: 0.2)) { isShown = true }
            }
        }
    }

    private var title: some View {
        Text(initial.companionId == nil ? "Add a companion" : "Edit \(initial.name)")
            .font(.display(30))
    }

    private func save() {
        guard store.save(draft) != nil else { return }
        close()
    }

    private func cancel() {
        store.lastError = nil
        close()
    }

    private func close() {
        guard sizeClass != .compact else { return onClose() }
        withAnimation(.easeIn(duration: 0.18)) { isShown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { onClose() }
    }
}

// MARK: - Shared form

/// Species, name, look, routines, caption personality and a live preview.
struct CompanionEditorForm: View {
    @Binding var draft: CompanionDraft
    /// Once routines are touched, switching species no longer replaces them with presets.
    @Binding var routinesEdited: Bool
    /// Onboarding layout: details live under the preview to keep the page short.
    var compact: Bool

    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.colorScheme) private var scheme
    @State private var editingRoutine: RoutineEditing?
    @State private var photoItem: PhotosPickerItem?

    /// A phone: one column, no preview, and the routine editor as a system sheet.
    private var isNarrow: Bool { sizeClass == .compact }

    struct RoutineEditing: Identifiable {
        var draft: CareRoutineDraft
        var isNew: Bool
        var id: UUID { draft.id }
    }

    var body: some View {
        Group {
            if isNarrow { narrow } else { wide }
        }
        .wallCover(item: isNarrow ? .constant(nil) : $editingRoutine) { item in routineEditor(item) }
        .sheet(item: isNarrow ? $editingRoutine : .constant(nil)) { item in
            routineEditor(item)
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.surface)
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let photo = try? await Task.detached(priority: .userInitiated, operation: { try CompanionPhotos.prepared(data) }).value {
                    draft.photo = photo
                }
                photoItem = nil
            }
        }
        #if DEBUG
        .onAppear {
            if UserDefaults.standard.string(forKey: "debugCompanionSheet") == "routine", let first = draft.routines.first {
                present(RoutineEditing(draft: first, isNew: false))
            }
        }
        #endif
    }

    /// One column for a phone: kind, name, look, routines, captions, details.
    private var narrow: some View {
        VStack(alignment: .leading, spacing: 16) {
            speciesTiles
            field("Name") {
                TextField("e.g. Biscuit", text: $draft.name)
                    .font(.body(15, weight: 700))
                    .textInputAutocapitalization(.words)
                    .fieldStyle()
                    .accessibilityIdentifier("companion-name")
            }
            field("Look") { lookPicker }
            if let companionId = draft.companionId {
                field("Face") { FaceChoiceRow(companionId: companionId, draftPhoto: draft.photo) }
            }
            SectionLabel("Care routines")
            VStack(spacing: 10) {
                ForEach(draft.routines) { routine in
                    RoutineRow(routine: routine, species: draft.species) {
                        present(RoutineEditing(draft: routine, isNew: false))
                    }
                }
                addRoutineRow
            }
            field("Caption personality") { toneChoices }
            detailsFields
        }
    }

    private var wide: some View {
        VStack(alignment: .leading, spacing: 16) {
            speciesTiles
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 12) {
                        field("Name") {
                            TextField("e.g. Biscuit", text: $draft.name)
                                .font(.body(15, weight: 700))
                                .textInputAutocapitalization(.words)
                                .fieldStyle()
                        }
                        .frame(maxWidth: 260)
                        field("Look") { lookPicker }
                            .fixedSize()
                    }
                    if let companionId = draft.companionId {
                        field("Face") { FaceChoiceRow(companionId: companionId, draftPhoto: draft.photo) }
                    }
                    SectionLabel("Care routines")
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 10) {
                            ForEach(draft.routines) { routine in
                                RoutineRow(routine: routine, species: draft.species) {
                                    present(RoutineEditing(draft: routine, isNew: false))
                                }
                            }
                            addRoutineRow
                        }
                        // Room for the cards' shadows inside the clip.
                        .padding(6)
                    }
                    .padding(-6)
                    // Two preset routines plus "Add routine" fit without scrolling on the wall.
                    .frame(minHeight: 250)
                    .scrollBounceBehavior(.basedOnSize)
                    field("Caption personality") { toneChoices }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                VStack(alignment: .leading, spacing: 12) {
                    CompanionPreviewCard(draft: draft)
                    detailsFields
                }
                .frame(width: 290)
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private func routineEditor(_ item: RoutineEditing) -> some View {
        RoutineEditorSheet(
            initial: item.draft,
            isNew: item.isNew,
            companionName: draft.name.isEmpty ? draft.species.label.lowercased() : draft.name,
            onSave: { saved in
                if let index = draft.routines.firstIndex(where: { $0.id == saved.id }) {
                    draft.routines[index] = saved
                } else {
                    draft.routines.append(saved)
                }
                routinesEdited = true
            },
            onDelete: {
                draft.routines.removeAll { $0.id == item.draft.id }
                routinesEdited = true
            },
            onClose: { CompanionCover.instantly { editingRoutine = nil } }
        )
    }

    private var toneChoices: some View {
        HStack(spacing: 6) {
            ForEach(CompanionTone.allCases, id: \.self) { tone in
                Button { draft.tone = tone } label: {
                    Text(tone.label)
                        .font(.body(13, weight: 700))
                        .foregroundStyle(draft.tone == tone ? Theme.surface : Theme.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(draft.tone == tone ? Theme.ink : Theme.surface2, in: Capsule())
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(draft.tone == tone ? [.isButton, .isSelected] : .isButton)
            }
        }
    }

    private func present(_ editing: RoutineEditing) {
        CompanionCover.instantly { editingRoutine = editing }
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel(title)
            content()
        }
    }

    /// A row of kinds on the wall; on a phone, a grid of four across that fills the width.
    @ViewBuilder
    private var speciesTiles: some View {
        let kinds = Species.allCases.filter { $0 != .other || !compact }
        if isNarrow {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(kinds, id: \.self, content: speciesTile)
            }
        } else {
            HStack(spacing: 10) {
                ForEach(kinds, id: \.self, content: speciesTile)
            }
        }
    }

    private func speciesTile(_ species: Species) -> some View {
        let isSelected = draft.species == species
        return Button { choose(species) } label: {
            VStack(spacing: 2) {
                Text(species.emoji).font(.system(size: isNarrow ? 26 : 30))
                Text(species.label).font(.body(13.5, weight: 700)).foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            // The wash resolves against this look's paper, so the label reads in the phone's night look.
            .background(SurfaceShape(cornerRadius: Theme.smallRadius, fill: isSelected ? Theme.accent.wash(0.08, over: Theme.surface, in: scheme) : Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous).strokeBorder(isSelected ? Theme.accent : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(species.label)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func choose(_ species: Species) {
        guard species != draft.species else { return }
        draft.species = species
        if !routinesEdited {
            draft.routines = CompanionPresets.routines(for: species)
        }
    }

    private var lookPicker: some View {
        HStack(spacing: 8) {
            ForEach(CoatPreset.allCases, id: \.self) { coat in
                let isSelected = draft.photo == nil && draft.coat == coat
                Button {
                    draft.coat = coat
                    draft.photo = nil
                } label: {
                    Circle()
                        .fill(coat.main)
                        .overlay(Circle().strokeBorder(Color.black.opacity(0.12), lineWidth: 1))
                        .frame(width: 30, height: 30)
                        .padding(2)
                        .overlay(Circle().stroke(isSelected ? Theme.ink : .clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(coat.label)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            let hasPhoto = draft.photo != nil
            PhotosPicker(selection: $photoItem, matching: .images) {
                HStack(spacing: 5) {
                    Image(systemName: hasPhoto ? "checkmark.circle.fill" : "camera")
                        .font(.system(size: 12.5, weight: .semibold))
                    Text("Photo")
                }
                    .font(.body(12.5, weight: 700))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(hasPhoto ? Theme.surface2 : Theme.surface, in: Capsule())
                    .overlay(Capsule().stroke(Theme.line))
            }
        }
        .frame(height: 44)
    }

    private var addRoutineRow: some View {
        Button {
            let kind: CareKind = draft.species == .plant ? .water : .custom
            var routine = CareRoutineDraft(kind: kind, windows: CompanionPresets.windows(count: 1))
            routine.title = kind == .custom ? "" : routine.title
            present(RoutineEditing(draft: routine, isNew: true))
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .bold))
                    .frame(width: 40, height: 40)
                    .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Add routine").font(.body(15, weight: 700))
                    Text("Meds, grooming, vet visits, litter, watering...")
                        .font(.body(12.5, weight: 600))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .overlay(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous).strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Optional "about" line and birthday, shown under the name on the companion page.
    private var detailsFields: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("Details")
            TextField(aboutPlaceholder, text: $draft.about)
                .font(.body(14, weight: 600))
                .fieldStyle()
            HStack {
                Toggle(isOn: Binding(
                    get: { draft.birthDate != nil },
                    set: { draft.birthDate = $0 ? (draft.birthDate ?? model.calendar.date(byAdding: .year, value: -1, to: .now)) : nil }
                )) {
                    Text("Birthday").font(.body(14, weight: 700))
                }
                .tint(Theme.good)
                .fixedSize()
                Spacer()
                if let birth = draft.birthDate {
                    DatePicker("Birthday", selection: Binding(get: { draft.birthDate ?? birth }, set: { draft.birthDate = $0 }), in: ...Date.now, displayedComponents: .date)
                        .labelsHidden()
                }
            }
        }
        .padding(.horizontal, 4)
    }

    private var aboutPlaceholder: String {
        switch draft.species {
        case .dog: "Breed, e.g. Toy poodle"
        case .cat: "e.g. Tabby, indoor"
        case .plant: "e.g. Fiddle-leaf fig"
        default: "A few words"
        }
    }
}

/// One routine in the editor: "Walk · 2× a day", windows and tags.
private struct RoutineRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    let routine: CareRoutineDraft
    /// What it cares for, which names the care ("per refill" for a bowl, "per watering" for a plant).
    let species: Species
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(routine.emoji)
                .font(.system(size: 20))
                .frame(width: 40, height: 40)
                .background(CoatPreset.honey.tint.wash(0.25, over: Theme.surface, in: scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("\(routine.title) · \(routine.routine().cadenceText(calendar: model.calendar))").font(.body(15, weight: 700))
                Text(meta)
                    .font(.body(12.5, weight: 600))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                if !tags.isEmpty {
                    FlowLayout(spacing: 5) {
                        ForEach(tags, id: \.self) { tag in
                            Text(tag)
                                .font(.body(11.5, weight: 700))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Theme.surface2, in: Capsule())
                        }
                    }
                    .padding(.top, 4)
                }
            }
            Spacer(minLength: 8)
            Button("Edit", action: onEdit)
                .font(.body(13, weight: 700))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Theme.surface, in: Capsule())
                .overlay(Capsule().stroke(Theme.line))
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(SurfaceShape(cornerRadius: Theme.smallRadius))
        .contentShape(Rectangle())
        .onTapGesture(perform: onEdit)
    }

    private var meta: String {
        let windows = routine.routine().effectiveWindows
        let parts = windows.allSatisfy(\.isAllDay) ? ["Any time of day"] : windows.map { "\($0.label) \($0.rangeText)" }
        return parts.joined(separator: " · ")
    }

    private var tags: [String] {
        var tags = [CareField.duration, .vibe].filter(routine.trackedFields.contains).map(\.label) + routine.ticks.map(\.title)
        if routine.stars > 0 {
            let noun = CareWords(kind: routine.kind, title: routine.title, species: species).noun
            tags.append(routine.stars == 1 ? "⭐ 1 per \(noun)" : "⭐ \(routine.stars) each")
        }
        return tags
    }
}

/// The live preview: what the Today card will look like.
private struct CompanionPreviewCard: View {
    @Environment(AppModel.self) private var model
    let draft: CompanionDraft

    var body: some View {
        let look = CompanionLook(draft)
        let name = draft.name.trimmingCharacters(in: .whitespaces).isEmpty ? "Your \(draft.species.label.lowercased())" : draft.name
        let first = draft.routines.first?.routine()
        VStack(alignment: .leading, spacing: 0) {
            Text("PREVIEW")
                .font(.body(11, weight: 800))
                .tracking(1.1)
                .foregroundStyle(Theme.muted)
            HStack(spacing: 14) {
                DiscFace(look: look, side: 78, face: 66, disc: look.tint.wash(0.3))
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).font(.display(26)).lineLimit(1).minimumScaleFactor(0.6)
                    Text(first.map { CompanionWeekWords.waitingForFirst(CareWords($0, species: draft.species)) } ?? draft.species.label)
                        .font(.body(14, weight: 600))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
            .padding(.top, 8)
            if let first {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(Array(first.effectiveWindows.enumerated()), id: \.offset) { index, window in
                        SlotTile(
                            slot: CareSlot(index: index, window: window, entry: nil, state: .upcoming),
                            title: window.isAllDay ? first.title : window.label,
                            carers: nil,
                            pendingDetail: window.isAllDay ? first.cadenceText(calendar: model.calendar) : window.rangeText,
                            doneDetail: "",
                            compact: true
                        )
                    }
                }
                .padding(.top, 14)
            }
            Text("\"\(CompanionPresets.welcome(name: name, species: draft.species, routines: draft.routines))\"")
                .font(.body(13, weight: 600))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PetCardBackground(tint: look.tint))
        .foregroundStyle(Theme.ink)
    }
}

// MARK: - Routine editor

private struct RoutineEditorSheet: View {
    let initial: CareRoutineDraft
    let isNew: Bool
    let companionName: String
    let onSave: (CareRoutineDraft) -> Void
    let onDelete: () -> Void
    let onClose: () -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var draft: CareRoutineDraft
    @State private var repeatChoice: RepeatChoice?
    @State private var error: String?
    @State private var isShown = false
    @State private var confirmDelete = false
    /// The option being typed, while "Add your own" is open.
    @State private var isAddingOption = false
    @State private var newOptionEmoji = ""
    @State private var newOptionName = ""
    @State private var optionError: String?
    @FocusState private var optionNameFocused: Bool

    /// A phone: the editor is a system sheet of its own, in one column.
    private var isNarrow: Bool { sizeClass == .compact }

    init(initial: CareRoutineDraft, isNew: Bool, companionName: String,
         onSave: @escaping (CareRoutineDraft) -> Void, onDelete: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.initial = initial
        self.isNew = isNew
        self.companionName = companionName
        self.onSave = onSave
        self.onDelete = onDelete
        self.onClose = onClose
        _draft = State(initialValue: initial)
    }

    var body: some View {
        Group {
            if isNarrow {
                ScrollView {
                    form
                        .padding(.horizontal, 18)
                        .padding(.top, 26)
                        .padding(.bottom, 16)
                }
                .scrollDismissesKeyboard(.interactively)
            } else {
                WallSheet(width: 900, onClose: close) { form }
                    .opacity(isShown ? 1 : 0)
                    .onAppear { withAnimation(.easeOut(duration: 0.2)) { isShown = true } }
            }
        }
        .confirmationDialog("Delete this routine?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete routine and its history", role: .destructive) {
                onDelete()
                close()
            }
        } message: {
            Text("Saving the companion removes \(initial.title.lowercased()) and everything logged for it.")
        }
    }

    private var form: some View {
            VStack(alignment: .leading, spacing: 0) {
                Text(isNew ? "New routine" : "Edit \(initial.title.lowercased())")
                    .font(.display(30))
                    .padding(.trailing, isNarrow ? 0 : 50)
                (isNarrow ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .top, spacing: 28))) {
                    VStack(alignment: .leading, spacing: 0) {
                        label("Kind")
                        FlowLayout(spacing: 6) {
                            ForEach(CareKind.allCases, id: \.self) { kind in
                                ChoicePill(title: "\(kind.defaultEmoji) \(kind == .custom ? "Custom" : kind.defaultTitle)", isSelected: draft.kind == kind) {
                                    choose(kind)
                                }
                            }
                        }
                        label("Name")
                        HStack(spacing: 10) {
                            TextField("Emoji", text: $draft.emoji)
                                .font(.system(size: 20))
                                .multilineTextAlignment(.center)
                                .fieldStyle()
                                .frame(width: 64)
                            TextField("e.g. Brush teeth", text: $draft.title)
                                .font(.body(16, weight: 700))
                                .textInputAutocapitalization(.sentences)
                                .fieldStyle()
                        }
                        label("How often")
                        cadence
                        label("Times of day")
                        windows
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .leading, spacing: 0) {
                        label("Log details")
                        FlowLayout(spacing: 6) {
                            ForEach([CareField.duration, .vibe], id: \.self) { field in
                                ChoicePill(title: field.label, isSelected: draft.trackedFields.contains(field)) {
                                    if let index = draft.trackedFields.firstIndex(of: field) {
                                        draft.trackedFields.remove(at: index)
                                    } else {
                                        draft.trackedFields.append(field)
                                    }
                                }
                            }
                        }
                        label("Options to tick on a log")
                        options
                        label("Stars each time")
                        stepper(value: $draft.stars, range: 0...CareRules.maxStars) { "⭐ \($0)" }
                        label("Flag as due")
                        FlowLayout(spacing: 6) {
                            ForEach([nil, 30, 60, 120] as [Int?], id: \.self) { minutes in
                                ChoicePill(title: nudgeTitle(minutes), isSelected: draft.nudgeAfterMinutes == minutes) {
                                    draft.nudgeAfterMinutes = minutes
                                }
                            }
                        }
                    }
                    .frame(width: isNarrow ? nil : 330, alignment: .leading)
                }
                if let error {
                    Text(error).font(.body(14, weight: 600)).foregroundStyle(Theme.accent)
                        .padding(.top, 16)
                }
                HStack(spacing: 10) {
                    if !isNew {
                        Button(isNarrow ? "Delete" : "Delete routine", role: .destructive) { confirmDelete = true }
                            .buttonStyle(SecondaryButtonStyle())
                            .foregroundStyle(Theme.accent)
                    }
                    Spacer(minLength: 0)
                    Button("Cancel", action: close).buttonStyle(SecondaryButtonStyle())
                    Button("Done", action: save)
                        .buttonStyle(PrimaryButtonStyle())
                        .accessibilityIdentifier("routine-done")
                }
                .padding(.top, 22)
            }
    }

    private func label(_ text: String) -> some View {
        SectionLabel(text).padding(.top, 16).padding(.bottom, 8)
    }

    /// What a log can tick: each option with a way to take it off, then "Add your own",
    /// which opens two fields in its place, an emoji and a name.
    @ViewBuilder
    private var options: some View {
        let ticks = draft.ticks
        VStack(alignment: .leading, spacing: 8) {
            FlowLayout(spacing: 6) {
                ForEach(ticks) { option in
                    HStack(spacing: 6) {
                        Text(option.title).font(.body(14.5, weight: 700))
                        Button {
                            draft.ticks.removeAll { $0.id == option.id }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .heavy))
                                .foregroundStyle(Theme.muted)
                                .frame(width: 22, height: 22)
                                .background(Theme.surface, in: Circle())
                                .contentShape(Rectangle().inset(by: -8))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove \(option.name)")
                    }
                    .padding(.leading, 14)
                    .padding(.trailing, 7)
                    .padding(.vertical, 6)
                    .background(Theme.surface2, in: Capsule())
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("option-\(option.name)")
                }
                if !isAddingOption && ticks.count < CareOptionRules.limit {
                    Button {
                        optionError = nil
                        isAddingOption = true
                        optionNameFocused = true
                    } label: {
                        Label("Add your own", systemImage: "plus")
                            .font(.body(14.5, weight: 700))
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .overlay(Capsule().strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("add-option")
                }
            }
            if isAddingOption {
                HStack(spacing: 8) {
                    TextField("🙂", text: $newOptionEmoji)
                        .font(.system(size: 20))
                        .multilineTextAlignment(.center)
                        .fieldStyle()
                        .frame(width: 64)
                        .accessibilityLabel("Emoji")
                        .accessibilityIdentifier("option-emoji")
                    TextField("e.g. Limping", text: $newOptionName)
                        .font(.body(16, weight: 700))
                        .textInputAutocapitalization(.sentences)
                        .submitLabel(.done)
                        .focused($optionNameFocused)
                        .onSubmit(addOption)
                        .fieldStyle()
                        .accessibilityLabel("Option name")
                        .accessibilityIdentifier("option-name")
                }
                HStack(spacing: 8) {
                    Button("Add", action: addOption)
                        .buttonStyle(SecondaryButtonStyle())
                        .accessibilityIdentifier("option-add")
                    Button("Cancel") {
                        isAddingOption = false
                        optionError = nil
                    }
                    .font(.body(14.5, weight: 700))
                    .foregroundStyle(Theme.muted)
                    .frame(minHeight: 44)
                }
            }
            if let optionError {
                Text(optionError)
                    .font(.body(13, weight: 600))
                    .foregroundStyle(Theme.accent)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("option-error")
            } else if ticks.count >= CareOptionRules.limit {
                Text(CareOptionRules.Problem.full.userMessage)
                    .font(.body(13, weight: 600))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else if ticks.isEmpty && !isAddingOption {
                Text("Things that can happen, to tick when logging: an emoji and a name each.")
                    .font(.body(13, weight: 600))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func addOption() {
        do {
            draft.ticks.append(try CareOptionRules.adding(emoji: newOptionEmoji, name: newOptionName, to: draft.ticks))
            newOptionEmoji = ""
            newOptionName = ""
            optionError = nil
            isAddingOption = false
        } catch {
            optionError = error.userMessage
        }
    }

    private func choose(_ kind: CareKind) {
        let defaultTitles = Set(CareKind.allCases.map(\.defaultTitle)).union([""])
        if defaultTitles.contains(draft.title) { draft.title = kind == .custom ? "" : kind.defaultTitle }
        if CareKind.allCases.map(\.defaultEmoji).contains(draft.emoji) || draft.emoji.isEmpty { draft.emoji = kind.defaultEmoji }
        if kind == .walk && draft.trackedFields.isEmpty { draft.trackedFields = CareField.allCases }
        draft.kind = kind
    }

    /// The same repeat picker chores use, minus "Just once".
    @ViewBuilder
    private var cadence: some View {
        let calendar = model.calendar
        if repeatChoice == nil {
            Color.clear.frame(height: 1).onAppear {
                repeatChoice = RepeatChoice(recurrence: draft.recurrence, start: draft.startDay ?? DayKey(CompanionClock.now(), calendar: calendar), calendar: calendar)
            }
        } else {
            RepeatPicker(
                choice: Binding(get: { repeatChoice! }, set: { repeatChoice = $0 }),
                kinds: [.daily, .weekdays, .interval, .monthly],
                calendar: calendar,
                today: DayKey(CompanionClock.now(), calendar: calendar),
                maxInterval: CareRules.maxEveryDays
            )
        }
    }

    private func resizeWindows(to count: Int) {
        let defaults = CompanionPresets.windows(count: count)
        if count > draft.windows.count {
            draft.windows = Array(draft.windows.prefix(count)) + defaults.suffix(count - draft.windows.count)
            draft.windows.sort { $0.start < $1.start }
        } else {
            draft.windows = Array(draft.windows.prefix(count))
        }
    }

    private var windows: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Toggle(isOn: Binding(
                    get: { draft.windows.first?.isAllDay ?? true },
                    set: { draft.windows = $0 ? [.anyTime] : CompanionPresets.windows(count: 1) }
                )) {
                    Text("Any time of day").font(.body(15, weight: 600))
                }
                .tint(Theme.good)
                .fixedSize()
                Spacer(minLength: 0)
                if !(draft.windows.first?.isAllDay ?? true) {
                    stepper(value: Binding(
                        get: { draft.windows.count },
                        set: { count in resizeWindows(to: count) }
                    ), range: 1...4) { "\($0)× a day" }
                }
            }
            ForEach(draft.windows.indices, id: \.self) { index in
                if !draft.windows[index].isAllDay {
                    WindowRow(window: $draft.windows[index])
                }
            }
        }
    }

    private func stepper(value: Binding<Int>, range: ClosedRange<Int>, text: @escaping (Int) -> String) -> some View {
        HStack(spacing: 0) {
            stepButton("minus", enabled: value.wrappedValue > range.lowerBound) { value.wrappedValue -= 1 }
            Text(text(value.wrappedValue))
                .font(.body(14.5, weight: 700))
                .monospacedDigit()
                .frame(minWidth: 96)
            stepButton("plus", enabled: value.wrappedValue < range.upperBound) { value.wrappedValue += 1 }
        }
        .padding(3)
        .background(Theme.surface2, in: Capsule())
    }

    private func stepButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: 34, height: 34)
                .background(Theme.surface, in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }

    private func nudgeTitle(_ minutes: Int?) -> String {
        guard let minutes else { return "Never" }
        return minutes < 60 ? "After \(minutes) min" : "After \(minutes / 60) hr"
    }

    private func save() {
        if let repeatChoice {
            draft.recurrence = repeatChoice.recurrence
            draft.startDay = repeatChoice.startDay(calendar: model.calendar)
        }
        do {
            let checked = try CareRules.validated(draft, companionId: .new(), sortOrder: 0)
            var result = draft
            result.title = checked.title
            result.emoji = checked.emoji
            result.windows = checked.windows
            onSave(result)
            close()
        } catch {
            self.error = error.userMessage
        }
    }

    private func close() {
        guard !isNarrow else { return onClose() }
        withAnimation(.easeIn(duration: 0.18)) { isShown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { onClose() }
    }
}

/// One time-of-day window: label, from, to.
private struct WindowRow: View {
    @Binding var window: CareWindow

    var body: some View {
        HoursField(start: $window.start, end: $window.end, accessibilityLabel: window.label, identifier: "window") {
            TextField("Label", text: $window.label)
                .font(.body(14.5, weight: 700))
                .fieldStyle()
                .frame(width: 130)
        }
    }
}
