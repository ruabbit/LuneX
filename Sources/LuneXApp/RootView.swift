import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let workspace: ProductWorkspaceReference
    #if os(macOS)
    @State private var platformLifecycle = PlatformLifecycleState()
    #endif

    var body: some View {
        platformRoot
            .task(id: workspace) {
                await appModel.loadInitialState(in: workspace)
                #if os(macOS)
                appModel.startHostMonitoring()
                #endif
            }
            .confirmationDialog(
                "Disconnect Stream?",
                isPresented: stopStreamConfirmationBinding,
                titleVisibility: .visible
            ) {
                Button("Disconnect", role: .destructive) {
                    _ = appModel.beginConfirmedStopStream(
                        in: workspace
                    )
                }
                .productActionTarget()
                .accessibilityLabel("Disconnect Stream")
                Button("Cancel", role: .cancel) {
                    _ = appModel.cancelStopStreamConfirmation(
                        in: workspace
                    )
                }
                #if os(macOS) || os(iOS)
                .keyboardShortcut(.cancelAction)
                #endif
                .productActionTarget()
                .accessibilityLabel("Cancel Disconnect")
            } message: {
                Text("Remote input and media playback will stop on this device.")
            }
            .sheet(isPresented: addHostSheetPresented) {
                AddHostSheet(workspace: workspace)
            }
    }

    @ViewBuilder
    private var platformRoot: some View {
        #if os(macOS)
        MacOSProductShell(
            workspace: workspace,
            platformLifecycle: platformLifecycle,
            onAddHost: presentAddHost
        )
            .onChange(
                of: appModel.ownsStreamPresentation(in: workspace),
                initial: true
            ) { _, isActive in
                if platformLifecycle.isStreamActive != isActive {
                    platformLifecycle.setStreamActive(isActive)
                }
            }
            .onChange(of: platformLifecycle.revision, initial: true) { _, _ in
                appModel.applyMacWorkspaceLifecycle(platformLifecycle, in: workspace)
            }
        #else
        navigationRoot
        #endif
    }

    @ViewBuilder
    private var navigationRoot: some View {
        #if os(iOS)
        if horizontalSizeClass == .compact {
            compactNavigation
        } else {
            splitNavigation
        }
        #else
        splitNavigation
        #endif
    }

    private var splitNavigation: some View {
        NavigationSplitView {
            SidebarNavigationList(selection: navigationSelectionBinding)
                .navigationTitle("LuneX")
                #if os(macOS)
                .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 280)
                #endif
        } detail: {
            content
                .navigationTitle(title)
                .toolbar {
                    ToolbarItemGroup {
                        Button {
                            presentAddHost()
                        } label: {
                            Label("Add Host", systemImage: "plus")
                        }
                        .productActionTarget()

                        Button {
                            _ = appModel.requestStopStreamConfirmation(
                                in: workspace
                            )
                        } label: {
                            Label("Disconnect", systemImage: "stop.fill")
                        }
                        .productActionTarget()
                        .disabled(appModel.session.phase == .disconnected)
                    }
                }
        }
    }

    #if os(iOS)
    private var compactNavigation: some View {
        TabView(selection: navigationSelectionBinding) {
            NavigationStack {
                LibraryDashboardView(
                    workspace: workspace,
                    onAddHost: presentAddHost
                )
                    .navigationTitle("Library")
                    .toolbar {
                        ToolbarItem(placement: .primaryAction) {
                            Button {
                                presentAddHost()
                            } label: {
                                Label("Add Host", systemImage: "plus")
                            }
                            .productActionTarget()
                        }
                    }
            }
            .tabItem {
                Label("Library", systemImage: "rectangle.grid.2x2")
            }
            .tag(AppNavigationSelection.library)

            NavigationStack {
                StreamWorkspaceView(
                    workspace: workspace
                )
                    .navigationTitle("Stream")
                    .toolbar {
                        ToolbarItem(placement: .primaryAction) {
                            Button {
                                _ = appModel.requestStopStreamConfirmation(
                                    in: workspace
                                )
                            } label: {
                                Label("Disconnect", systemImage: "stop.fill")
                            }
                            .productActionTarget()
                            .disabled(appModel.session.phase == .disconnected)
                        }
                    }
            }
            .tabItem {
                Label("Stream", systemImage: "play.rectangle")
            }
            .tag(AppNavigationSelection.stream)

            NavigationStack {
                DiagnosticsView()
                    .navigationTitle("Diagnostics")
            }
            .tabItem {
                Label("Diagnostics", systemImage: "waveform.path.ecg")
            }
            .tag(AppNavigationSelection.diagnostics)

            NavigationStack {
                SettingsView()
                    .navigationTitle("Settings")
            }
            .tabItem {
                Label("Settings", systemImage: "slider.horizontal.3")
            }
            .tag(AppNavigationSelection.settings)
        }
    }
    #endif

    @ViewBuilder
    private var content: some View {
        switch appModel.navigationSelection(in: workspace) {
        case .library:
            LibraryDashboardView(
                workspace: workspace,
                onAddHost: presentAddHost
            )
        case .stream:
            #if os(macOS)
            StreamWorkspaceView(
                workspace: workspace,
                platformLifecycle: platformLifecycle
            )
            #else
            StreamWorkspaceView(
                workspace: workspace
            )
            #endif
        case .diagnostics:
            DiagnosticsView()
        case .settings:
            SettingsView()
        }
    }

    private var title: String {
        switch appModel.navigationSelection(in: workspace) {
        case .library: "Library"
        case .stream: "Stream"
        case .diagnostics: "Diagnostics"
        case .settings: "Settings"
        }
    }

    private func presentAddHost() {
        _ = appModel.presentAddHostSheet(in: workspace)
    }

    private var navigationSelectionBinding: Binding<AppNavigationSelection> {
        Binding(
            get: { appModel.navigationSelection(in: workspace) },
            set: { selection in
                _ = appModel.setNavigationSelection(selection, in: workspace)
            }
        )
    }

    private var addHostSheetPresented: Binding<Bool> {
        Binding(
            get: { appModel.workspaceSheet(in: workspace) == .addHost },
            set: { isPresented in
                if !isPresented {
                    _ = appModel.dismissAddHostSheet(in: workspace)
                }
            }
        )
    }

    private var stopStreamConfirmationBinding: Binding<Bool> {
        Binding(
            get: {
                appModel.stopStreamConfirmationSessionID(
                    in: workspace
                ) != nil
            },
            set: { isPresented in
                if !isPresented {
                    _ = appModel.cancelStopStreamConfirmation(
                        in: workspace
                    )
                }
            }
        )
    }
}

private struct SidebarNavigationList: View {
    @Binding var selection: AppNavigationSelection

    var body: some View {
        #if os(macOS)
        List(selection: $selection) {
            navigationRows
        }
        #else
        List {
            Button {
                selection = .library
            } label: {
                NavigationRow(label: "Library", systemImage: "rectangle.grid.2x2", isSelected: selection == .library)
            }
            .productActionTarget()
            Button {
                selection = .stream
            } label: {
                NavigationRow(label: "Stream", systemImage: "play.rectangle", isSelected: selection == .stream)
            }
            .productActionTarget()
            Button {
                selection = .diagnostics
            } label: {
                NavigationRow(label: "Diagnostics", systemImage: "waveform.path.ecg", isSelected: selection == .diagnostics)
            }
            .productActionTarget()
            Button {
                selection = .settings
            } label: {
                NavigationRow(label: "Settings", systemImage: "slider.horizontal.3", isSelected: selection == .settings)
            }
            .productActionTarget()
        }
        #endif
    }

    @ViewBuilder
    private var navigationRows: some View {
        Label("Library", systemImage: "rectangle.grid.2x2")
            .tag(AppNavigationSelection.library)
        Label("Stream", systemImage: "play.rectangle")
            .tag(AppNavigationSelection.stream)
        Label("Diagnostics", systemImage: "waveform.path.ecg")
            .tag(AppNavigationSelection.diagnostics)
        Label("Settings", systemImage: "slider.horizontal.3")
            .tag(AppNavigationSelection.settings)
    }
}

private struct NavigationRow: View {
    let label: String
    let systemImage: String
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 8) {
            Label(label, systemImage: systemImage)
            Spacer(minLength: 8)
            if isSelected {
                Image(systemName: "checkmark")
                    .accessibilityHidden(true)
            }
        }
            .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityValue(isSelected ? "Selected" : "Not selected")
    }
}

private struct AddHostSheet: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedField: ProductKeyboardFocusTarget?
    let workspace: ProductWorkspaceReference

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: nameBinding)
                        .focused($focusedField, equals: .manualHostName)
                        .disabled(isSubmitting)
                        .accessibilityLabel("Host Name")

                    TextField("Address", text: addressBinding)
                        .focused($focusedField, equals: .manualHostAddress)
                        .disabled(isSubmitting)
                        .accessibilityLabel("Host Address")
                    #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                    #endif
                } footer: {
                    if let issue = submission.fieldIssue {
                        Label {
                            Text(issue.presentation.message)
                        } icon: {
                            Image(systemName: issue.presentation.systemImage)
                        }
                        .foregroundStyle(issue.severity == .error ? Color.red : Color.orange)
                    } else if isSubmitting {
                        ProgressView("Adding host...")
                    }
                }
            }
            .navigationTitle("Add Host")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismissSheet()
                    }
                    .disabled(isSubmitting)
                    .productActionTarget()
                    #if os(macOS) || os(iOS)
                    .keyboardShortcut(.cancelAction)
                    #endif
                    .accessibilityLabel("Cancel Add Host")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        Task {
                            let result = await appModel.addManualHost(in: workspace)
                            if result.shouldDismissSheet {
                                dismissSheet()
                            } else if result.fieldIssue != nil {
                                focusedField = .manualHostAddress
                            }
                        }
                    }
                    .disabled(isSubmitting)
                    .productActionTarget()
                    #if os(macOS) || os(iOS)
                    .keyboardShortcut(.defaultAction)
                    #endif
                    .accessibilityLabel("Add Host")
                }
            }
            .interactiveDismissDisabled(isSubmitting)
            .onAppear {
                focusedField = ProductKeyboardFocusPolicy.addHostInitialTarget
            }
            .onDisappear {
                guard !isSubmitting else { return }
                _ = appModel.dismissAddHostSheet(in: workspace)
            }
            #if os(macOS)
            .frame(
                minWidth: 380,
                idealWidth: 420,
                maxWidth: 480,
                minHeight: 240,
                idealHeight: 260
            )
            #endif
        }
    }

    private var draft: ManualHostDraft {
        appModel.workspaceState(for: workspace)?.hostLibrary.manualHostDraft
            ?? ManualHostDraft()
    }

    private var submission: ManualHostSubmissionState {
        appModel.workspaceState(for: workspace)?.hostLibrary.manualHostSubmission
            ?? .idle
    }

    private var isSubmitting: Bool { submission.isSubmitting }

    private var nameBinding: Binding<String> {
        Binding(
            get: { draft.name },
            set: { name in
                appModel.setManualHostDraft(
                    ManualHostDraft(name: name, address: draft.address),
                    in: workspace
                )
            }
        )
    }

    private var addressBinding: Binding<String> {
        Binding(
            get: { draft.address },
            set: { address in
                appModel.setManualHostDraft(
                    ManualHostDraft(name: draft.name, address: address),
                    in: workspace
                )
            }
        )
    }

    private func dismissSheet() {
        guard appModel.dismissAddHostSheet(in: workspace) else { return }
        dismiss()
    }
}

