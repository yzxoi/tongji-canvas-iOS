import SwiftUI

// MARK: - Color scheme mode

enum ColorSchemeMode: Int, CaseIterable {
    case system = 0, light, dark
    var label: String {
        switch self {
        case .system: "System"
        case .light:  "Light"
        case .dark:   "Dark"
        }
    }
    var icon: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light:  "sun.max"
        case .dark:   "moon"
        }
    }
}

struct MainView: View {
    @EnvironmentObject var repo: SessionRepository
    @Environment(\.m3) private var m3
    @Environment(\.adaptiveLayout) private var layout
    @AppStorage("colorSchemeMode") private var schemeMode: Int = ColorSchemeMode.system.rawValue
    @AppStorage("appColorTheme")   private var themeRaw: String = AppColorTheme.indigo.rawValue

    @State private var selectedIds: Set<UUID> = []
    @State private var showOAuthLogin      = false
    @State private var showManualAdd       = false
    @State private var showScanner         = false
    @State private var attendanceURL: AttendanceLink? = nil

    // Edit & sheets
    @State private var isEditing        = false
    @State private var showAddGroup     = false
    @State private var showAbout        = false
    @State private var editingSession: UserSession? = nil
    @State private var editingGroup:   Course?      = nil
    @State private var showExportSheet  = false

    // Toast
    @State private var toastMessage: String? = nil
    @State private var toastTask: Task<Void, Never>? = nil

    private var validSelectedCount: Int {
        selectedIds.intersection(Set(repo.sessions.map(\.id))).count
    }

    private var selectedSessions: [UserSession] {
        repo.sessions.filter { selectedIds.contains($0.id) }
    }

