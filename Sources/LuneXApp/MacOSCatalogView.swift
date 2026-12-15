#if os(macOS)
import SwiftUI

struct MacOSCatalogView: View {
    @Environment(AppModel.self) private var appModel
    let workspace: ProductWorkspaceReference

    var body: some View {
        let host = appModel.selectedHost(in: workspace)
        let catalog = appModel.catalogState(for: workspace)
            ?? ProductAppCatalogWorkspaceState()
        let surface = ProductAppCatalogSurface(
            catalog: catalog,
            selectedHost: host,
            appCount: appModel.selectedApps(in: workspace).count
        )

        VStack(spacing: 0) {
            if let host {
                catalogHeader(host: host, surface: surface)
            }
            catalogContent(host: host, surface: surface)
        }
        .navigationTitle(host?.name ?? "Library")
        .task(id: ProductMacOSAutomaticCatalogRefreshPolicy.taskID(
            selectedHost: host,
            catalogOwner: catalog.owner
        )) {
            guard ProductMacOSAutomaticCatalogRefreshPolicy.taskID(
                selectedHost: host,
                catalogOwner: catalog.owner
            ) != nil else { return }
            await appModel.refreshAppsForSelectedHost(in: workspace)
        }
    }

    private func catalogHeader(
        host: MoonlightHost,
        surface: ProductAppCatalogSurface
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            SettingsLink {
                Label(streamSummary, systemImage: "slider.horizontal.3")
                    .monospacedDigit()
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Stream settings")

            Spacer()

            switch host.reachability {
            case .unknown:
                Label("Checking", systemImage: "clock")
                    .foregroundStyle(.secondary)
            case .online:
                if isCatalogLoading(surface.content) {
                    ProgressView("Updating")
                        .controlSize(.small)
                }
            case .offline:
                EmptyView()
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
    }

    @ViewBuilder
    private func catalogContent(
        host: MoonlightHost?,
        surface: ProductAppCatalogSurface
    ) -> some View {
        if surface.showsApps, let host {
            ScrollView {
                if !catalogIsLaunchReady(surface.content, host: host) {
                    catalogAvailabilityNotice(host: host, surface: surface)
                } else if appModel.sessionCommandState(in: workspace).launch != .available {
                    Text(appModel.hasActiveStreamSession
                        ? "A stream is already open in another window."
                        : "Streaming is currently unavailable.")
                        .foregroundStyle(.secondary).padding(.top, 12)
                }

                LazyVGrid(
                    columns: [
                        GridItem(.adaptive(minimum: 152, maximum: 196), spacing: 20, alignment: .top)
                    ],
                    spacing: 16
                ) {
                    ForEach(appModel.selectedApps(in: workspace)) { app in
                        appButton(app, host: host, surface: surface)
                    }
                }
                .padding(20)
            }
        } else {
            emptyContent(surface)
        }
    }

    private func appButton(
        _ app: RemoteApp,
        host: MoonlightHost,
        surface: ProductAppCatalogSurface
    ) -> some View {
        let isSelected = appModel.selectedAppID(in: workspace) == app.id
        let canLaunch = catalogIsLaunchReady(surface.content, host: host)
            && appModel.sessionCommandState(in: workspace).launch == .available

        let owner = appModel.catalogState(for: workspace)?.owner
        let start = { launch(app, owner: owner, ifAllowed: canLaunch) }
        return ZStack(alignment: .bottomTrailing) {
            Button {
                appModel.select(app: app, in: workspace)
            } label: {
                MacOSAppTile(app: app, isSelected: isSelected,
                             owner: host.reachability == .online ? owner : nil)
                    .id(owner).id(app)
            }
            .buttonStyle(.plain)
            .contentShape(Rectangle())
            .simultaneousGesture(TapGesture(count: 2).onEnded { start() })
            .onKeyPress(.return) {
                guard canLaunch else { return .ignored }
                start()
                return .handled
            }
            .accessibilityLabel("\(app.name) on \(host.name)")
            .accessibilityValue(isSelected ? "Selected" : "Not selected")
            .help(app.supportsHDR ? "\(app.name) · Supports HDR" : app.name)

            Button(action: start) {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 24))
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            .disabled(!canLaunch)
            .accessibilityLabel("Stream \(app.name) on \(host.name)")
            .help("Stream \(app.name)")
        }
    }

    private func launch(_ app: RemoteApp, owner: ProductCatalogOwner?, ifAllowed: Bool) {
        guard ifAllowed, let owner else { return }
        Task {
            guard let catalog = appModel.catalogState(for: workspace), catalog.owner == owner,
                  catalog.phase == .current, appModel.selectedHost(in: workspace)?.reachability == .online,
                  appModel.sessionCommandState(in: workspace).launch == .available,
                  appModel.selectedApps(in: workspace).contains(app),
                  appModel.select(app: app, in: workspace) else { return }
            await appModel.launchSelectedApp(in: workspace)
        }
    }

    @ViewBuilder
    private func catalogAvailabilityNotice(
        host: MoonlightHost,
        surface: ProductAppCatalogSurface
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: noticeSystemImage(host: host, surface: surface))
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(noticeTitle(host: host, surface: surface))
                    .font(.callout.weight(.semibold))
                Text(noticeMessage(host: host, surface: surface))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if surface.canRetry {
                Button("Retry") {
                    Task {
                        await appModel.retryAppCatalog(in: workspace)
                    }
                }
                .productActionTarget()
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }

    @ViewBuilder
    private func emptyContent(_ surface: ProductAppCatalogSurface) -> some View {
        switch surface.content {
        case .loading, .loadingCached:
            ProgressView("Loading applications...")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed:
            ContentUnavailableView {
                Label(
                    surface.issue?.presentation.title ?? "Applications Unavailable",
                    systemImage: surface.issue?.presentation.systemImage
                        ?? "square.grid.3x3"
                )
            } description: {
                Text(
                    surface.issue?.presentation.message
                        ?? "The application catalog could not be updated."
                )
            } actions: {
                if surface.canRetry {
                    Button("Retry") {
                        Task {
                            await appModel.retryAppCatalog(in: workspace)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        case .empty:
            ContentUnavailableView(
                "No Applications",
                systemImage: "square.grid.3x3",
                description: Text("Sunshine returned an empty application list.")
            )
        case .idle:
            if appModel.selectedHost(in: workspace)?.reachability == .offline {
                ContentUnavailableView(
                    "Host Offline",
                    systemImage: "network.slash",
                    description: Text("Applications will appear when the host is available.")
                )
            } else {
                ProgressView("Waiting for host...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        case .unavailable, .requiresPairing:
            ContentUnavailableView(
                "Applications Unavailable",
                systemImage: "square.grid.3x3"
            )
        case .cached, .current:
            EmptyView()
        }
    }

    private var streamSummary: String {
        let stream = appModel.launchPreferences(in: workspace)
        let hdr = stream.hdrEnabled ? "HDR" : "SDR"
        return "Target: \(stream.width) × \(stream.height) · \(stream.frameRate) fps · \(stream.bitrateKbps / 1_000) Mbps · \(hdr)"
    }

    private func isCatalogLoading(
        _ content: ProductAppCatalogContentSurface
    ) -> Bool {
        switch content {
        case .loading, .loadingCached: true
        default: false
        }
    }

    private func catalogIsLaunchReady(
        _ content: ProductAppCatalogContentSurface,
        host: MoonlightHost
    ) -> Bool {
        guard host.reachability == .online else { return false }
        guard case .current = content else { return false }
        return true
    }

    private func noticeTitle(
        host: MoonlightHost,
        surface: ProductAppCatalogSurface
    ) -> LocalizedStringResource {
        if host.reachability == .offline { return "Host Offline" }
        if host.reachability == .unknown { return "Checking Host" }
        if isCatalogLoading(surface.content) { return "Updating Applications" }
        return surface.issue?.presentation.title
            ?? "Saved Applications"
    }

    private func noticeMessage(
        host: MoonlightHost,
        surface: ProductAppCatalogSurface
    ) -> String {
        if host.reachability == .offline {
            return "Streaming will be available when the host reconnects."
        }
        if host.reachability == .unknown {
            return "Checking whether the host is online."
        }
        if isCatalogLoading(surface.content) {
            return "Checking for changes on the host."
        }
        return "Couldn’t verify the saved apps with the host."
    }

    private func noticeSystemImage(
        host: MoonlightHost,
        surface: ProductAppCatalogSurface
    ) -> String {
        if host.reachability == .offline { return "desktopcomputer.trianglebadge.exclamationmark" }
        if host.reachability == .unknown { return "clock" }
        if isCatalogLoading(surface.content) { return "arrow.clockwise" }
        return "clock.arrow.circlepath"
    }
}

private struct MacOSAppTile: View {
    @Environment(AppModel.self) private var appModel
    let app: RemoteApp
    let isSelected: Bool
    let owner: ProductCatalogOwner?
    @State private var poster: NSImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Rectangle().fill(.quaternary)
                .aspectRatio(3 / 4, contentMode: .fit)
                .overlay {
                    if let poster {
                        Image(nsImage: poster).resizable().scaledToFill()
                    } else if app.name.lowercased() == "desktop" {
                        Image(systemName: "desktopcomputer").font(.system(size: 48, weight: .light))
                    } else {
                        Text(app.name.split(separator: " ").prefix(2).compactMap(\.first)
                            .map(String.init).joined().uppercased())
                            .font(.system(size: 42, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 8).strokeBorder(Color.accentColor, lineWidth: 2)
                    }
                }
            Text(app.name).font(.headline).lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                .padding(.trailing, 38)
        }
        .task(id: owner, priority: .utility) {
            guard let owner, let data = await appModel.catalogArtwork(for: app, owner: owner),
                  !Task.isCancelled else { return }
            poster = NSImage(data: data)
        }
    }
}
#endif