private struct LibraryDashboardView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let workspace: ProductWorkspaceReference
    let onAddHost: () -> Void

    var body: some View {
        GeometryReader { geometry in
            let layout = ProductLibraryDashboardLayout(
                horizontalSizeClassIsCompact: horizontalSizeClass == .compact,
                usesAccessibilityTextSize: dynamicTypeSize.isAccessibilitySize,
                availableWidth: geometry.size.width
            )
            ScrollView {
                dashboardContent(for: layout)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func dashboardContent(
        for layout: ProductLibraryDashboardLayout
    ) -> some View {
        switch layout {
        case .compact:
            LazyVStack(alignment: .leading, spacing: 16) {
                dashboardPanels
            }
            .padding()
            #if os(iOS)
            .padding(.bottom, 80)
            #endif
        case .wide:
            dashboardGrid
        }
    }

    @ViewBuilder
    private var dashboardPanels: some View {
        HostLibraryPanel(
            workspace: workspace,
            selectedHostID: selectedHostBinding,
            onAddHost: onAddHost
        )
        AppCatalogPanel(workspace: workspace)
        PairingPanel(workspace: workspace)
        StreamLaunchPanel(workspace: workspace)
    }

    private var dashboardGrid: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 16) {
            GridRow {
                HostLibraryPanel(
                    workspace: workspace,
                    selectedHostID: selectedHostBinding,
                    onAddHost: onAddHost
                )
                AppCatalogPanel(workspace: workspace)
            }
            GridRow {
                PairingPanel(workspace: workspace)
                StreamLaunchPanel(workspace: workspace)
            }
        }
        .padding()
    }

    private var selectedHostBinding: Binding<MoonlightHost.ID?> {
        Binding(
            get: { appModel.selectedHostID(in: workspace) },
            set: { hostID in
                _ = appModel.setSelectedHostID(hostID, in: workspace)
            }
        )
    }
}

private struct HostLibraryPanel: View {
    @Environment(AppModel.self) private var appModel
    let workspace: ProductWorkspaceReference
    @Binding var selectedHostID: MoonlightHost.ID?
    let onAddHost: () -> Void

    var body: some View {
        let library = appModel.workspaceState(for: workspace)?.hostLibrary
            ?? ProductHostLibraryWorkspaceState()
        let surface = ProductHostLibrarySurface(
            library: library,
            hostCount: appModel.hosts.count,
            selectedHost: appModel.selectedHost(in: workspace)
        )

        Panel {
            VStack(alignment: .leading, spacing: 12) {
                PanelHeader(title: "Hosts", systemImage: "desktopcomputer")

                switch surface.content {
                case .loading:
                    ProgressView("Loading hosts...")
                        .frame(maxWidth: .infinity, minHeight: 180)
                case .firstUse:
                    ContentUnavailableView(
                        "No Hosts",
                        systemImage: "desktopcomputer",
                        description: Text("Refresh discovery or add a host manually.")
                    )
                    .frame(minHeight: 180)
                case .failed:
                    hostLibraryFailure(library.refreshIssue)
                case .hosts:
                    List(selection: $selectedHostID) {
                        ForEach(appModel.hosts) { host in
                            HostRow(host: host)
                                .tag(host.id)
                                .contentShape(Rectangle())
                        }
                    }
                    .frame(minHeight: 240)
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        hostActionButtons(surface)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 8) {
                        hostActionButtons(surface)
                    }
                }

                if surface.content == .hosts,
                   let issue = surface.refreshIssue {
                    productIssueLabel(issue)
                    if issue.action?.kind == .refreshHosts {
                        Button {
                            Task {
                                await appModel.retryHostLibraryLoad(in: workspace)
                            }
                        } label: {
                            Label("Retry Host Refresh", systemImage: "arrow.clockwise")
                        }
                        .productActionTarget()
                    }
                }

                destructiveStatus(surface.destructive, workspace: workspace)
            }
        }
        .confirmationDialog(
            "Confirm Host Action",
            isPresented: hostConfirmationPresented,
            titleVisibility: .visible
        ) {
            if let confirmation = currentHostConfirmation {
                Button(
                    destructiveActionLabel(confirmation),
                    role: .destructive
                ) {
                    guard let admitted = appModel.beginHostDestructiveAction(
                        in: workspace
                    ) else { return }
                    Task {
                        await appModel.performHostDestructiveAction(admitted)
                    }
                }
                .productActionTarget()
                .accessibilityLabel(Text(destructiveActionLabel(confirmation)))
            }
            Button("Cancel", role: .cancel) {
                appModel.cancelHostDestructiveAction(in: workspace)
            }
            #if os(macOS) || os(iOS)
            .keyboardShortcut(.cancelAction)
            #endif
            .productActionTarget()
            .accessibilityLabel("Cancel Host Action")
        } message: {
            if let confirmation = currentHostConfirmation {
                Text(destructiveActionMessage(confirmation))
            }
        }
    }

    @ViewBuilder
    private func hostActionButtons(
        _ surface: ProductHostLibrarySurface
    ) -> some View {
        Button(action: onAddHost) {
            Label("Add Host", systemImage: "plus")
        }
        .productActionTarget()
        .disabled(!surface.canAddHost)

        Button {
            Task {
                await appModel.loadHosts(in: workspace)
            }
        } label: {
            Label("Refresh", systemImage: "arrow.clockwise")
        }
        .productActionTarget()
        .disabled(!surface.canRefresh)

        Button {
            appModel.requestHostTrustReset(in: workspace)
        } label: {
            Label("Reset Trust", systemImage: "checkmark.shield")
        }
        .productActionTarget()
        .disabled(!surface.canResetTrust)

        Button(role: .destructive) {
            appModel.requestHostRemoval(in: workspace)
        } label: {
            Label("Remove", systemImage: "trash")
        }
        .productActionTarget()
        .disabled(!surface.canRemove)
    }

    @ViewBuilder
    private func hostLibraryFailure(_ issue: ProductIssue?) -> some View {
        if let issue {
            ContentUnavailableView {
                Label {
                    Text(issue.presentation.title)
                } icon: {
                    Image(systemName: issue.presentation.systemImage)
                }
            } description: {
                Text(issue.presentation.message)
            } actions: {
                if issue.action?.kind == .refreshHosts {
                    Button {
                        Task {
                            await appModel.retryHostLibraryLoad(
                                in: workspace
                            )
                        }
                    } label: {
                        Label("Retry", systemImage: "arrow.clockwise")
                    }
                    .productActionTarget()
                }
            }
            .frame(minHeight: 180)
        } else {
            ContentUnavailableView(
                "Hosts Not Loaded",
                systemImage: "desktopcomputer.trianglebadge.exclamationmark",
                description: Text("Try refreshing the host library again.")
            )
            .frame(minHeight: 180)
        }
    }

    @ViewBuilder
    private func destructiveStatus(
        _ destructive: ProductHostDestructiveSurface,
        workspace: ProductWorkspaceReference
    ) -> some View {
        switch destructive {
        case .idle, .awaitingConfirmation:
            EmptyView()
        case let .performing(kind):
            ProgressView(
                kind == .remove ? "Removing host..." : "Resetting trust..."
            )
            .controlSize(.small)
        case let .failed(issue):
            productIssueLabel(issue)
            if issue.action != nil {
                Button {
                    appModel.retryHostDestructiveAction(in: workspace)
                } label: {
                    Label("Retry Host Action", systemImage: "arrow.clockwise")
                }
                .productActionTarget()
            }
        case let .completed(kind):
            Label(
                kind == .remove ? "Host removed" : "Trust reset",
                systemImage: "checkmark.circle"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private func productIssueLabel(_ issue: ProductIssue) -> some View {
        Label {
            Text(issue.presentation.message)
        } icon: {
            Image(systemName: issue.presentation.systemImage)
        }
        .font(.caption)
        .foregroundStyle(issue.severity == .error ? Color.red : Color.orange)
    }

    private var currentHostConfirmation: ProductHostDestructiveConfirmation? {
        guard case let .awaitingConfirmation(confirmation) =
            appModel.hostDestructiveState(
                for: workspace
            ) else { return nil }
        guard let state = appModel.workspaceState(for: workspace) else {
            return nil
        }
        switch state.presentation.dialog {
        case let .removeHost(dialogConfirmation),
             let .resetHostTrust(dialogConfirmation):
            guard dialogConfirmation == confirmation else { return nil }
        case .stopStream, nil:
            return nil
        }
        return confirmation
    }

    private var hostConfirmationPresented: Binding<Bool> {
        Binding(
            get: { currentHostConfirmation != nil },
            set: { isPresented in
                guard !isPresented,
                      appModel.hostDestructiveState(
                        for: workspace
                      )?.isPerforming != true else { return }
                appModel.cancelHostDestructiveAction(
                    in: workspace
                )
            }
        )
    }

    private func destructiveActionLabel(
        _ confirmation: ProductHostDestructiveConfirmation
    ) -> String {
        switch (confirmation.kind, confirmation.requiresSessionStop) {
        case (.remove, true):
            "Stop and Remove"
        case (.remove, false):
            "Remove Host"
        case (.resetTrust, true):
            "Stop and Reset Trust"
        case (.resetTrust, false):
            "Reset Trust"
        }
    }

    private func destructiveActionMessage(
        _ confirmation: ProductHostDestructiveConfirmation
    ) -> String {
        switch confirmation.kind {
        case .remove:
            confirmation.requiresSessionStop
                ? "The active stream will stop before this host, saved trust, and cached apps are removed."
                : "This removes the host, saved trust, and cached apps from this device."
        case .resetTrust:
            confirmation.requiresSessionStop
                ? "The active stream will stop before saved trust is cleared. The host remains in the library."
                : "Saved trust will be cleared. The host remains in the library."
        }
    }
}

private struct HostRow: View {
    let host: MoonlightHost

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: host.pairingState == .paired ? "checkmark.seal.fill" : "lock")
                .foregroundStyle(host.pairingState == .paired ? .green : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(host.name)
                    .font(.headline)
                Text(host.address.isEmpty ? "No address" : host.address)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(host.reachability.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(host.pairingState.rawValue.capitalized)
                    .font(.caption2)
                    .foregroundStyle(host.pairingState == .paired ? .green : .secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct PairingPanel: View {
    @Environment(AppModel.self) private var appModel
    #if os(macOS) || os(iOS)
    @FocusState private var focusedControl: ProductKeyboardFocusTarget?
    #endif
    let workspace: ProductWorkspaceReference

    var body: some View {
        let selectedHost = appModel.selectedHost(in: workspace)
        let pairing = appModel.pairingState(for: workspace) ?? PairingUIState()
        let surface = ProductPairingSurface(
            selectedHost: selectedHost,
            pairing: pairing,
            transportAvailable: appModel.isPairingTransportAvailable,
            isPINValid: appModel.isPairingPINValid(in: workspace)
        )

        Panel {
            VStack(alignment: .leading, spacing: 12) {
                PanelHeader(title: "Pairing", systemImage: "key")

                if let host = selectedHost {
                    Text(host.name)
                        .font(.headline)
                    pairingContent(
                        surface,
                        host: host,
                        workspace: workspace
                    )
                } else {
                    ContentUnavailableView("Select a Host", systemImage: "key")
                }
            }
        }
        #if os(macOS) || os(iOS)
        .focusable(
            ProductKeyboardFocusPolicy.pairingTarget(for: surface) == .pairingResult
        )
        .focused($focusedControl, equals: .pairingResult)
        .onChange(of: surface, initial: true) { _, surface in
            focusedControl = ProductKeyboardFocusPolicy.pairingTarget(for: surface)
        }
        #endif
    }

    @ViewBuilder
    private func pairingContent(
        _ surface: ProductPairingSurface,
        host: MoonlightHost,
        workspace: ProductWorkspaceReference
    ) -> some View {
        switch surface.phase {
        case .noHost:
            ContentUnavailableView("Select a Host", systemImage: "key")
        case .ready:
            Label("Ready to pair", systemImage: "lock.open")
                .foregroundStyle(.secondary)
            startPairingButton(host: host, workspace: workspace)
        case .unavailable:
            if let issue = surface.issue {
                issueLabel(issue)
            } else {
                Label(
                    "Authenticated pairing transport unavailable",
                    systemImage: "exclamationmark.shield"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        case .preparing:
            pairingProgress("Preparing secure pairing...", surface: surface, workspace: workspace)
        case .waitingForPIN:
            Label("Enter the four-digit PIN shown by the host.", systemImage: "number.square")
                .font(.caption)
                .foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    pairingPINField(workspace: workspace, maxWidth: 120)
                    submitPairingPINButton(
                        workspace: workspace,
                        enabled: surface.canSubmitPIN
                    )
                    cancelPairingButton(workspace: workspace)
                        .disabled(!surface.canCancel)
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 8) {
                    pairingPINField(workspace: workspace, maxWidth: .infinity)
                    submitPairingPINButton(
                        workspace: workspace,
                        enabled: surface.canSubmitPIN
                    )
                    cancelPairingButton(workspace: workspace)
                        .disabled(!surface.canCancel)
                }
            }
            if let issue = surface.issue {
                issueLabel(issue)
            }
        case .exchangingSecrets:
            pairingProgress("Exchanging pairing secrets...", surface: surface, workspace: workspace)
        case .verifyingServer:
            pairingProgress("Verifying host identity...", surface: surface, workspace: workspace)
        case .savingIdentity:
            pairingProgress("Saving verified identity...", surface: surface, workspace: workspace)
        case .completed:
            Label("Pairing complete", systemImage: "checkmark.shield")
                .font(.caption)
            Text("The verified host identity is saved on this device.")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .cancelled:
            if let issue = surface.issue {
                issueLabel(issue)
            } else {
                Label("Pairing cancelled", systemImage: "xmark.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if surface.canStart {
                startPairingButton(host: host, workspace: workspace)
            }
        case .failed:
            if let issue = surface.issue {
                issueLabel(issue)
            } else {
                Label(
                    "Pairing failed",
                    systemImage: "lock.trianglebadge.exclamationmark"
                )
                .font(.caption)
                .foregroundStyle(.orange)
            }
            if surface.canRetry {
                Button {
                    Task {
                        await appModel.retryPairing(in: workspace)
                    }
                } label: {
                    Label("Retry Pairing", systemImage: "arrow.clockwise")
                }
                .productActionTarget()
                #if os(macOS) || os(iOS)
                .keyboardShortcut(.defaultAction)
                #endif
                .accessibilityLabel("Retry Pairing")
                #if os(macOS) || os(iOS)
                .focused($focusedControl, equals: .pairingRetry)
                #endif
            }
        }
    }

    private func pairingPINBinding(
        workspace: ProductWorkspaceReference
    ) -> Binding<String> {
        Binding(
            get: { appModel.pairingState(for: workspace)?.pin ?? "" },
            set: { appModel.updatePairingPIN($0, in: workspace) }
        )
    }

    private func pairingPINField(
        workspace: ProductWorkspaceReference,
        maxWidth: CGFloat
    ) -> some View {
        TextField("PIN", text: pairingPINBinding(workspace: workspace))
            #if os(iOS)
            .keyboardType(.numberPad)
            #endif
            #if !os(tvOS)
            .textFieldStyle(.roundedBorder)
            #endif
            .frame(maxWidth: maxWidth)
            .accessibilityLabel("Pairing PIN")
            #if os(macOS) || os(iOS)
            .focused($focusedControl, equals: .pairingPIN)
            #endif
    }

    private func submitPairingPINButton(
        workspace: ProductWorkspaceReference,
        enabled: Bool
    ) -> some View {
        Button {
            Task {
                await appModel.submitPairingPIN(in: workspace)
            }
        } label: {
            Label("Submit PIN", systemImage: "checkmark")
        }
        .disabled(!enabled)
        .productActionTarget()
        #if os(macOS) || os(iOS)
        .keyboardShortcut(.defaultAction)
        #endif
        .accessibilityLabel("Submit Pairing PIN")
    }

    private func startPairingButton(
        host: MoonlightHost,
        workspace: ProductWorkspaceReference
    ) -> some View {
        Button {
            Task {
                await appModel.beginPairing(host: host, in: workspace)
            }
        } label: {
            Label("Start Pairing", systemImage: "lock.open")
        }
        .productActionTarget()
        #if os(macOS) || os(iOS)
        .keyboardShortcut(.defaultAction)
        #endif
        .accessibilityLabel("Start Pairing")
        #if os(macOS) || os(iOS)
        .focused($focusedControl, equals: .pairingStart)
        #endif
    }

    private func cancelPairingButton(
        workspace: ProductWorkspaceReference
    ) -> some View {
        Button {
            Task {
                await appModel.cancelPairing(in: workspace)
            }
        } label: {
            Label("Cancel", systemImage: "xmark")
        }
        .productActionTarget()
        #if os(macOS) || os(iOS)
        .keyboardShortcut(.cancelAction)
        #endif
        .accessibilityLabel("Cancel Pairing")
    }

    private func pairingProgress(
        _ title: LocalizedStringKey,
        surface: ProductPairingSurface,
        workspace: ProductWorkspaceReference
    ) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                pairingProgressStatus(title)
                cancelPairingButton(workspace: workspace)
                    .disabled(!surface.canCancel)
            }
            .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 8) {
                pairingProgressStatus(title)
                cancelPairingButton(workspace: workspace)
                    .disabled(!surface.canCancel)
            }
        }
    }

    @ViewBuilder
    private func pairingProgressStatus(
        _ title: LocalizedStringKey
    ) -> some View {
        #if os(macOS) || os(iOS)
        ProgressView(title)
            .controlSize(.small)
            .focusable()
            .focused($focusedControl, equals: .pairingProgress)
            .accessibilityLabel(Text(title))
        #else
        ProgressView(title)
            .controlSize(.small)
        #endif
    }

    private func issueLabel(_ issue: ProductIssue) -> some View {
        Label {
            Text(issue.presentation.message)
        } icon: {
            Image(systemName: issue.presentation.systemImage)
        }
        .font(.caption)
        .foregroundStyle(issue.severity == .error ? Color.red : Color.orange)
    }
}

private struct AppCatalogPanel: View {
    @Environment(AppModel.self) private var appModel
    let workspace: ProductWorkspaceReference

    var body: some View {
        let selectedHost = appModel.selectedHost(in: workspace)
        let catalog = appModel.catalogState(for: workspace)
            ?? ProductAppCatalogWorkspaceState()
        let surface = ProductAppCatalogSurface(
            catalog: catalog,
            selectedHost: selectedHost,
            appCount: appModel.selectedApps(in: workspace).count
        )

        Panel {
            VStack(alignment: .leading, spacing: 12) {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        PanelHeader(title: "Apps", systemImage: "square.grid.3x3")
                        Spacer()
                        refreshAppsButton(surface)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 8) {
                        PanelHeader(title: "Apps", systemImage: "square.grid.3x3")
                        refreshAppsButton(surface)
                    }
                }

                if surface.showsApps {
                    appGrid(workspace: workspace)
                } else {
                    emptyCatalogContent(surface, workspace: workspace)
                }

                catalogStatus(surface, workspace: workspace)

                if let date = catalog.updatedAt {
                    Text("Updated \(date.formatted(date: .omitted, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func refreshAppsButton(
        _ surface: ProductAppCatalogSurface
    ) -> some View {
        Button {
            Task {
                await appModel.refreshAppsForSelectedHost(in: workspace)
            }
        } label: {
            Label("Refresh Apps", systemImage: "arrow.down.circle")
        }
        .productActionTarget()
        .disabled(!surface.canRefresh)
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private func emptyCatalogContent(
        _ surface: ProductAppCatalogSurface,
        workspace: ProductWorkspaceReference
    ) -> some View {
        switch surface.content {
        case .unavailable:
            ContentUnavailableView("Select a Host", systemImage: "square.grid.3x3")
                .frame(minHeight: 240)
        case .requiresPairing:
            ContentUnavailableView(
                "Pairing Required",
                systemImage: "lock",
                description: Text("Pair this host before loading its apps.")
            )
            .frame(minHeight: 240)
        case .idle:
            ContentUnavailableView(
                "Apps Not Loaded",
                systemImage: "square.grid.3x3",
                description: Text("Refresh this host to load its apps.")
            )
            .frame(minHeight: 240)
        case .loading, .loadingCached:
            ProgressView("Loading apps...")
                .frame(maxWidth: .infinity, minHeight: 240)
        case let .empty(source):
            ContentUnavailableView(
                source == .current ? "No Apps" : "No Saved Apps",
                systemImage: "square.grid.3x3",
                description: Text(
                    source == .current
                        ? "The host returned an empty app list."
                        : "Refresh this host to load its apps."
                )
            )
            .frame(minHeight: 240)
        case .failed:
            if let issue = surface.issue {
                ContentUnavailableView {
                    Label {
                        Text(issue.presentation.title)
                    } icon: {
                        Image(systemName: issue.presentation.systemImage)
                    }
                } description: {
                    Text(issue.presentation.message)
                } actions: {
                    if surface.canRetry {
                        Button {
                            Task {
                                await appModel.retryAppCatalog(in: workspace)
                            }
                        } label: {
                            Label("Retry", systemImage: "arrow.clockwise")
                        }
                        .productActionTarget()
                    }
                }
                .frame(minHeight: 240)
            } else {
                ContentUnavailableView(
                    "Apps Not Updated",
                    systemImage: "square.grid.3x3",
                    description: Text("Try refreshing the app catalog again.")
                )
                .frame(minHeight: 240)
            }
        case .cached, .current:
            EmptyView()
        }
    }

    @ViewBuilder
    private func catalogStatus(
        _ surface: ProductAppCatalogSurface,
        workspace: ProductWorkspaceReference
    ) -> some View {
        switch surface.content {
        case .loadingCached:
            ProgressView("Updating apps...")
                .controlSize(.small)
        case .cached:
            Label("Saved app list", systemImage: "clock.arrow.circlepath")
                .foregroundStyle(.secondary)
        case .current:
            Label("Current app list", systemImage: "checkmark.circle")
                .foregroundStyle(.secondary)
        case .requiresPairing(hasCachedApps: true):
            Label("Saved apps require pairing", systemImage: "lock")
                .foregroundStyle(.secondary)
        case .failed(hasCachedApps: true):
            if let issue = surface.issue {
                issueLabel(issue)
            }
            if surface.canRetry {
                Button {
                    Task {
                        await appModel.retryAppCatalog(in: workspace)
                    }
                } label: {
                    Label("Retry App Refresh", systemImage: "arrow.clockwise")
                }
                .productActionTarget()
            }
        default:
            EmptyView()
        }
    }

    private func appGrid(
        workspace: ProductWorkspaceReference
    ) -> some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 150), spacing: 12)],
            spacing: 12
        ) {
            ForEach(appModel.selectedApps(in: workspace)) { app in
                Button {
                    appModel.select(app: app, in: workspace)
                } label: {
                    RemoteAppTile(
                        app: app,
                        isSelected: appModel.selectedAppID(in: workspace) == app.id
                    )
                }
                .buttonStyle(.plain)
                .productActionTarget()
                .accessibilityValue(
                    appModel.selectedAppID(in: workspace) == app.id
                        ? "Selected"
                        : "Not selected"
                )
            }
        }
        .frame(minHeight: 240, alignment: .top)
    }

    private func issueLabel(_ issue: ProductIssue) -> some View {
        Label {
            Text(issue.presentation.message)
        } icon: {
            Image(systemName: issue.presentation.systemImage)
        }
        .font(.caption)
        .foregroundStyle(issue.severity == .error ? Color.red : Color.orange)
    }
}