    private var allSessionsSelected: Bool {
        !repo.sessions.isEmpty && repo.sessions.allSatisfy { selectedIds.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                m3.surface.ignoresSafeArea()

                if repo.sessions.isEmpty && repo.courses.isEmpty {
                    emptyState
                } else {
                    rosterContent
                }

                if !repo.sessions.isEmpty {
                    bottomExpressiveBar
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .preferHorizontalBarsOnCoverDisplay()
            .navigationDestination(item: $attendanceURL) { link in
                BatchSignView(
                    attendanceURL: link.url,
                    selectedIds: selectedIds
                )
            }
        }
        .onAppear { selectedIds = repo.selectedIds }
        .onChange(of: selectedIds) { _, new in repo.selectedIds = new }
        .onChange(of: repo.sessions.isEmpty && repo.courses.isEmpty) { _, isEmpty in
            if isEmpty { isEditing = false }
        }
        .sheet(isPresented: $showOAuthLogin) {
            LoginView { repo.selectedIds = selectedIds }
                .adaptivePageSheet()
        }
        .sheet(isPresented: $showManualAdd) {
            ManualAddView()
                .adaptiveFormSheet()
        }
        .sheet(item: $editingSession) { s in
            EditSessionView(session: s)
                .adaptiveFormSheet()
        }
        .sheet(item: $editingGroup) { g in
            EditCourseView(course: g)
                .adaptiveFormSheet()
        }
        .sheet(isPresented: $showAddGroup) {
            AddCourseView()
                .adaptiveFormSheet()
        }
        .sheet(isPresented: $showAbout) {
            AboutView()
                .adaptivePageSheet()
        }
        .fullScreenCover(isPresented: $showScanner) {
            ScannerView(armedSessions: selectedSessions) { url in
                showScanner = false
                attendanceURL = AttendanceLink(url: url)
            }
        }
        .sheet(isPresented: $showExportSheet) {
            ExportSheet(
                count: validSelectedCount,
                onExport: { format in
                    showExportSheet = false
                    exportToClipboard(format: format, selectedIds: selectedIds)
                }
            )
            .presentationDetents(
                layout.tier == .compactShort || layout.isCompactHeight
                    ? [.medium, .large]
                    : [.medium]
            )
            .presentationDragIndicator(.visible)
            .adaptiveFormSheet()
        }
        .overlay(alignment: .bottom) { toastOverlay }
    }

    // MARK: - Adaptive Roster Layout

    @ViewBuilder
    private var rosterContent: some View {
        switch layout.tier {
        case .expandedLandscape:
            expandedLandscapeRoster
        case .expandedPortrait:
            expandedPortraitRoster
        case .compactShort:
            compactShortRoster
        case .compactTall:
            compactTallRoster
        }
    }

    /// Standard iPhone portrait (e.g. 402×874)
    private var compactTallRoster: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                topHeader

                if !repo.courses.isEmpty {
                    groupsSection(columns: 2)
                }

                identitiesSection(showCount: false)
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 108)
        }
        .scrollIndicators(.hidden)
    }

    /// iPhone Duo Cover Display (466×678) & compact short screens:
    /// Groups collapse into a horizontal pill strip so Identities stay visible above the fold.
    private var compactShortRoster: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                topHeader

                if !repo.courses.isEmpty {
                    compactGroupsStrip
                }

                identitiesSection(showCount: false)
            }
            .padding(.horizontal, 18)
            .padding(.top, 4)
            .padding(.bottom, 104)
        }
        .scrollIndicators(.hidden)
    }

    /// iPhone Duo Unfolded Portrait (669×951) & iPad Portrait — Decision 2A:
    /// 3-column Groups + centered 600pt single-column M3E segmented Identities.
    private var expandedPortraitRoster: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                topHeader
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)

                if !repo.courses.isEmpty {
                    groupsSection(columns: 3)
                        .frame(maxWidth: 680)
                        .frame(maxWidth: .infinity)
                }

                identitiesSection(showCount: false)
                    .frame(maxWidth: layout.readableColumnMaxWidth)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, layout.horizontalPadding)
            .padding(.top, 10)
            .padding(.bottom, 108)
        }
        .scrollIndicators(.hidden)
    }

    /// iPhone Duo Unfolded Landscape (951×669) & wide landscape — Decision 1A:
    /// Two independent scrolling panes split cleanly across the vertical hinge + floating corner FAB.
    private var expandedLandscapeRoster: some View {
        GeometryReader { geo in
            let leftWidth = layout.leftPaneWidth(for: geo.size.width)
            let gutter = layout.verticalSplitGutter

            HStack(alignment: .top, spacing: gutter) {
                ScrollView {
                    VStack(alignment: .leading, spacing: layout.isCompactHeight ? 16 : 22) {
                        topHeader

                        if !repo.courses.isEmpty {
                            groupsSection(columns: 2)
                        } else if !isEditing {
                            emptyGroupsHintCard
                        }
                    }
                    .padding(.leading, layout.horizontalPadding)
                    .padding(.top, layout.isCompactHeight ? 6 : 10)
                    .padding(.bottom, 96)
                }
                .scrollIndicators(.hidden)
                .frame(width: leftWidth)

                ScrollView {
                    identitiesSection(showCount: true)
                        .padding(.trailing, layout.horizontalPadding)
                        .padding(.top, layout.isCompactHeight ? 10 : 16)
                        .padding(.bottom, 108)
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var emptyGroupsHintCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(m3.primaryContainer)
                        .frame(width: 34, height: 34)
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(m3.primary)
                }
                Text("Course Groups")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(m3.onSurface)
            }

            Text("Group identities by course to select an entire roster with one tap.")
                .font(.caption)
                .foregroundStyle(m3.onSurfaceVariant)

            Button { showAddGroup = true } label: {
                Text("New Group")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(m3.onPrimaryContainer)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(m3.primaryContainer, in: Capsule())
            }
            .buttonStyle(PressableButtonStyle())
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(m3.surfaceContainer, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: - Top Header

    private var topHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Session Mux")
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .foregroundStyle(m3.onSurface)

                Text(headerSubtitle)
                    .font(.subheadline)
                    .foregroundStyle(m3.onSurfaceVariant)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(validSelectedCount)))
                    .animation(.snappy(duration: 0.22), value: validSelectedCount)
            }

            Spacer(minLength: 8)

            if isEditing {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                        isEditing = false
                    }
                } label: {
                    Text("Done")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(m3.onPrimaryContainer)
                        .padding(.horizontal, 16)
                        .frame(height: 40)
                        .background(m3.primaryContainer, in: Capsule())
                }
                .buttonStyle(PressableButtonStyle())
                .transition(.scale(scale: 0.85).combined(with: .opacity))
            } else {
                HStack(spacing: 8) {
                    Menu {
                        addIdentityMenuItems
                        Divider()
                        Button { showAddGroup = true } label: {
                            Label("New Group", systemImage: "folder.badge.plus")
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(m3.onSurface)
                            .frame(width: 40, height: 40)
                            .background(m3.surfaceContainer, in: Circle())
                    }
                    .accessibilityLabel("Add")

                    Menu {
                        Picker("Color Theme", selection: $themeRaw) {
                            ForEach(AppColorTheme.allCases) { theme in
                                Label(theme.label, systemImage: theme.icon).tag(theme.rawValue)
                            }
                        }

                        Picker("Appearance", selection: $schemeMode) {
                            ForEach(ColorSchemeMode.allCases, id: \.rawValue) { mode in
                                Label(mode.label, systemImage: mode.icon).tag(mode.rawValue)
                            }
                        }

                        if !repo.sessions.isEmpty || !repo.courses.isEmpty {
                            Divider()
                            Button {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                    isEditing = true
                                }
                            } label: {
                                Label("Edit Roster", systemImage: "pencil")
                            }
                        }

                        Divider()

                        Button(action: importFromClipboard) {
                            Label("Import from Clipboard", systemImage: "doc.on.clipboard")
                        }
                        Button {
                            showExportSheet = true
                        } label: {
                            Label("Export to Clipboard", systemImage: "square.and.arrow.up")
                        }
                        .disabled(validSelectedCount == 0)

                        Divider()

                        Button { showAbout = true } label: {
                            Label("About", systemImage: "info.circle")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(m3.onSurface)
                            .frame(width: 40, height: 40)
                            .background(m3.surfaceContainer, in: Circle())
                    }
                    .accessibilityLabel("More")
                }
                .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .padding(.top, 4)
        .animation(.spring(response: 0.28, dampingFraction: 0.82), value: isEditing)
    }

    private var headerSubtitle: String {
        if isEditing { return "Tap to edit or remove" }
        if repo.sessions.isEmpty { return "No identities yet" }
        if validSelectedCount > 0 { return "\(validSelectedCount) of \(repo.sessions.count) selected" }
        return "\(repo.sessions.count) \(repo.sessions.count == 1 ? "identity" : "identities")"
    }

    // MARK: - Groups section (consistent 20pt continuous cards)

    private func groupsSection(columns columnCount: Int) -> some View {
        let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: columnCount)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Groups")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(m3.onSurfaceVariant)
                    .padding(.leading, 4)

                Spacer()

                if !isEditing {
                    Button("Edit") {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                            isEditing = true
                        }
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(m3.onSurfaceVariant)
                    .padding(.trailing, 4)
                }
            }

            LazyVGrid(columns: gridColumns, spacing: 10) {
                ForEach(repo.courses) { course in
                    let members = repo.sessions.filter { course.memberIds.contains($0.id) }
                    CourseTile(
                        course: course,
                        members: members,
                        selectedIds: selectedIds,
                        isEditing: isEditing,
                        onToggleAll: { toggleCourseSelection(members) },
                        onEdit: { editingGroup = course },
                        onDelete: {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                                repo.remove(courseId: course.id)
                            }
                        }
                    )
                }
            }
        }
    }

    /// Compact single-row horizontal pill strip for short cover displays (e.g. Duo 466×678).
    private var compactGroupsStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Groups")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(m3.onSurfaceVariant)
                    .padding(.leading, 4)

                Spacer()

                if !isEditing {
                    Button("Edit") {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                            isEditing = true
                        }
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(m3.onSurfaceVariant)
                    .padding(.trailing, 4)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(repo.courses) { course in
                        let members = repo.sessions.filter { course.memberIds.contains($0.id) }
                        CompactCoursePill(
                            course: course,
                            members: members,
                            selectedIds: selectedIds,
                            isEditing: isEditing,
                            onToggleAll: { toggleCourseSelection(members) },
                            onEdit: { editingGroup = course },
                            onDelete: {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                                    repo.remove(courseId: course.id)
                                }
                            }
                        )
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    // MARK: - Identities section (M3E segmented stack with consistent geometry)

    private func identitiesSection(showCount: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(showCount ? "Identities · \(repo.sessions.count)" : "Identities")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(m3.onSurfaceVariant)
                    .monospacedDigit()
                    .padding(.leading, 4)

                Spacer()

                if !repo.sessions.isEmpty && !isEditing {
                    Button(allSessionsSelected ? "Clear" : "Select all") {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            if allSessionsSelected {
                                selectedIds.subtract(repo.sessions.map(\.id))
                            } else {
                                selectedIds.formUnion(repo.sessions.map(\.id))
                            }
                        }
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(m3.primary)
                    .padding(.trailing, 4)
                }
            }

            VStack(spacing: 3) {
                ForEach(Array(repo.sessions.enumerated()), id: \.element.id) { index, session in
                    SessionCard(
                        session: session,
                        isSelected: Binding(
                            get: { selectedIds.contains(session.id) },
                            set: { if $0 { selectedIds.insert(session.id) } else { selectedIds.remove(session.id) } }
                        ),
                        index: index,
                        total: repo.sessions.count,
                        isEditing: isEditing,
                        onEdit: { editingSession = session },
                        onDelete: {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                                repo.remove(sessionId: session.id)
                                selectedIds.remove(session.id)
                            }
                        }
                    )
                }
            }

            if repo.courses.isEmpty && repo.sessions.count >= 2 && !isEditing && layout.tier != .expandedLandscape {
                Text("Tip: Tap + to create a group and toggle multiple identities at once.")
                    .font(.caption)
                    .foregroundStyle(m3.onSurfaceVariant)
                    .padding(.horizontal, 4)
                    .padding(.top, 4)
            }
        }
    }

    // MARK: - Bottom Expressive Floating Bar (Status Pill + Squircle Extended FAB)

    private var bottomExpressiveBar: some View {
        let count = validSelectedCount
        let enabled = count > 0

        return HStack(spacing: 12) {
            if enabled {
                HStack(spacing: 8) {
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            selectedIds.removeAll()
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(m3.onSurfaceVariant)
                            .frame(width: 28, height: 28)
                            .background(m3.surface, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear selection")

                    Text("\(count) selected")
                        .font(.subheadline.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(m3.onSurface)
                        .contentTransition(.numericText(value: Double(count)))
                        .padding(.trailing, 6)
                }
                .padding(.horizontal, 10)
                .frame(height: 56)
                .background(m3.surfaceContainerHigh, in: Capsule())
                .shadow(color: .black.opacity(m3.isDark ? 0.32 : 0.06), radius: 10, y: 4)
                .transition(.scale(scale: 0.85).combined(with: .opacity))
            }

            Spacer(minLength: 0)

            Button {
                guard enabled else { return }
                showScanner = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "qrcode.viewfinder")
                        .font(.system(size: 19, weight: .semibold))
                    Text("Scan QR")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(enabled ? m3.onFabContainer : m3.onSurfaceVariant)
                .padding(.horizontal, 22)
                .frame(height: 56)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(enabled ? m3.fabContainer : m3.surfaceContainer)
                )
                .shadow(color: .black.opacity(enabled ? (m3.isDark ? 0.36 : 0.09) : 0), radius: 12, y: 5)
            }
            .disabled(!enabled)
            .buttonStyle(PressableButtonStyle())
            .sensoryFeedback(.impact(weight: .light), trigger: showScanner)
        }
        .padding(.horizontal, layout.horizontalPadding)
        .padding(.bottom, layout.isCompactHeight ? 6 : 10)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: enabled)
        .animation(.spring(response: 0.25, dampingFraction: 0.82), value: count)
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 0) {
            topHeader
                .padding(.horizontal, layout.horizontalPadding)
                .padding(.top, 8)

            Spacer()

            VStack(spacing: 18) {
                ZStack {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(m3.primaryContainer)
                        .frame(width: 76, height: 76)
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(m3.primary)
                }

                VStack(spacing: 6) {
                    Text("No identities yet")
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                        .foregroundStyle(m3.onSurface)

                    Text("Sign in via Tongji IAM or paste a Canvas cookie to start concurrent attendance sign-in.")
                        .font(.subheadline)
                        .foregroundStyle(m3.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 36)
                }

                Menu {
                    addIdentityMenuItems
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus")
                            .font(.subheadline.weight(.bold))
                        Text("Add identity")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(m3.onFabContainer)
                    .padding(.horizontal, 24)
                    .frame(height: 50)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(m3.fabContainer)
                    )
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: 420)

            Spacer()
            Spacer()
        }
    }

    // MARK: - Helpers

    private func toggleCourseSelection(_ members: [UserSession]) {
        let memberIds = Set(members.map(\.id))
        guard !memberIds.isEmpty else { return }
        let allInSelection = members.allSatisfy { selectedIds.contains($0.id) }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            if allInSelection {
                selectedIds.subtract(memberIds)
            } else {
                selectedIds.formUnion(memberIds)
            }
        }
    }

    @ViewBuilder
    private var addIdentityMenuItems: some View {
        Button { showOAuthLogin = true } label: {
            Label("Sign in via IAM", systemImage: "person.badge.key")
        }
        Button { showManualAdd = true } label: {
            Label("Paste Credential", systemImage: "doc.on.clipboard")
        }
    }

    // MARK: - Import / Export

    private func importFromClipboard() {
        guard let text = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else { showToast("Clipboard is empty"); return }
        do {
            let (u, c) = try repo.importJSON(text)
            showToast("Imported \(u) identities" + (c > 0 ? ", \(c) groups" : ""))
        } catch {
            showToast("Invalid clipboard format")
        }
    }

    private func exportToClipboard(format: SessionRepository.ExportFormat, selectedIds: Set<UUID>) {
        let count = selectedIds.intersection(Set(repo.sessions.map(\.id))).count
        guard count > 0 else { showToast("No identities selected"); return }
        let content = repo.exportJSON(format: format, selectedIds: selectedIds)
        guard !content.isEmpty else { return }
        UIPasteboard.general.string = content
        switch format {
        case .fullJSON:
            showToast("Exported \(count) identities (JSON)")
        case .rawCookies:
            showToast("Exported \(count) cookies")
        }
    }

    // MARK: - Toast (M3 Snackbar)

    private func showToast(_ msg: String) {
        toastTask?.cancel()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
            toastMessage = msg
        }
        toastTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                toastMessage = nil
            }
        }
    }

    @ViewBuilder
    private var toastOverlay: some View {
        if let msg = toastMessage {
            Text(msg)
                .font(.footnote.weight(.medium))
                .foregroundStyle(m3.surface)
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .background(m3.onSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
                .padding(.bottom, 78)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

// MARK: - CourseTile (consistent 20pt continuous Material 3 tonal card)

private struct CourseTile: View {
    let course: Course
    let members: [UserSession]
    let selectedIds: Set<UUID>
    let isEditing: Bool
    let onToggleAll: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @Environment(\.m3) private var m3

    private var selectedInCourse: Int {
        members.filter { selectedIds.contains($0.id) }.count
    }

    private var allSelected: Bool {
        !members.isEmpty && selectedInCourse == members.count
    }

    private var partiallySelected: Bool {
        !allSelected && selectedInCourse > 0
    }

    private var subtitleText: String {
        if isEditing { return "Tap to edit" }
        if members.isEmpty { return "Empty" }
        if allSelected { return "All selected" }
        if partiallySelected { return "\(selectedInCourse) selected" }
        return "\(members.count) \(members.count == 1 ? "account" : "accounts")"
    }

    var body: some View {
        let active = allSelected && !isEditing

        Button {
            if isEditing {
                onEdit()
            } else {
                onToggleAll()
            }
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center) {
                    ZStack {
                        Circle()
                            .fill(badgeBackground(active: active))
                            .frame(width: 30, height: 30)
                        Image(systemName: badgeIcon(active: active))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(badgeForeground(active: active))
                            .contentTransition(.symbolEffect(.replace))
                    }

                    Spacer()

                    if isEditing {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(m3.onSurfaceVariant)
                    } else {
                        Text(partiallySelected ? "\(selectedInCourse)/\(members.count)" : "\(members.count)")
                            .font(.system(size: 18, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(active ? m3.onPrimaryContainer : m3.onSurface)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(course.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(active ? m3.onPrimaryContainer : m3.onSurface)
                        .lineLimit(1)

                    Text(subtitleText)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(active ? m3.onPrimaryContainer.opacity(0.75) : m3.onSurfaceVariant)
                        .lineLimit(1)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(active ? m3.primaryContainer : m3.surfaceContainer)
            )
        }
        .buttonStyle(PressableButtonStyle())
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: active)
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: isEditing)
        .sensoryFeedback(.selection, trigger: allSelected)
        .contextMenu {
            Button(action: onEdit) {
                Label("Edit Group", systemImage: "pencil")
            }
            Divider()
            Button(role: .destructive, action: onDelete) {
                Label("Delete Group", systemImage: "trash")
            }
        }
    }

    private func badgeIcon(active: Bool) -> String {
        if isEditing { return "pencil" }
        if active { return "checkmark" }
        if partiallySelected { return "minus" }
        return "folder.fill"
    }

    private func badgeBackground(active: Bool) -> Color {
        if isEditing { return m3.surfaceContainerHigh }
        if active { return m3.primary }
        if partiallySelected { return m3.primaryContainer }
        return m3.surface
    }

    private func badgeForeground(active: Bool) -> Color {
        if isEditing { return m3.onSurface }
        if active { return m3.onPrimary }
        if partiallySelected { return m3.primary }
        return m3.onSurfaceVariant
    }
}

// MARK: - CompactCoursePill (horizontal strip pill for short cover displays like iPhone Duo 466×678)

private struct CompactCoursePill: View {
    let course: Course
    let members: [UserSession]
    let selectedIds: Set<UUID>
    let isEditing: Bool
    let onToggleAll: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @Environment(\.m3) private var m3

    private var selectedInCourse: Int {
        members.filter { selectedIds.contains($0.id) }.count
    }

    private var allSelected: Bool {
        !members.isEmpty && selectedInCourse == members.count
    }

    private var partiallySelected: Bool {
        !allSelected && selectedInCourse > 0
    }

    private var subtitleText: String {
        if isEditing { return "Tap to edit" }
        if members.isEmpty { return "Empty" }
        if allSelected { return "All \(members.count)" }
        if partiallySelected { return "\(selectedInCourse)/\(members.count) selected" }
        return "\(members.count) \(members.count == 1 ? "account" : "accounts")"
    }

    var body: some View {
        let active = allSelected && !isEditing

        Button {
            if isEditing {
                onEdit()
            } else {
                onToggleAll()
            }
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(badgeBackground(active: active))
                        .frame(width: 28, height: 28)
                    Image(systemName: badgeIcon(active: active))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(badgeForeground(active: active))
                        .contentTransition(.symbolEffect(.replace))
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(course.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(active ? m3.onPrimaryContainer : m3.onSurface)
                        .lineLimit(1)

                    Text(subtitleText)
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(active ? m3.onPrimaryContainer.opacity(0.75) : m3.onSurfaceVariant)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(active ? m3.primaryContainer : m3.surfaceContainer)
            )
        }
        .buttonStyle(PressableButtonStyle())
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: active)
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: isEditing)
        .sensoryFeedback(.selection, trigger: allSelected)
        .contextMenu {
            Button(action: onEdit) {
                Label("Edit Group", systemImage: "pencil")
            }
            Divider()
            Button(role: .destructive, action: onDelete) {
                Label("Delete Group", systemImage: "trash")
            }
        }
    }

    private func badgeIcon(active: Bool) -> String {
        if isEditing { return "pencil" }
        if active { return "checkmark" }
        if partiallySelected { return "minus" }
        return "folder.fill"
    }

    private func badgeBackground(active: Bool) -> Color {
        if isEditing { return m3.surfaceContainerHigh }
        if active { return m3.primary }
        if partiallySelected { return m3.primaryContainer }
        return m3.surface
    }

    private func badgeForeground(active: Bool) -> Color {
        if isEditing { return m3.onSurface }
        if active { return m3.onPrimary }
        if partiallySelected { return m3.primary }
        return m3.onSurfaceVariant
    }
}

// MARK: - Identifiable wrapper

struct AttendanceLink: Identifiable, Hashable {
    let id = UUID()
    let url: URL
}

// MARK: - Export Sheet (Material 3 tonal segmented options)

struct ExportSheet: View {
    let count: Int
    let onExport: (SessionRepository.ExportFormat) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.m3) private var m3

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("\(count) \(count == 1 ? "identity" : "identities") selected")
                        .font(.subheadline)
                        .foregroundStyle(m3.onSurfaceVariant)
                        .padding(.leading, 4)

                    VStack(spacing: 3) {
                        exportRow(
                            format: .fullJSON,
                            icon: "curlybraces",
                            title: "Full JSON",
                            subtitle: "Includes display names & groups — works on iOS & Android",
                            index: 0, total: 2
                        )
                        exportRow(
                            format: .rawCookies,
                            icon: "text.alignleft",
                            title: "Raw Cookies",
                            subtitle: "One cookie per line — credentials only",
                            index: 1, total: 2
                        )
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
            }
            .background(m3.surface.ignoresSafeArea())
            .preferHorizontalBarsOnCoverDisplay()
            .navigationTitle("Export to Clipboard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func exportRow(
        format: SessionRepository.ExportFormat,
        icon: String,
        title: String,
        subtitle: String,
        index: Int,
        total: Int
    ) -> some View {
        Button {
            onExport(format)
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(m3.primaryContainer)
                        .frame(width: 40, height: 40)
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(m3.primary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(m3.onSurface)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(m3.onSurfaceVariant)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 8)

                Image(systemName: "arrow.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(m3.onSurfaceVariant)
            }
            .padding(16)
            .background(m3.surfaceContainer, in: M3SegmentedShape.shape(index: index, total: total))
        }
        .buttonStyle(PressableButtonStyle())
    }
}
