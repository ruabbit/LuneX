import SwiftUI
#if os(macOS)
import AppKit
#endif

@main
struct LuneXApp: App {
    @State private var appModel = AppModel()

    var body: some Scene {
        #if os(tvOS)
        WindowGroup {
            RootView(workspace: appModel.primaryWorkspaceReference)
                .environment(appModel)
        }
        #elseif os(macOS)
        WindowGroup(
            id: "workspace",
            for: ProductWorkspaceSceneIdentity.self
        ) { sceneIdentity in
            ProductWorkspaceSceneRoot(sceneIdentity: sceneIdentity)
                .environment(appModel)
        }
        .defaultSize(
            width: CGFloat(ProductWorkspaceWindowSizingPolicy.macOSDefaultSize.width),
            height: CGFloat(ProductWorkspaceWindowSizingPolicy.macOSDefaultSize.height)
        )
        .windowResizability(.contentMinSize)
        Settings {
            MacOSSettingsView()
                .environment(appModel)
        }
        Window("Diagnostics", id: "diagnostics") {
            MacOSDiagnosticsWindow()
                .environment(appModel)
        }
        .defaultSize(width: 760, height: 620)
        .commands {
            MacOSAppCommands(appModel: appModel)
        }
        #elseif os(iOS)
        WindowGroup(
            id: "workspace",
            for: ProductWorkspaceSceneIdentity.self
        ) { sceneIdentity in
            ProductWorkspaceSceneRoot(sceneIdentity: sceneIdentity)
                .environment(appModel)
        }
        .defaultSize(width: 1280, height: 800)
        #else
        Window("LuneX", id: "main") {
            RootView(workspace: appModel.primaryWorkspaceReference)
                .environment(appModel)
        }
        .defaultSize(width: 1280, height: 800)
        #endif
    }
}

#if os(macOS) || os(iOS)
private struct ProductWorkspaceSceneRoot: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows
    @Binding var sceneIdentity: ProductWorkspaceSceneIdentity?
    @State private var attachment: ProductWorkspaceSceneAttachment?
    @State private var connectionFailed = false

    var body: some View {
        Group {
            if let attachment {
                RootView(workspace: attachment.workspace)
            } else if connectionFailed {
                ContentUnavailableView(
                    "Window Unavailable",
                    systemImage: "rectangle.on.rectangle.slash",
                    description: Text("Close this window and open a new one.")
                )
            } else {
                ProgressView()
            }
        }
        #if os(macOS)
        .frame(
            minWidth: CGFloat(ProductWorkspaceWindowSizingPolicy.macOSMinimumSize.width),
            minHeight: CGFloat(ProductWorkspaceWindowSizingPolicy.macOSMinimumSize.height)
        )
        #endif
        .onAppear(perform: connect)
        #if os(macOS)
        .background {
            if let attachment {
                ProductWorkspaceWindowCloseObserver(onClose: disconnect) { size in
                    let workspace = attachment.workspace
                    guard appModel.workspaceState(for: workspace)?.macDisplaySize != size else { return }
                    _ = try? appModel.workspaceRegistry.update(workspace) { $0.macDisplaySize = size }
                }
            }
        }
        #else
        .onDisappear(perform: disconnect)
        #endif
    }

    private func connect() {
        guard attachment == nil else { return }
        do {
            let attachment = try appModel.connectProductWorkspaceScene(
                restoring: sceneIdentity,
                supportsMultipleWindows: supportsMultipleWindows
            )
            self.attachment = attachment
            connectionFailed = false
            if supportsMultipleWindows, sceneIdentity != attachment.identity {
                sceneIdentity = attachment.identity
            }
        } catch {
            connectionFailed = true
        }
    }

    private func disconnect() {
        guard let attachment else { return }
        self.attachment = nil
        Task { @MainActor in
            _ = await appModel.disconnectProductWorkspaceScene(attachment)
        }
    }
}

#if os(macOS)
private struct ProductWorkspaceWindowCloseObserver: NSViewRepresentable {
    let onClose: @MainActor () -> Void
    let onDisplay: @MainActor (PixelSize?) -> Void

    func makeNSView(context: Context) -> ProductWorkspaceWindowCloseView {
        let view = ProductWorkspaceWindowCloseView(onClose: onClose)
        view.onDisplay = onDisplay
        return view
    }

    func updateNSView(
        _ nsView: ProductWorkspaceWindowCloseView,
        context: Context
    ) {
        nsView.onClose = onClose
        nsView.onDisplay = onDisplay
    }
}

private final class ProductWorkspaceWindowCloseView: NSView {
    var onClose: @MainActor () -> Void
    var onDisplay: (@MainActor (PixelSize?) -> Void)?
    private weak var observedWindow: NSWindow?

    init(onClose: @escaping @MainActor () -> Void) {
        self.onClose = onClose
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard observedWindow !== window else { return }
        stopObservingWindow()
        guard let window else { return }
        observedWindow = window
        for name in [NSWindow.didChangeScreenNotification, NSWindow.didChangeBackingPropertiesNotification,
                     NSApplication.didChangeScreenParametersNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(displayChanged(_:)), name: name,
                object: name == NSApplication.didChangeScreenParametersNotification ? nil : window)
        }
        publishDisplay()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowWillClose(_:)),
            name: NSWindow.willCloseNotification,
            object: window
        )
    }

    @objc private func displayChanged(_ notification: Notification) {
        publishDisplay()
    }

    private func publishDisplay() {
        Task { @MainActor [weak self] in
            guard let self, let window = observedWindow else { return }
            onDisplay?(window.screen?.streamPixelSize)
        }
    }

    @objc private func windowWillClose(_ notification: Notification) {
        guard notification.object as? NSWindow === observedWindow else { return }
        onClose()
        stopObservingWindow()
    }

    private func stopObservingWindow() {
        NotificationCenter.default.removeObserver(self)
        self.observedWindow = nil
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}
#endif
#endif