private struct RemoteAppTile: View {
    let app: RemoteApp
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(.quaternary)
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                Image(systemName: app.supportsHDR ? "sparkles.tv" : "app")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
            Text(app.name)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
            if isSelected {
                Label("Selected", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
            }
            if app.supportsHDR {
                Label("HDR", systemImage: "sun.max")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(isSelected ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
        }
    }
}

private struct StreamLaunchPanel: View {
    @Environment(AppModel.self) private var appModel
    let workspace: ProductWorkspaceReference

    var body: some View {
        let selectedHost = appModel.selectedHost(in: workspace)
        let selectedApp = appModel.selectedApp(in: workspace)
        let commands = appModel.sessionCommandState(in: workspace)
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                PanelHeader(title: "Launch", systemImage: "play.fill")

                if let host = selectedHost, let app = selectedApp {
                    LabeledContent("Host", value: host.name)
                    LabeledContent("App", value: app.name)
                    LabeledContent("Mode", value: "\(appModel.settings.stream.width)x\(appModel.settings.stream.height)x\(appModel.settings.stream.frameRate)")
                    LabeledContent("Bitrate", value: "\(appModel.settings.stream.bitrateKbps / 1000) Mbps")
                    LabeledContent("HDR", value: appModel.settings.stream.hdrEnabled && app.supportsHDR ? "Requested" : "Off")

                    if appModel.isStreamTransportAvailable {
                        if appModel.hasActiveStreamSession {
                            Button(role: .destructive) {
                                _ = appModel.requestStopStreamConfirmation(
                                    in: workspace
                                )
                            } label: {
                                Label("Stop Stream", systemImage: "stop.circle")
                            }
                            .productActionTarget()
                            .disabled(commands.stop != .available)
                        } else {
                            Button {
                                Task {
                                    await appModel.launchSelectedApp(in: workspace)
                                }
                            } label: {
                                Label(
                                    appModel.streamLaunchUI.isLaunching ? "Launching" : "Launch Stream",
                                    systemImage: "play.circle.fill"
                                )
                            }
                            .buttonStyle(.borderedProminent)
                            .productActionTarget()
                            .disabled(commands.launch != .available || host.pairingState != .paired)
                        }
                    } else {
                        Label("Moonlight media transport unavailable", systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                } else {
                    ContentUnavailableView("Select an App", systemImage: "play.fill")
                }

                if let issue = appModel.streamProductIssue(in: workspace) {
                    Label {
                        Text(issue.presentation.message)
                    } icon: {
                        Image(systemName: issue.presentation.systemImage)
                    }
                    .font(.caption)
                    .foregroundStyle(
                        issue.severity == .error ? Color.red : Color.orange
                    )
                    if let action = issue.action {
                        Button {
                            Task {
                                await appModel.performProductAction(action)
                            }
                        } label: {
                            Label {
                                Text(action.kind.title)
                            } icon: {
                                Image(systemName: "arrow.forward.circle")
                            }
                        }
                        .productActionTarget()
                        .disabled(!appModel.canPerformProductAction(action))
                    }
                }
            }
        }
    }
}

struct StreamWorkspaceView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotionEnabled
    let workspace: ProductWorkspaceReference
    #if os(macOS)
    let platformLifecycle: PlatformLifecycleState
    #endif
    #if os(tvOS)
    @FocusState private var tvFocusedControl: ProductTVStreamFocusTarget?
    #endif

    var body: some View {
        GeometryReader { geometry in
            let layout = ProductStreamWorkspaceLayout(
                horizontalSizeClassIsCompact: horizontalSizeClass == .compact,
                usesAccessibilityTextSize: dynamicTypeSize.isAccessibilitySize,
                availableWidth: geometry.size.width
            )

            ZStack(alignment: .topLeading) {
            #if os(macOS)
            MetalStreamSurface(
                renderState: appModel.renderState,
                renderRevision: appModel.renderState.revision,
                presentationSource: appModel.videoPresentationSource,
                lifecycle: platformLifecycle,
                inputPolicy: appModel.macInputSurfacePolicy,
                inputSampleHandler: { sample in
                    _ = appModel.submitMacPlatformInput(
                        sample,
                        in: workspace
                    )
                },
                captureExitHandler: {
                    appModel.exitMacRelativePointerCapture(in: workspace)
                },
                diagnosticLease: hdrPresentationDiagnosticLease
            )
                .ignoresSafeArea()
            #elseif os(iOS)
            MetalStreamSurface(
                renderState: appModel.renderState,
                presentationSource: appModel.videoPresentationSource,
                userAllowsHDR: appModel.settings.stream.hdrEnabled,
                diagnosticLease: hdrPresentationDiagnosticLease,
                attachmentUpdateHandler: { update in
                    appModel.receiveMobileSurfaceAttachment(
                        surfaceGeneration: update.surfaceGeneration,
                        isAttached: update.attachment != nil
                    )
                },
                sceneLifecycleUpdateHandler: { update in
                    appModel.receiveMobileSceneLifecycle(update)
                },
                sceneWindowSnapshotHandler: { snapshot in
                    appModel.receiveMobileSceneWindowSnapshot(snapshot)
                },
                displayEDREventHandler: { event in
                    appModel.receiveMobileDisplayEDREvent(event)
                }
            )
                .ignoresSafeArea()
            #elseif os(tvOS)
            MetalStreamSurface(
                renderState: appModel.renderState,
                presentationSource: appModel.videoPresentationSource,
                userAllowsHDR: appModel.settings.stream.hdrEnabled,
                diagnosticLease: hdrPresentationDiagnosticLease,
                platformPresentationOwner:
                    appModel.tvVisionMetalPresentationOwner,
                geometryBindingUpdateHandler: { update in
                    appModel.receiveTVVisionGeometryUpdate(update)
                },
                displayHDREventHandler: { event in
                    appModel.receiveTVOSDisplayHDREvent(event)
                },
                remotePressEventHandler: { event in
                    appModel.receiveTVRemoteSurfacePressEvent(
                        event,
                        in: workspace
                    )
                },
                reservedRemoteCommandHandler: { command in
                    appModel.receiveTVRemoteReservedCommand(
                        command,
                        in: workspace
                    )
                }
            )
                .ignoresSafeArea()
                .focusable()
                .focused($tvFocusedControl, equals: .streamSurface)
            #else
            MetalStreamSurface(
                renderState: appModel.renderState,
                presentationSource: appModel.videoPresentationSource,
                userAllowsHDR: appModel.settings.stream.hdrEnabled,
                diagnosticLease: hdrPresentationDiagnosticLease,
                platformPresentationOwner:
                    appModel.tvVisionMetalPresentationOwner,
                visionInputCaptureEnabled:
                    appModel.visionInputCaptureEnabled(in: workspace),
                geometryBindingUpdateHandler: { update in
                    appModel.receiveTVVisionGeometryUpdate(update)
                },
                displayHDREventHandler: { event in
                    appModel.receiveTVVisionDisplayHDREvent(event)
                },
                visionSurfaceInputEventHandler: { event in
                    appModel.receiveVisionSurfaceInputEvent(
                        event,
                        in: workspace
                    )
                },
                visionSystemInteractionEventHandler: { event in
                    appModel.receiveVisionSystemInteractionEvent(
                        event,
                        in: workspace
                    )
                }
            )
                .ignoresSafeArea()
            #endif

                #if os(macOS)
                if case .connecting = appModel.session.phase {
                    VStack(spacing: 16) {
                        ProgressView(appModel.session.phase.label)
                            .foregroundStyle(.white).tint(.white)
                        if appModel.streamOverlayVisibility(in: workspace) == .hidden,
                           appModel.sessionCommandState(in: workspace).stop == .available {
                            Button("Cancel Connection") {
                                _ = appModel.requestStopStreamConfirmation(in: workspace)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                #endif

                if appModel.streamOverlayVisibility(in: workspace) == .visible {
                    Group {
                        #if os(tvOS)
                        StreamStatusOverlay(
                            workspace: workspace,
                            layout: layout,
                            tvFocusedControl: $tvFocusedControl
                        )
                        #else
                        StreamStatusOverlay(
                            workspace: workspace,
                            layout: layout
                        )
                        #endif
                    }
                    .transition(streamOverlayTransition)
                    .frame(maxWidth: streamOverlayMaximumWidth(
                        in: geometry.size,
                        layout: layout
                    ))
                    .frame(maxHeight: overlayMaximumHeight(
                        in: geometry.size,
                        layout: layout
                    ), alignment: overlayContentAlignment(for: layout))
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: .infinity,
                        alignment: streamOverlayAlignment(for: layout)
                    )
                    .safeAreaPadding(16)
                } else if appModel.hasActiveStreamSession {
                    #if !os(tvOS) && !os(macOS)
                    Button {
                        _ = appModel.setStreamOverlayVisibility(
                            .visible,
                            in: workspace
                        )
                    } label: {
                        Image(systemName: "eye")
                    }
                    .buttonStyle(.bordered)
                    .productActionTarget()
                    .accessibilityLabel("Show Stream Controls")
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: .infinity,
                        alignment: .top
                    )
                    .safeAreaPadding(16)
                    #endif
                }

                if appModel.settings.input.showVirtualController,
                   appModel.session.isStreaming,
                   appModel.streamOverlayVisibility(in: workspace) == .hidden {
                    VirtualControllerOverlay()
                        .padding(18)
                        .frame(
                            maxWidth: .infinity,
                            maxHeight: .infinity,
                            alignment: .bottom
                        )
                }
            }
            .background(Color.black)
            .animation(
                streamOverlayAnimation,
                value: appModel.streamOverlayVisibility(in: workspace)
            )
            #if os(tvOS)
            .onAppear {
                appModel.setTVStreamWorkspaceVisible(true, in: workspace)
                updateTVFocus(
                    for: appModel.streamOverlayVisibility(in: workspace)
                )
            }
            .onDisappear {
                appModel.setTVStreamWorkspaceVisible(false, in: workspace)
                tvFocusedControl = nil
            }
            .onChange(
                of: appModel.streamOverlayVisibility(in: workspace),
                initial: true
            ) { _, visibility in
                updateTVFocus(for: visibility)
            }
            #endif
        }
    }

    private var streamOverlayTransition: AnyTransition {
        switch ProductInteractionAccessibilityPolicy.transitionStyle(
            reduceMotionEnabled: reduceMotionEnabled
        ) {
        case .immediate:
            .identity
        case .opacity:
            .opacity
        }
    }

    private var streamOverlayAnimation: Animation? {
        switch ProductInteractionAccessibilityPolicy.transitionStyle(
            reduceMotionEnabled: reduceMotionEnabled
        ) {
        case .immediate:
            nil
        case .opacity:
            .easeInOut(duration: 0.18)
        }
    }

    #if os(tvOS)
    private func updateTVFocus(
        for visibility: ProductStreamOverlayVisibility
    ) {
        tvFocusedControl = ProductTVStreamFocusPolicy.target(
            overlayVisibility: visibility,
            presentation: appModel.tvStreamControlPresentationState(
                in: workspace
            )
        )
    }
    #endif

    private func streamOverlayAlignment(
        for layout: ProductStreamWorkspaceLayout
    ) -> Alignment {
        layout == .compact ? .bottom : .top
    }

    private func overlayContentAlignment(
        for layout: ProductStreamWorkspaceLayout
    ) -> Alignment {
        layout == .compact ? .bottom : .top
    }

    private func streamOverlayMaximumWidth(
        in size: CGSize,
        layout: ProductStreamWorkspaceLayout
    ) -> CGFloat {
        guard layout == .wide else { return .infinity }
        return min(760, max(560, size.width - 32))
    }

    private func overlayMaximumHeight(
        in size: CGSize,
        layout: ProductStreamWorkspaceLayout
    ) -> CGFloat {
        guard size.height.isFinite, size.height > 0 else { return 0 }
        let fraction = layout == .compact ? 0.48 : 0.82
        return size.height * fraction
    }

    private var hdrPresentationDiagnosticLease: HDRPresentationDiagnosticLease {
        HDRPresentationDiagnosticLease(
            claim: { ownerID in
                appModel.claimHDRPresentationDiagnosticOwnership(ownerID)
            },
            publish: { ownerID, state in
                appModel.enqueueHDRPresentationDiagnostic(
                    state,
                    ownerID: ownerID
                )
            },
            release: { ownerID in
                appModel.releaseHDRPresentationDiagnosticOwnership(ownerID)
            }
        )
    }
}

private struct StreamStatusOverlay: View {
    @Environment(AppModel.self) private var appModel
    #if os(macOS) || os(iOS)
    @FocusState private var focusedControl: ProductKeyboardFocusTarget?
    #endif
    let workspace: ProductWorkspaceReference
    let layout: ProductStreamWorkspaceLayout
    #if os(tvOS)
    let tvFocusedControl: FocusState<ProductTVStreamFocusTarget?>.Binding
    #endif

    var body: some View {
        Group {
            switch layout {
            case .compact:
                ScrollView {
                    overlayContent
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
            case .wide:
                overlayContent
            }
        }
        .padding(12)
        .background(.thinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        #if os(macOS) || os(iOS)
        .onAppear {
            focusedControl = ProductKeyboardFocusPolicy.streamOverlayInitialTarget
        }
        #endif
    }

    @ViewBuilder
    private var overlayContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            #if os(tvOS)
            TVStreamControls(
                workspace: workspace,
                workspaceLayout: layout,
                focusedControl: tvFocusedControl
            )
            #elseif os(visionOS)
            VisionStreamControls(workspace: workspace, workspaceLayout: layout)
            #elseif os(macOS)
            macOSOverlayContent
            #else
            switch layout {
            case .compact:
                compactCommandHeader
            case .wide:
                wideCommandHeader
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    statusPills
                }
                VStack(alignment: .leading, spacing: 6) {
                    statusPills
                }
            }

            Text(
                appModel.diagnostics.latestStreamActionableEvent?.message
                    ?? appModel.diagnostics.latestSummary
            )
                .font(.caption)
                .foregroundStyle(.secondary)
            #endif
        }
    }

    #if os(macOS)
    private var macOSOverlayContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Label {
                        HStack(spacing: 5) {
                            Text(streamApplicationName)
                                .font(.headline)
                            if let streamHostName {
                                Text("on \(streamHostName)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } icon: {
                        Image(systemName: appModel.session.isStreaming
                            ? "dot.radiowaves.left.and.right"
                            : "hourglass")
                    }
                    Text(streamProfileSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Spacer(minLength: 12)
                macOSCommandButtons
            }

            Divider()

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 20) {
                    macOSPointerControl
                    macOSScalingControl
                    macOSHDRControl
                    macOSSpatialAudioControl
                }
                VStack(alignment: .leading, spacing: 12) {
                    macOSPointerControl
                    macOSScalingControl
                    macOSHDRControl
                    macOSSpatialAudioControl
                }
            }

            if !appModel.session.isStreaming,
               let message = macOSStreamActionableMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var macOSCommandButtons: some View {
        let stopState = appModel.sessionCommandState(in: workspace).stop
        return HStack(spacing: 8) {
            Button {
                _ = appModel.setStreamOverlayVisibility(
                    .hidden,
                    in: workspace
                )
            } label: {
                Image(systemName: "chevron.up")
            }
            .buttonStyle(.bordered)
            .productActionTarget()
            .keyboardShortcut(.cancelAction)
            .help("Hide Stream Controls")
            .accessibilityLabel("Hide Stream Controls")
            .focused($focusedControl, equals: .streamHideControls)

            Button(role: .destructive) {
                _ = appModel.requestStopStreamConfirmation(in: workspace)
            } label: {
                if stopState == .inProgress {
                    ProgressView().controlSize(.small)
                    Text("Disconnecting...")
                } else {
                    Label("Disconnect", systemImage: "xmark.circle")
                }
            }
            .buttonStyle(.bordered)
            .productActionTarget()
            .disabled(stopState != .available)
            .accessibilityLabel("Disconnect Stream")
            .focused($focusedControl, equals: .streamDisconnect)
        }
    }

    private var macOSPointerControl: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("Pointer mode", systemImage: "cursorarrow.motionlines")
                .font(.caption)
                .foregroundStyle(.secondary)
            Picker("Pointer mode", selection: pointerModeBinding) {
                Text("Direct").tag(false)
                Text("Relative").tag(true)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 156)
        }
    }

    private var macOSScalingControl: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("Scaling", systemImage: "arrow.up.left.and.arrow.down.right")
                .font(.caption)
                .foregroundStyle(.secondary)
            Picker("Scaling", selection: scalingBinding) {
                Text("Fit").tag(RenderScaleMode.fit)
                Text("Fill").tag(RenderScaleMode.fill)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 128)
        }
    }

    private var macOSHDRControl: some View {
        let content = appModel.hdrPresentationStatus.content
        return VStack(alignment: .leading, spacing: 3) {
            Toggle(isOn: hdrEnabledBinding) {
                Label("HDR / EDR", systemImage: "sun.max")
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .accessibilityLabel("HDR and EDR")
            .accessibilityValue(
                Text("\(appModel.settings.stream.hdrEnabled ? "Enabled" : "Disabled"). \(content.accessibilityValue)")
            )
            if appModel.settings.stream.hdrEnabled, appModel.hdrPresentationStatus != .edr,
               appModel.hdrPresentationStatus != .inactive {
                Text(content.overlayLabel).font(.caption2).foregroundStyle(.secondary)
                    .help(content.detail)
            }
        }
        .help(content.detail)
    }

    private var macOSSpatialAudioControl: some View {
        let content = appModel.spatialAudioPresentationStatus.content
        return VStack(alignment: .leading, spacing: 3) {
            Toggle(isOn: spatialAudioEnabledBinding) {
                Label("Spatial audio", systemImage: "wave.3.right.circle")
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .accessibilityValue(spatialAudioAccessibilityValue(content))

            if let issue = macOSSpatialAudioIssue {
                Text(issue)
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Spatial audio status")
            }
        }
        .frame(maxWidth: 210, alignment: .leading)
    }

    private var macOSSpatialAudioIssue: LocalizedStringResource? {
        guard appModel.settings.audio.spatialAudioEnabled else { return nil }

        let status = appModel.spatialAudioPresentationStatus
        if let fallback = status.fallback {
            switch fallback {
            case .userDisabled:
                return nil
            case .missingEntitlement:
                return "Head tracking unavailable in this build; fixed spatial audio is active."
            case .unreadableEntitlement:
                return "Head tracking capability could not be verified; fixed spatial audio is active."
            default:
                return fallback.detail
            }
        }
        return status.mode == .failed ? status.content.detail : nil
    }

    private var macOSStreamActionableMessage: String? {
        guard let event = appModel.diagnostics.latestStreamActionableEvent else {
            return nil
        }
        if event.code.hasPrefix("spatial_audio_"), macOSSpatialAudioIssue != nil {
            return nil
        }
        return event.message
    }

    private var streamApplicationName: String {
        appModel.selectedApp(in: workspace)?.name ?? appModel.session.phase.label
    }

    private var streamHostName: String? {
        appModel.selectedHost(in: workspace)?.name
    }

    private var streamProfileSummary: String {
        guard let profile = appModel.streamLaunchUI.negotiatedProfile else {
            return "Negotiating stream..."
        }
        let video = "\(profile.width) × \(profile.height) · \(profile.frameRate) fps"
        guard let bitrate = profile.targetBitrateKbps else { return video }
        return "\(video) · \(bitrate / 1_000) Mbps target"
    }

    private var pointerModeBinding: Binding<Bool> {
        Binding(
            get: { appModel.settings.input.preferRelativeMouseMode },
            set: { enabled in
                appModel.settings.input.preferRelativeMouseMode = enabled
                persistSettings()
            }
        )
    }

    private var scalingBinding: Binding<RenderScaleMode> {
        Binding(
            get: { appModel.settings.stream.scaleMode },
            set: { mode in
                appModel.settings.stream.scaleMode = mode
                persistSettings()
            }
        )
    }

    private var hdrEnabledBinding: Binding<Bool> {
        Binding(
            get: { appModel.settings.stream.hdrEnabled },
            set: { enabled in
                appModel.settings.stream.hdrEnabled = enabled
                persistSettings()
            }
        )
    }

    private var spatialAudioEnabledBinding: Binding<Bool> {
        Binding(
            get: { appModel.settings.audio.spatialAudioEnabled },
            set: { enabled in
                Task {
                    let preferences = SessionSpatialAudioPreferences(
                        spatialAudioEnabled: enabled,
                        headTrackingEnabled:
                            appModel.settings.audio.headTrackingEnabled
                    )
                    do {
                        try await appModel.updateSpatialAudioPreferences(
                            preferences
                        )
                        await appModel.saveSettings()
                    } catch {
                        appModel.diagnostics.record(
                            ApplicationDiagnosticFactory.streamFailure(error)
                        )
                    }
                }
            }
        )
    }

    private func persistSettings() {
        Task {
            await appModel.saveSettings()
        }
    }
    #endif

    private var compactCommandHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            streamPhaseLabel
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    localCommandButtons
                }
                VStack(alignment: .leading, spacing: 8) {
                    localCommandButtons
                }
            }
        }
    }

    private var wideCommandHeader: some View {
        HStack(spacing: 10) {
            streamPhaseLabel
            Spacer(minLength: 16)
            localCommandButtons
        }
    }

    private var streamPhaseLabel: some View {
        Label(
            appModel.session.phase.label,
            systemImage: appModel.session.isStreaming
                ? "dot.radiowaves.left.and.right"
                : "moon"
        )
        .font(.headline)
    }

    @ViewBuilder
    private var localCommandButtons: some View {
        #if os(iOS)
        MobilePictureInPictureCommandButton()
        #endif
        Button {
            _ = appModel.setStreamOverlayVisibility(
                .hidden,
                in: workspace
            )
        } label: {
            Label("Hide Controls", systemImage: "eye.slash")
        }
        .productActionTarget()
        #if os(macOS) || os(iOS)
        .keyboardShortcut(.cancelAction)
        #endif
        .accessibilityLabel("Hide Stream Controls")
        #if os(macOS) || os(iOS)
        .focused($focusedControl, equals: .streamHideControls)
        #endif
        Button {
            _ = appModel.requestStopStreamConfirmation(in: workspace)
        } label: {
            Label("Disconnect", systemImage: "xmark.circle")
        }
        .productActionTarget()
        .disabled(appModel.session.phase == .disconnected)
        .accessibilityLabel("Disconnect Stream")
        #if os(macOS) || os(iOS)
        .focused($focusedControl, equals: .streamDisconnect)
        #endif
    }

    #if os(iOS)
    @ViewBuilder
    private var statusPills: some View {
        let spatialContent = appModel.spatialAudioPresentationStatus.content

        let mobileStatus = appModel.mobileExperiencePresentationStatus
        MobileActualStatusPill(
            content: mobileSceneStatusContent(mobileStatus.scene)
        )
        MobileActualStatusPill(
            content: mobilePictureInPictureStatusContent(
                mobileStatus.pictureInPicture
            )
        )
        MobileActualStatusPill(
            content: mobileContinuityStatusContent(mobileStatus.continuity)
        )
        MobileActualStatusPill(
            content: mobileDisplayStatusContent(mobileStatus.display)
        )
        StatusPill(
            label: spatialContent.overlayLabel,
            systemImage: spatialContent.systemImage
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Spatial audio presentation")
        .accessibilityValue(spatialAudioAccessibilityValue(spatialContent))
    }
    #endif
}

#if os(tvOS)
private struct TVStreamControls: View {
    @Environment(AppModel.self) private var appModel
    let workspace: ProductWorkspaceReference
    let workspaceLayout: ProductStreamWorkspaceLayout
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let focusedControl: FocusState<ProductTVStreamFocusTarget?>.Binding

    var body: some View {
        let state = appModel.tvStreamControlPresentationState(in: workspace)

        VStack(alignment: .leading, spacing: 18) {
            commandHeader
            .focusSection()

            Text("Actual Stream State")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            statusRows(state)
        }
        .frame(maxWidth: 980, alignment: .leading)
        .defaultFocus(focusedControl, .hideControls)
    }

    @ViewBuilder
    private var commandHeader: some View {
        switch controlsLayout {
        case .compact:
            VStack(alignment: .leading, spacing: 12) {
                streamPhaseLabel
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) {
                        commandButtons
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        commandButtons
                    }
                }
            }
        case .wide:
            HStack(spacing: 14) {
                streamPhaseLabel
                Spacer(minLength: 28)
                commandButtons
            }
        }
    }

    private var streamPhaseLabel: some View {
        Label(
            appModel.session.phase.label,
            systemImage: appModel.session.isStreaming
                ? "dot.radiowaves.left.and.right"
                : "moon"
        )
        .font(.headline)
    }

    @ViewBuilder
    private var commandButtons: some View {
        Button {
            _ = appModel.setStreamOverlayVisibility(
                .hidden,
                in: workspace
            )
        } label: {
            Label("Hide Controls", systemImage: "eye.slash")
        }
        .focused(focusedControl, equals: .hideControls)
        .accessibilitySortPriority(2)

        Button(role: .destructive) {
            _ = appModel.requestStopStreamConfirmation(in: workspace)
        } label: {
            Label("Disconnect", systemImage: "xmark.circle")
        }
        .focused(focusedControl, equals: .disconnect)
        .accessibilitySortPriority(1)
        .disabled(appModel.session.phase == .disconnected)
    }

    @ViewBuilder
    private func statusRows(
        _ state: TVStreamControlPresentationState
    ) -> some View {
        switch controlsLayout {
        case .compact:
            compactStatusRows(state)
        case .wide:
            ViewThatFits(in: .horizontal) {
                wideStatusRows(state)
                compactStatusRows(state)
            }
        }
    }

    private var controlsLayout: TVVisionStreamControlsLayout {
        guard workspaceLayout == .wide else { return .compact }
        return TVVisionStreamControlsLayout(
            horizontalSizeClassIsCompact: horizontalSizeClass == .compact,
            usesAccessibilityTextSize: dynamicTypeSize.isAccessibilitySize
        )
    }

    private func wideStatusRows(
        _ state: TVStreamControlPresentationState
    ) -> some View {
        Grid(
            alignment: .leading,
            horizontalSpacing: 26,
            verticalSpacing: 12
        ) {
            ForEach(state.rows) { row in
                GridRow(alignment: .firstTextBaseline) {
                    Label(row.title, systemImage: row.systemImage)
                        .font(.callout.weight(.semibold))
                        .frame(width: 170, alignment: .leading)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.value)
                            .font(.callout.weight(.medium))
                            .foregroundStyle(
                                row.isFailure ? Color.red : Color.primary
                            )
                        Text(row.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(row.title))
                .accessibilityValue(Text(row.accessibilityValue))
            }
        }
    }

    private func compactStatusRows(
        _ state: TVStreamControlPresentationState
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(state.rows) { row in
                VStack(alignment: .leading, spacing: 3) {
                    Label(row.title, systemImage: row.systemImage)
                        .font(.callout.weight(.semibold))
                    Text(row.value)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(
                            row.isFailure ? Color.red : Color.primary
                        )
                    Text(row.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(row.title))
                .accessibilityValue(Text(row.accessibilityValue))
            }
        }
    }
}
#endif

#if os(visionOS)
private struct VisionStreamControls: View {
    @Environment(AppModel.self) private var appModel
    let workspace: ProductWorkspaceReference
    let workspaceLayout: ProductStreamWorkspaceLayout
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let state = appModel.visionStreamControlPresentationState(in: workspace)

        VStack(alignment: .leading, spacing: 16) {
            commandHeader(state)

            Text("Actual Windowed Stream State")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            statusRows(state)
        }
        .frame(maxWidth: 760, alignment: .leading)
    }

    @ViewBuilder
    private func commandHeader(
        _ state: VisionStreamControlPresentationState
    ) -> some View {
        switch controlsLayout {
        case .compact:
            VStack(alignment: .leading, spacing: 10) {
                streamPhaseLabel
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        commandButtons(state)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        commandButtons(state)
                    }
                }
            }
        case .wide:
            HStack(spacing: 12) {
                streamPhaseLabel
                Spacer(minLength: 12)
                commandButtons(state)
            }
        }
    }

    private var streamPhaseLabel: some View {
        Label(
            appModel.session.phase.label,
            systemImage: appModel.session.isStreaming
                ? "dot.radiowaves.left.and.right"
                : "moon"
        )
        .font(.headline)
    }

    @ViewBuilder
    private func commandButtons(
        _ state: VisionStreamControlPresentationState
    ) -> some View {
        Button {
            _ = appModel.setStreamOverlayVisibility(
                .hidden,
                in: workspace
            )
        } label: {
            Label("Hide Controls", systemImage: "eye.slash")
        }
        .disabled(!state.reachability.canHideControls)
        .accessibilityLabel("Hide Stream Controls")
        .accessibilityValue(
            Text(state.reachability.hideControlsAccessibilityValue)
        )

        Button(role: .destructive) {
            _ = appModel.requestStopStreamConfirmation(in: workspace)
        } label: {
            Label("Disconnect", systemImage: "xmark.circle")
        }
        .disabled(appModel.session.phase == .disconnected)
    }

    @ViewBuilder
    private func statusRows(
        _ state: VisionStreamControlPresentationState
    ) -> some View {
        switch controlsLayout {
        case .compact:
            compactStatusRows(state)
        case .wide:
            ViewThatFits(in: .horizontal) {
                wideStatusRows(state)
                compactStatusRows(state)
            }
        }
    }

    private var controlsLayout: TVVisionStreamControlsLayout {
        guard workspaceLayout == .wide else { return .compact }
        return TVVisionStreamControlsLayout(
            horizontalSizeClassIsCompact: horizontalSizeClass == .compact,
            usesAccessibilityTextSize: dynamicTypeSize.isAccessibilitySize
        )
    }

    private func wideStatusRows(
        _ state: VisionStreamControlPresentationState
    ) -> some View {
        Grid(
            alignment: .leading,
            horizontalSpacing: 18,
            verticalSpacing: 10
        ) {
            ForEach(state.rows) { row in
                GridRow(alignment: .firstTextBaseline) {
                    Label(row.title, systemImage: row.systemImage)
                        .font(.callout.weight(.semibold))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.value)
                            .font(.callout.weight(.medium))
                            .foregroundStyle(
                                row.isFailure ? Color.red : Color.primary
                            )
                        Text(row.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(row.title))
                .accessibilityValue(Text(row.accessibilityValue))
            }
        }
    }

    private func compactStatusRows(
        _ state: VisionStreamControlPresentationState
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(state.rows) { row in
                VStack(alignment: .leading, spacing: 3) {
                    Label(row.title, systemImage: row.systemImage)
                        .font(.callout.weight(.semibold))
                    Text(row.value)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(
                            row.isFailure ? Color.red : Color.primary
                        )
                    Text(row.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(row.title))
                .accessibilityValue(Text(row.accessibilityValue))
            }
        }
    }
}
#endif

private struct VirtualControllerOverlay: View {
    var body: some View {
        HStack {
            Image(systemName: "dpad")
                .font(.system(size: 54))
                .padding(22)
                .background(.ultraThinMaterial)
                .clipShape(Circle())
            Spacer()
            HStack(spacing: 18) {
                ForEach(["a.circle", "b.circle", "x.circle", "y.circle"], id: \.self) { symbol in
                    Image(systemName: symbol)
                        .font(.system(size: 42))
                }
            }
            .padding(18)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }
}

private struct DiagnosticsCurrentSection: View {
    @Environment(AppModel.self) private var appModel
    @Binding var realtimeSnapshot: ApplicationStreamRealtimeSnapshot?

    var body: some View {
        Section("Current") {
            LabeledContent("Session", value: appModel.session.phase.label)
            LabeledContent("Render policy", value: appModel.renderState.policy.label)
            LabeledContent(
                "Presentation cadence",
                value: presentationCadenceDescription
            )
            LabeledContent("Display headroom", value: String(format: "%.2fx current", appModel.renderState.headroom.current))
            if let realtimeSnapshot {
                LabeledContent(
                    "Input queue",
                    value: "\(realtimeSnapshot.input.queuedSampleCount) queued, \(realtimeSnapshot.input.coalescedSampleCount) coalesced"
                )
                LabeledContent(
                    "Input latency",
                    value: "queue \(milliseconds(realtimeSnapshot.input.oldestQueuedSampleAgeNanoseconds)) / \(milliseconds(realtimeSnapshot.input.maximumQueueDelayNanoseconds)) max; send \(milliseconds(realtimeSnapshot.input.lastDeliveryDurationNanoseconds)) / \(milliseconds(realtimeSnapshot.input.maximumDeliveryDurationNanoseconds)) max"
                )
                LabeledContent(
                    "Input loss",
                    value: "\(realtimeSnapshot.input.rejectedSampleCount) rejected, \(realtimeSnapshot.input.droppedSampleCount) dropped"
                )
                if let remote = realtimeSnapshot.remoteInput {
                    LabeledContent(
                        "Remote input",
                        value: "\(remote.pendingCallCount) pending, \(remote.coalescedCallCount) coalesced, \(remote.rejectedCallCount) rejected"
                    )
                }
                if let transport = realtimeSnapshot.controlTransport {
                    LabeledContent(
                        "Control transport",
                        value: "\(transport.pendingSendCount) pending, \(transport.rejectedSendCount) rejected, \(milliseconds(transport.maximumSendQueueDelayNanoseconds)) max queue"
                    )
                }
                if let receive = realtimeSnapshot.videoReceive {
                    LabeledContent(
                        "Video receive",
                        value: "\(receive.dataPacketCount) data, \(receive.parityPacketCount) parity, \(receive.discardedEventCount) queue drops"
                    )
                }
                if let receive = realtimeSnapshot.audioReceive {
                    LabeledContent(
                        "Audio receive",
                        value: "\(receive.dataPacketCount) data, \(receive.parityPacketCount) parity, \(receive.discardedEventCount) queue drops"
                    )
                }
                if let audio = appModel.audioRuntimeState?.runtime {
                    LabeledContent(
                        "Audio playback",
                        value: "\(audio.latePacketCount) late packets, \(audio.catchUpCount) catch-ups, \(audio.concealedFrameCount) concealed frames"
                    )
                }
                if let decode = realtimeSnapshot.videoDecode {
                    LabeledContent(
                        "Video assembly",
                        value: "\(decode.assembledAccessUnitCount) complete, \(decode.frameLossEventCount) loss events, last: \(decode.lastFrameLossReason?.rawValue ?? "none")"
                    )
                    LabeledContent(
                        "Video recovery",
                        value: "\(decode.isLifecyclePaused ? "Paused" : decode.isAwaitingIDR ? "Waiting for keyframe" : "Ready"), \(decode.idrRequestCount) IDR requests, \(decode.idrRequestFailureCount) failed"
                    )
                    LabeledContent(
                        "Video decode",
                        value: "\(decode.submittedAccessUnitCount) submitted, \(decode.decodedFrameCount) decoded, \(decode.droppedAccessUnitCount) access-unit drops, \(decode.decoderDroppedFrameCount) frame drops, \(decode.decoderFailureCount) failures"
                    )
                }
                LabeledContent(
                    "Video presentation",
                    value: "\(realtimeSnapshot.videoPresentation.publishedFrameCount) published, \(realtimeSnapshot.videoPresentation.presentedFrameCount) presented, \(realtimeSnapshot.videoPresentation.supersededBeforePresentationCount) superseded"
                )
                LabeledContent(
                    "Latest frame",
                    value: "\(milliseconds(realtimeSnapshot.videoPresentation.latestFrameAgeNanoseconds)) old; \(milliseconds(realtimeSnapshot.videoPresentation.lastPresentationDelayNanoseconds)) / \(milliseconds(realtimeSnapshot.videoPresentation.maximumPresentationDelayNanoseconds)) max present"
                )
            }
        }
    }

    private func milliseconds(_ nanoseconds: UInt64) -> String {
        String(format: "%.1f ms", Double(nanoseconds) / 1_000_000)
    }

    private var presentationCadenceDescription: String {
        let state = appModel.renderState
        let schedule = StreamMetalViewScheduleResolver.resolve(
            state.policy,
            negotiatedFramesPerSecond: state.negotiatedVideoFramesPerSecond,
            maximumDisplayFramesPerSecond:
                state.maximumDisplayFramesPerSecond
        )
        let source = state.negotiatedVideoFramesPerSecond.map(String.init)
            ?? "unknown"
        let display = state.maximumDisplayFramesPerSecond.map(String.init)
            ?? "unknown"
        let target = schedule.isPaused
            ? "paused"
            : "\(schedule.preferredFramesPerSecond) requested"
        return "\(source) source / \(display) display / \(target)"
    }
}

struct DiagnosticsView: View {
    @Environment(AppModel.self) private var appModel
    @State private var realtimeSnapshot: ApplicationStreamRealtimeSnapshot?

    var body: some View {
        List {
            DiagnosticsCurrentSection(realtimeSnapshot: $realtimeSnapshot)

            Section("Events") {
                if appModel.diagnostics.events.isEmpty {
                    ContentUnavailableView("No Diagnostics", systemImage: "waveform.path.ecg")
                } else {
                    ForEach(appModel.diagnostics.events.reversed()) { event in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Label(event.category.label, systemImage: event.category.systemImage)
                                    .font(.caption)
                                    .foregroundStyle(color(for: event.severity))
                                Text(severityLabel(for: event.severity))
                                    .font(.caption2.weight(.semibold))
                                Text(event.code)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(event.date.formatted(date: .omitted, time: .standard))
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            Text(event.message)
                            if let actionLabel = event.actionLabel {
                                Label(actionLabel, systemImage: "arrow.forward.circle")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                #if os(tvOS)
                Button(action: {}) {
                    Label("Export Unavailable", systemImage: "square.and.arrow.up")
                }
                .disabled(true)
                .accessibilityLabel("Diagnostics export unavailable")
                .accessibilityHint("Diagnostics export is unavailable on Apple TV.")
                #else
                ShareLink(
                    item: appModel.diagnostics.exportSnapshot,
                    preview: SharePreview("LuneX Diagnostics")
                ) {
                    Label("Export Diagnostics", systemImage: "square.and.arrow.up")
                }
                .disabled(appModel.diagnostics.events.isEmpty)
                .productActionTarget()
                .accessibilityLabel("Export Diagnostics")
                .accessibilityHint("Shares a privacy-redacted diagnostics report.")
                #endif
            }
        }
        .task {
            while !Task.isCancelled {
                let sample = await appModel.streamRealtimeSnapshot()
                guard !Task.isCancelled else { return }
                if realtimeSnapshot != sample {
                    realtimeSnapshot = sample
                }
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    private func color(for severity: RuntimeDiagnosticSeverity) -> Color {
        switch severity {
        case .debug, .info: .secondary
        case .warning: .orange
        case .error: .red
        }
    }

    private func severityLabel(
        for severity: RuntimeDiagnosticSeverity
    ) -> LocalizedStringResource {
        switch severity {
        case .debug: "Debug"
        case .info: "Information"
        case .warning: "Warning"
        case .error: "Error"
        }
    }
}

private struct SettingsView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        @Bindable var appModel = appModel

        Form {
            Section("Stream Quality") {
                NumberSettingRow(title: "Width", value: $appModel.settings.stream.width, range: 1280...7680, step: 160, suffix: "px")
                NumberSettingRow(title: "Height", value: $appModel.settings.stream.height, range: 720...4320, step: 90, suffix: "px")
                NumberSettingRow(title: "Frame rate", value: $appModel.settings.stream.frameRate, range: 30...240, step: 30, suffix: "fps")
                NumberSettingRow(title: "Bitrate", value: $appModel.settings.stream.bitrateKbps, range: 10_000...200_000, step: 5_000, suffix: "Kbps")
                #if os(tvOS) || os(visionOS)
                Picker("Scale", selection: $appModel.settings.stream.scaleMode) {
                    ForEach(RenderScaleMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue.capitalized).tag(mode)
                    }
                }
                platformSettingStatusRow(.render)
                Toggle("HDR / EDR", isOn: $appModel.settings.stream.hdrEnabled)
                platformSettingStatusRow(.hdr)
                #else
                Toggle("HDR / EDR", isOn: $appModel.settings.stream.hdrEnabled)
                HDRPresentationStatusRow(status: appModel.hdrPresentationStatus)
                Picker("Scale", selection: $appModel.settings.stream.scaleMode) {
                    ForEach(RenderScaleMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue.capitalized).tag(mode)
                    }
                }
                #endif
            }

            Section("Input") {
                #if os(tvOS) || os(visionOS)
                platformSettingStatusRow(.input)
                platformSettingStatusRow(.controllers)
                #else
                Toggle("Prefer relative mouse", isOn: $appModel.settings.input.preferRelativeMouseMode)
                LabeledContent("System shortcuts", value: "Always local")
                    .accessibilityLabel("System shortcuts")
                    .accessibilityValue("Always local")
                    .accessibilityHint("System-reserved shortcuts stay on this device.")
                Toggle("Virtual controller", isOn: $appModel.settings.input.showVirtualController)
                #endif
            }

            Section("Spatial Audio") {
                spatialAudioSettingsContent
            }

            Section("Continuity") {
                continuitySettingsContent
            }

            Section {
                Button {
                    Task {
                        await appModel.saveSettings()
                    }
                } label: {
                    Label("Save Settings", systemImage: "checkmark.circle")
                }
                .buttonStyle(.borderedProminent)
                .productActionTarget()
                #if os(macOS) || os(iOS)
                .keyboardShortcut("s", modifiers: .command)
                #endif
                .accessibilityLabel("Save Settings")
            }
        }
    }

    @ViewBuilder
    private var spatialAudioSettingsContent: some View {
        switch spatialAudioSettingsLayout {
        case .compact:
            compactSpatialAudioSettings
        case .wide:
            ViewThatFits(in: .horizontal) {
                wideSpatialAudioSettings
                compactSpatialAudioSettings
            }
        }
    }

    private var spatialAudioSettingsLayout: SpatialAudioSettingsLayout {
        SpatialAudioSettingsLayout(
            horizontalSizeClassIsCompact: horizontalSizeClass == .compact,
            usesAccessibilityTextSize: dynamicTypeSize.isAccessibilitySize
        )
    }

    private var compactSpatialAudioSettings: some View {
        VStack(alignment: .leading, spacing: 12) {
            spatialAudioPreferenceControls
            spatialAudioActualStatus
        }
    }

    private var wideSpatialAudioSettings: some View {
        HStack(alignment: .top, spacing: 20) {
            spatialAudioPreferenceControls
                .frame(minWidth: 220, maxWidth: .infinity, alignment: .leading)
            Divider()
            spatialAudioActualStatus
            .frame(minWidth: 280, maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var spatialAudioPreferenceControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: spatialAudioEnabled) {
                Label("Spatial audio", systemImage: "wave.3.right.circle")
            }
            Toggle(isOn: headTrackingEnabled) {
                Label("Head tracking", systemImage: "person.wave.2")
            }
            .disabled(!appModel.settings.audio.spatialAudioEnabled)
        }
    }

    @ViewBuilder
    private var spatialAudioActualStatus: some View {
        #if os(tvOS) || os(visionOS)
        platformSettingStatusRow(.spatial)
        #else
        SpatialAudioPresentationStatusRow(
            status: appModel.spatialAudioPresentationStatus
        )
        #endif
    }

    @ViewBuilder
    private func platformSettingStatusRow(
        _ kind: TVVisionPlatformSettingsItemKind
    ) -> some View {
        if let state = appModel.tvVisionPlatformSettingsPresentationState {
            TVVisionPlatformSettingStatusRow(content: state.content(for: kind))
        }
    }

    @ViewBuilder
    private var continuitySettingsContent: some View {
        if horizontalSizeClass == .compact || dynamicTypeSize.isAccessibilitySize {
            compactContinuitySettings
        } else {
            ViewThatFits(in: .horizontal) {
                wideContinuitySettings
                compactContinuitySettings
            }
        }
    }

    private var compactContinuitySettings: some View {
        VStack(alignment: .leading, spacing: 12) {
            continuityPreferenceControls
            Divider()
            MobileActualStatusRows(
                status: appModel.mobileExperiencePresentationStatus
            )
        }
    }

    private var wideContinuitySettings: some View {
        HStack(alignment: .top, spacing: 20) {
            continuityPreferenceControls
                .frame(minWidth: 220, maxWidth: .infinity, alignment: .leading)
            Divider()
            MobileActualStatusRows(
                status: appModel.mobileExperiencePresentationStatus
            )
            .frame(minWidth: 300, maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var continuityPreferenceControls: some View {
        @Bindable var appModel = appModel

        return VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $appModel.settings.continuity.audioContinuityEnabled) {
                Label("Audio continuity", systemImage: "speaker.wave.2")
            }
            Toggle(isOn: $appModel.settings.continuity.pictureInPictureEnabled) {
                Label("Picture in Picture", systemImage: "pip")
            }
            Toggle(
                isOn: $appModel.settings.continuity.reduceRenderingInBackground
            ) {
                Label("Reduce background rendering", systemImage: "gauge.with.dots.needle.33percent")
            }
        }
    }

    private var spatialAudioEnabled: Binding<Bool> {
        Binding(
            get: {
                appModel.settings.audio.spatialAudioEnabled
            },
            set: { enabled in
                applySpatialAudioPreferences(SessionSpatialAudioPreferences(
                    spatialAudioEnabled: enabled,
                    headTrackingEnabled:
                        appModel.settings.audio.headTrackingEnabled
                ))
            }
        )
    }

    private var headTrackingEnabled: Binding<Bool> {
        Binding(
            get: {
                appModel.settings.audio.headTrackingEnabled
            },
            set: { enabled in
                applySpatialAudioPreferences(SessionSpatialAudioPreferences(
                    spatialAudioEnabled:
                        appModel.settings.audio.spatialAudioEnabled,
                    headTrackingEnabled: enabled
                ))
            }
        )
    }

    private func applySpatialAudioPreferences(
        _ preferences: SessionSpatialAudioPreferences
    ) {
        Task {
            do {
                try await appModel.updateSpatialAudioPreferences(preferences)
            } catch {
                appModel.diagnostics.record(
                    ApplicationDiagnosticFactory.streamFailure(error)
                )
            }
        }
    }
}

private struct TVVisionPlatformSettingStatusRow: View {
    let content: TVVisionPlatformSettingsItemContent

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent("Desired behavior") {
                Text(content.desiredValue)
            }
            LabeledContent("Current state") {
                Label(content.actualValue, systemImage: content.systemImage)
                    .foregroundStyle(content.isFailure ? Color.red : Color.primary)
            }
            Text(content.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(content.title))
        .accessibilityValue(Text(content.accessibilityValue))
    }
}

private struct HDRPresentationStatusRow: View {
    let status: HDRPresentationStatus

    var body: some View {
        let content = status.content

        VStack(alignment: .leading, spacing: 4) {
            LabeledContent("Current output") {
                Label(content.settingsValue, systemImage: content.systemImage)
            }
            Text(content.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Current HDR presentation")
        .accessibilityValue(content.accessibilityValue)
    }
}

private struct SpatialAudioPresentationStatusRow: View {
    let status: SpatialAudioPresentationStatus

    var body: some View {
        let content = status.content

        VStack(alignment: .leading, spacing: 4) {
            LabeledContent("Current playback") {
                Label(content.settingsValue, systemImage: content.systemImage)
            }
            Text(content.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Current spatial audio presentation")
        .accessibilityValue(spatialAudioAccessibilityValue(content))
    }
}

private struct MobilePictureInPictureCommandButton: View {
    @Environment(AppModel.self) private var appModel

    @ViewBuilder
    var body: some View {
        let status = appModel.mobileExperiencePresentationStatus
        switch status.pictureInPictureCommand {
        case .hidden:
            EmptyView()
        case .start:
            commandButton(
                command: .start,
                systemImage: "pip.enter",
                label: "Start Picture in Picture",
                value: mobilePictureInPictureStatusContent(
                    status.pictureInPicture
                ).accessibilityValue
            )
        case .stop:
            commandButton(
                command: .stop,
                systemImage: "pip.exit",
                label: "Stop Picture in Picture",
                value: mobilePictureInPictureStatusContent(
                    status.pictureInPicture
                ).accessibilityValue
            )
        case .stopPending:
            ProgressView()
                .controlSize(.small)
                .frame(width: 32, height: 32)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Picture in Picture command")
                .accessibilityValue("Stopping")
        }
    }

    private func commandButton(
        command: MobilePictureInPictureCommand,
        systemImage: String,
        label: LocalizedStringResource,
        value: Text
    ) -> some View {
        Button {
            _ = appModel.performMobilePictureInPictureCommand(command)
        } label: {
            Image(systemName: systemImage)
                .frame(width: 18, height: 18)
        }
        .buttonStyle(.bordered)
        .frame(
            minWidth: ProductInteractionAccessibilityPolicy.minimumTouchTargetDimension,
            minHeight: ProductInteractionAccessibilityPolicy.minimumTouchTargetDimension
        )
        .productActionTarget()
        .help(label)
        .accessibilityLabel(Text(label))
        .accessibilityValue(value)
    }
}

private struct MobileActualStatusRows: View {
    let status: MobileExperiencePresentationStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            MobileActualStatusRow(content: mobileSceneStatusContent(status.scene))
            MobileActualStatusRow(
                content: mobilePictureInPictureStatusContent(
                    status.pictureInPicture
                )
            )
            MobileActualStatusRow(
                content: mobileContinuityStatusContent(status.continuity)
            )
            MobileActualStatusRow(content: mobileDisplayStatusContent(status.display))
        }
    }
}

private struct MobileActualStatusRow: View {
    let content: MobileActualStatusContent

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(content.title)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 12)
                Label {
                    content.value
                } icon: {
                    Image(systemName: content.systemImage)
                }
            }
            content.detail
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(content.title))
        .accessibilityValue(content.accessibilityValue)
    }
}

private struct MobileActualStatusPill: View {
    let content: MobileActualStatusContent

    var body: some View {
        StatusPill(label: content.value, systemImage: content.systemImage)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(content.title))
            .accessibilityValue(content.accessibilityValue)
    }
}

private struct MobileActualStatusContent {
    let title: LocalizedStringResource
    let value: Text
    let detail: Text
    let systemImage: String
    let accessibilityValue: Text
}

private func mobileSceneStatusContent(
    _ status: MobileScenePresentationStatus
) -> MobileActualStatusContent {
    switch status {
    case .noSession:
        MobileActualStatusContent(
            title: "Scene",
            value: Text("No session"),
            detail: Text("No active stream scene is attached."),
            systemImage: "rectangle.slash",
            accessibilityValue: Text("No active stream scene")
        )
    case .unknown:
        MobileActualStatusContent(
            title: "Scene",
            value: Text("Waiting"),
            detail: Text("Waiting for the current stream window."),
            systemImage: "hourglass",
            accessibilityValue: Text("Waiting for the current stream window")
        )
    case .active:
        MobileActualStatusContent(
            title: "Scene",
            value: Text("Active"),
            detail: Text("The stream scene is active in the foreground."),
            systemImage: "rectangle.inset.filled",
            accessibilityValue: Text("Active in the foreground")
        )
    case .inactive:
        MobileActualStatusContent(
            title: "Scene",
            value: Text("Inactive"),
            detail: Text("The stream scene is visible but inactive."),
            systemImage: "rectangle.dashed",
            accessibilityValue: Text("Visible but inactive")
        )
    case .background:
        MobileActualStatusContent(
            title: "Scene",
            value: Text("Background"),
            detail: Text("The stream scene is in the background."),
            systemImage: "rectangle.stack",
            accessibilityValue: Text("In the background")
        )
    case .detached:
        MobileActualStatusContent(
            title: "Scene",
            value: Text("Detached"),
            detail: Text("The stream surface is not attached to a window."),
            systemImage: "rectangle.slash",
            accessibilityValue: Text("Stream surface detached")
        )
    case .resizing:
        MobileActualStatusContent(
            title: "Scene",
            value: Text("Resizing"),
            detail: Text("Window geometry is updating."),
            systemImage: "arrow.up.left.and.arrow.down.right",
            accessibilityValue: Text("Window geometry is updating")
        )
    case .invalidGeometry:
        MobileActualStatusContent(
            title: "Scene",
            value: Text("Unavailable"),
            detail: Text("Current window geometry is unavailable."),
            systemImage: "exclamationmark.triangle",
            accessibilityValue: Text("Current window geometry is unavailable")
        )
    }
}

private func mobilePictureInPictureStatusContent(
    _ status: MobilePictureInPicturePresentationStatus
) -> MobileActualStatusContent {
    switch status {
    case .noSession:
        MobileActualStatusContent(
            title: "Picture in Picture",
            value: Text("No session"),
            detail: Text("Picture in Picture is not running."),
            systemImage: "pip",
            accessibilityValue: Text("No active stream")
        )
    case .disabled:
        MobileActualStatusContent(
            title: "Picture in Picture",
            value: Text("Disabled"),
            detail: Text("Picture in Picture is disabled in settings."),
            systemImage: "pip.remove",
            accessibilityValue: Text("Disabled in settings")
        )
    case .unavailable:
        MobileActualStatusContent(
            title: "Picture in Picture",
            value: Text("Unavailable"),
            detail: Text("Native Picture in Picture is not currently available."),
            systemImage: "pip.remove",
            accessibilityValue: Text("Native Picture in Picture unavailable")
        )
    case .preparing:
        MobileActualStatusContent(
            title: "Picture in Picture",
            value: Text("Preparing"),
            detail: Text("Preparing the native Picture in Picture controller."),
            systemImage: "hourglass",
            accessibilityValue: Text("Preparing")
        )
    case .ready:
        MobileActualStatusContent(
            title: "Picture in Picture",
            value: Text("Ready"),
            detail: Text("Native Picture in Picture can be started."),
            systemImage: "pip.enter",
            accessibilityValue: Text("Ready to start")
        )
    case .starting:
        MobileActualStatusContent(
            title: "Picture in Picture",
            value: Text("Starting"),
            detail: Text("Waiting for native Picture in Picture confirmation."),
            systemImage: "pip.enter",
            accessibilityValue: Text("Start requested, waiting for confirmation")
        )
    case .active:
        MobileActualStatusContent(
            title: "Picture in Picture",
            value: Text("Active"),
            detail: Text("Native Picture in Picture is active."),
            systemImage: "pip.fill",
            accessibilityValue: Text("Native Picture in Picture active")
        )
    case .stopping:
        MobileActualStatusContent(
            title: "Picture in Picture",
            value: Text("Stopping"),
            detail: Text("Waiting for Picture in Picture to stop."),
            systemImage: "pip.exit",
            accessibilityValue: Text("Stop requested, waiting for confirmation")
        )
    case .stopped:
        MobileActualStatusContent(
            title: "Picture in Picture",
            value: Text("Stopped"),
            detail: Text("Picture in Picture is stopped and can be started again."),
            systemImage: "pip",
            accessibilityValue: Text("Stopped and ready to start again")
        )
    case .failed:
        MobileActualStatusContent(
            title: "Picture in Picture",
            value: Text("Failed"),
            detail: Text("Native Picture in Picture could not start or continue."),
            systemImage: "exclamationmark.triangle",
            accessibilityValue: Text("Native Picture in Picture failed")
        )
    }
}

private func mobileContinuityStatusContent(
    _ status: MobileContinuityPresentationStatus
) -> MobileActualStatusContent {
    switch status {
    case .noSession:
        MobileActualStatusContent(
            title: "Background continuity",
            value: Text("No session"),
            detail: Text("No stream is using a background media path."),
            systemImage: "pause.circle",
            accessibilityValue: Text("No active stream")
        )
    case .unavailable:
        MobileActualStatusContent(
            title: "Background continuity",
            value: Text("Waiting"),
            detail: Text("Waiting for actual media continuity state."),
            systemImage: "hourglass",
            accessibilityValue: Text("Waiting for actual media continuity state")
        )
    case .foreground:
        MobileActualStatusContent(
            title: "Background continuity",
            value: Text("Foreground"),
            detail: Text("Video and audio are running in the foreground."),
            systemImage: "play.rectangle",
            accessibilityValue: Text("Foreground video and audio")
        )
    case .pictureInPicture:
        MobileActualStatusContent(
            title: "Background continuity",
            value: Text("Picture in Picture"),
            detail: Text("The confirmed Picture in Picture path is continuing the stream."),
            systemImage: "pip.fill",
            accessibilityValue: Text("Confirmed Picture in Picture continuity")
        )
    case .audioOnly:
        MobileActualStatusContent(
            title: "Background continuity",
            value: Text("Audio only"),
            detail: Text("The active audio session is continuing without video presentation."),
            systemImage: "speaker.wave.2.fill",
            accessibilityValue: Text("Active audio-only continuity")
        )
    case .suspended:
        MobileActualStatusContent(
            title: "Background continuity",
            value: Text("Suspended"),
            detail: Text("No permitted background media path is active."),
            systemImage: "pause.circle",
            accessibilityValue: Text("Suspended because no permitted background media path is active")
        )
    case .paused:
        MobileActualStatusContent(
            title: "Background continuity",
            value: Text("Stream paused"),
            detail: Text("The stream is paused because continuity policy was not satisfied."),
            systemImage: "pause.fill",
            accessibilityValue: Text("Stream paused by continuity policy")
        )
    case .stopped:
        MobileActualStatusContent(
            title: "Background continuity",
            value: Text("Stopped"),
            detail: Text("The mobile media generation is stopped."),
            systemImage: "stop.fill",
            accessibilityValue: Text("Mobile media generation stopped")
        )
    }
}

private func mobileDisplayStatusContent(
    _ status: MobileDisplayPresentationStatus
) -> MobileActualStatusContent {
    switch status {
    case .noSession:
        MobileActualStatusContent(
            title: "Mobile HDR output",
            value: Text("No session"),
            detail: Text("No active mobile video presentation."),
            systemImage: "sun.max",
            accessibilityValue: Text("No active mobile video presentation")
        )
    case .unknown:
        MobileActualStatusContent(
            title: "Mobile HDR output",
            value: Text("Unknown"),
            detail: Text("Actual display headroom is not available yet."),
            systemImage: "questionmark.circle",
            accessibilityValue: Text("Actual display headroom unknown")
        )
    case .detached:
        MobileActualStatusContent(
            title: "Mobile HDR output",
            value: Text("Detached"),
            detail: Text("The stream surface is not attached to a display."),
            systemImage: "rectangle.slash",
            accessibilityValue: Text("Stream surface detached from the display")
        )
    case .sdr:
        MobileActualStatusContent(
            title: "Mobile HDR output",
            value: Text("SDR"),
            detail: Text("The attached display currently reports standard dynamic range."),
            systemImage: "sun.min",
            accessibilityValue: Text("Actual output is standard dynamic range")
        )
    case let .edrCapable(potential, current):
        MobileActualStatusContent(
            title: "Mobile HDR output",
            value: Text("EDR capable"),
            detail: Text("Current headroom is \(current, format: .number.precision(.fractionLength(1))) times; potential headroom is \(potential, format: .number.precision(.fractionLength(1))) times."),
            systemImage: "sun.max",
            accessibilityValue: Text("EDR capable. Current headroom \(current, format: .number.precision(.fractionLength(1))) times. Potential headroom \(potential, format: .number.precision(.fractionLength(1))) times.")
        )
    case let .edrActive(current):
        MobileActualStatusContent(
            title: "Mobile HDR output",
            value: Text("EDR active"),
            detail: Text("The current renderer is presenting EDR at \(current, format: .number.precision(.fractionLength(1))) times headroom."),
            systemImage: "sun.max.fill",
            accessibilityValue: Text("EDR active at \(current, format: .number.precision(.fractionLength(1))) times headroom.")
        )
    case .sdrFallback:
        MobileActualStatusContent(
            title: "Mobile HDR output",
            value: Text("SDR fallback"),
            detail: Text("Actual display conditions require standard dynamic range."),
            systemImage: "exclamationmark.triangle",
            accessibilityValue: Text("HDR to SDR fallback is active")
        )
    case .invalidHeadroom:
        MobileActualStatusContent(
            title: "Mobile HDR output",
            value: Text("Invalid headroom"),
            detail: Text("The display headroom reading was invalid and is not used as HDR proof."),
            systemImage: "exclamationmark.triangle",
            accessibilityValue: Text("Invalid display headroom; HDR is not claimed")
        )
    case .reconfiguring:
        MobileActualStatusContent(
            title: "Mobile HDR output",
            value: Text("Reconfiguring"),
            detail: Text("Waiting for video that matches the current mobile display revision."),
            systemImage: "arrow.triangle.2.circlepath",
            accessibilityValue: Text("Reconfiguring for the current mobile display")
        )
    }
}

private struct NumberSettingRow: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int
    let suffix: String

    var body: some View {
        #if os(tvOS)
        HStack {
            Text(title)
            Spacer()
            Button {
                value = max(range.lowerBound, value - step)
            } label: {
                Image(systemName: "minus.circle")
            }
            Text("\(value) \(suffix)")
                .monospacedDigit()
                .frame(minWidth: 120)
            Button {
                value = min(range.upperBound, value + step)
            } label: {
                Image(systemName: "plus.circle")
            }
        }
        #else
        Stepper("\(title): \(value) \(suffix)", value: $value, in: range, step: step)
        #endif
    }
}

extension View {
    @ViewBuilder
    func productActionTarget() -> some View {
        #if os(iOS)
        self
            .fixedSize(horizontal: false, vertical: true)
            .frame(
                minWidth: ProductInteractionAccessibilityPolicy.minimumTouchTargetDimension,
                minHeight: ProductInteractionAccessibilityPolicy.minimumTouchTargetDimension
            )
            .contentShape(Rectangle())
        #else
        self
        #endif
    }
}

private struct Panel<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(Color.secondary.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

private struct PanelHeader: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.title3.weight(.semibold))
    }
}

private struct StatusPill: View {
    let label: Text
    let systemImage: String

    init(label: String, systemImage: String) {
        self.label = Text(verbatim: label)
        self.systemImage = systemImage
    }

    init(label: LocalizedStringResource, systemImage: String) {
        self.label = Text(label)
        self.systemImage = systemImage
    }

    init(label: Text, systemImage: String) {
        self.label = label
        self.systemImage = systemImage
    }

    var body: some View {
        Label {
            label
        } icon: {
            Image(systemName: systemImage)
        }
            .font(.caption)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.quaternary)
            .clipShape(Capsule())
    }
}

private func spatialAudioAccessibilityValue(
    _ content: SpatialAudioPresentationStatusContent
) -> Text {
    Text("\(Text(content.settingsValue)). \(Text(content.detail))")
}

private extension RenderPolicy {
    var label: String {
        switch self {
        case .idle: "Idle"
        case .active: "Active"
        case let .throttled(reason): "Throttled: \(reason)"
        case let .paused(reason): "Paused: \(reason)"
        }
    }
}
