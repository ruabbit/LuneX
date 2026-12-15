#if os(macOS)
import AppKit
@preconcurrency import CoreVideo
import MetalKit
import XCTest

@MainActor
final class MacStreamInputCaptureViewTests: XCTestCase {
    func testDiagnosticsVisibilityIgnoresOtherWindowsAndSupersededCallbacks() async {
        let view = DiagnosticsWindowVisibilityView()
        var visible = true
        var updates: [Bool] = []
        view.isVisibleForUpdates = { _ in visible }
        view.onVisibilityChange = { updates.append($0) }
        let first = makeWindow(contentView: view)
        let second = makeWindow(contentView: NSView())
        let center = NotificationCenter.default
        XCTAssertTrue(updates.isEmpty)
        center.post(name: NSWindow.willCloseNotification, object: first)
        await waitForNextMainQueueTurn()
        XCTAssertEqual(updates, [false])

        center.post(name: NSWindow.didExposeNotification, object: first)
        await waitForNextMainQueueTurn()
        XCTAssertEqual(updates, [false, true])
        visible = false
        center.post(name: NSWindow.didChangeOcclusionStateNotification, object: first)
        await waitForNextMainQueueTurn()
        XCTAssertEqual(updates, [false, true, false])

        visible = true
        center.post(name: NSWindow.willCloseNotification, object: first)
        second.contentView = view
        center.post(name: NSWindow.willCloseNotification, object: first)
        await waitForNextMainQueueTurn()
        XCTAssertEqual(updates, [false, true, false, true])
        second.contentView = nil
        await waitForNextMainQueueTurn()
        XCTAssertEqual(updates.last, false)
    }

    func testWindowVisibilityResolverUsesForegroundKeyWindowOnlyAsStartupFallback() {
        XCTAssertTrue(AppKitWindowVisibilityResolver.resolve(
            isOrderedVisible: true,
            isMiniaturized: false,
            isOcclusionVisible: false,
            isKeyWindow: true,
            isApplicationActive: true
        ))
        XCTAssertFalse(AppKitWindowVisibilityResolver.resolve(
            isOrderedVisible: true,
            isMiniaturized: false,
            isOcclusionVisible: false,
            isKeyWindow: false,
            isApplicationActive: true
        ))
        XCTAssertFalse(AppKitWindowVisibilityResolver.resolve(
            isOrderedVisible: true,
            isMiniaturized: false,
            isOcclusionVisible: false,
            isKeyWindow: true,
            isApplicationActive: false
        ))
        XCTAssertFalse(AppKitWindowVisibilityResolver.resolve(
            isOrderedVisible: true,
            isMiniaturized: true,
            isOcclusionVisible: true,
            isKeyWindow: true,
            isApplicationActive: true
        ))
        XCTAssertFalse(AppKitWindowVisibilityResolver.resolve(
            isOrderedVisible: false,
            isMiniaturized: false,
            isOcclusionVisible: true,
            isKeyWindow: true,
            isApplicationActive: true
        ))
        XCTAssertTrue(AppKitWindowVisibilityResolver.resolve(
            isOrderedVisible: true,
            isMiniaturized: false,
            isOcclusionVisible: true,
            isKeyWindow: false,
            isApplicationActive: false
        ))
    }

    func testViewIsFlippedAndAcceptsFirstResponder() {
        let view = makeView()

        XCTAssertTrue(view.isFlipped)
        XCTAssertTrue(view.acceptsFirstResponder)
    }

    func testCaptureOwnsMouseMovedDeliveryOnlyWhileAttachedAndEnabled() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 180),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        let root = NSView(frame: window.contentView?.bounds ?? .zero)
        let view = makeView()
        window.acceptsMouseMovedEvents = false
        window.contentView = root

        root.addSubview(view)
        XCTAssertTrue(window.acceptsMouseMovedEvents)

        let replacement = makeView()
        root.addSubview(replacement)
        XCTAssertTrue(window.acceptsMouseMovedEvents)

        view.isInputCaptureEnabled = false
        XCTAssertTrue(window.acceptsMouseMovedEvents)

        replacement.isInputCaptureEnabled = false
        XCTAssertFalse(window.acceptsMouseMovedEvents)

        view.isInputCaptureEnabled = true
        XCTAssertTrue(window.acceptsMouseMovedEvents)

        view.removeFromSuperview()
        XCTAssertFalse(window.acceptsMouseMovedEvents)
    }

    func testKeyDownAndUpPreserveCharactersModifiersAndRepeat() throws {
        let recorder = MacInputSampleRecorder()
        let view = makeView(recorder: recorder)
        let keyDown = try keyEvent(
            type: .keyDown,
            keyCode: 0,
            characters: "A",
            modifiers: [.shift, .command],
            isRepeat: true
        )
        let keyUp = try keyEvent(
            type: .keyUp,
            keyCode: 0,
            characters: "A",
            modifiers: [.command]
        )

        view.keyDown(with: keyDown)
        view.keyUp(with: keyUp)

        XCTAssertEqual(recorder.samples, [
            .keyboard(MacKeyboardSample(
                rawKeyCode: 0,
                characters: "A",
                isDown: true,
                modifiers: [.shift, .command],
                isRepeat: true
            )),
            .keyboard(MacKeyboardSample(
                rawKeyCode: 0,
                characters: "A",
                isDown: false,
                modifiers: [.command],
                isRepeat: false
            ))
        ])
    }

    func testFlagsChangedBalancesLeftAndRightModifierTransitions() throws {
        let recorder = MacInputSampleRecorder()
        let view = makeView(recorder: recorder)

        view.flagsChanged(with: try flagsEvent(keyCode: 56, modifiers: [.shift]))
        view.flagsChanged(with: try flagsEvent(keyCode: 60, modifiers: [.shift]))
        view.flagsChanged(with: try flagsEvent(keyCode: 56, modifiers: [.shift]))
        view.flagsChanged(with: try flagsEvent(keyCode: 60, modifiers: []))

        XCTAssertEqual(recorder.keyboardSamples.map(\.rawKeyCode), [56, 60, 56, 60])
        XCTAssertEqual(recorder.keyboardSamples.map(\.isDown), [true, true, false, false])
        XCTAssertEqual(
            recorder.keyboardSamples.map(\.modifiers),
            [[.shift], [.shift], [.shift], []]
        )
    }

    func testReservedShortcutClassificationSurvivesModifierReleaseAndReset() throws {
        let recorder = MacInputSampleRecorder()
        let view = makeView(recorder: recorder)

        view.keyDown(with: try keyEvent(
            type: .keyDown,
            keyCode: 12,
            characters: "q",
            modifiers: [.command]
        ))
        view.keyUp(with: try keyEvent(
            type: .keyUp,
            keyCode: 12,
            characters: "q",
            modifiers: []
        ))
        view.keyDown(with: try keyEvent(
            type: .keyDown,
            keyCode: 53,
            characters: "\u{1B}",
            modifiers: []
        ))
        view.resetTransientInputState()
        view.keyUp(with: try keyEvent(
            type: .keyUp,
            keyCode: 53,
            characters: "\u{1B}",
            modifiers: []
        ))

        XCTAssertEqual(
            recorder.keyboardSamples.map(\.reservedShortcut),
            [.commandQ, .commandQ, .escapeCapture, nil]
        )
    }

    func testCommandKeyEquivalentAlwaysRemainsLocalWithoutRemoteSamples() throws {
        let recorder = MacInputSampleRecorder()
        let view = makeView(recorder: recorder)
        let commandQ = try keyEvent(
            type: .keyDown,
            keyCode: 12,
            characters: "q",
            modifiers: [.command]
        )

        XCTAssertFalse(view.performKeyEquivalent(with: commandQ))
        XCTAssertTrue(recorder.samples.isEmpty)

        let localRecorder = MacInputSampleRecorder()
        let localView = MacStreamInputCaptureView(
            forwardsSystemShortcuts: false,
            sampleHandler: { localRecorder.samples.append($0) }
        )
        XCTAssertFalse(localView.performKeyEquivalent(with: commandQ))
        XCTAssertTrue(localRecorder.samples.isEmpty)
    }

    func testEscapeRequestsOneCaptureExitAndNeverBecomesRemoteInput() throws {
        let recorder = MacInputSampleRecorder()
        var exitCount = 0
        let view = MacStreamInputCaptureView(
            forwardsSystemShortcuts: true,
            captureExitHandler: { exitCount += 1 },
            sampleHandler: { recorder.samples.append($0) }
        )
        let escape = try keyEvent(
            type: .keyDown,
            keyCode: 53,
            characters: "\u{1B}",
            modifiers: []
        )
        let repeatedEscape = try keyEvent(
            type: .keyDown,
            keyCode: 53,
            characters: "\u{1B}",
            modifiers: [],
            isRepeat: true
        )

        view.keyDown(with: escape)
        view.keyDown(with: repeatedEscape)

        XCTAssertEqual(exitCount, 1)
        XCTAssertEqual(recorder.keyboardSamples.count, 2)
        let adapter = MacInputAdapter(
            mapper: InputMapper(snapshot: coordinateSnapshot),
            cursorPolicy: CursorCapturePolicy(
                hidesSystemCursor: true,
                capturesRelativePointer: true,
                usesRemotePointer: true,
                reason: nil
            ),
            forwardsSystemShortcuts: true
        )
        for sample in recorder.keyboardSamples {
            XCTAssertEqual(
                adapter.keyboard(sample).policy,
                .reserveLocally(reason: MacReservedShortcut.escapeCapture.reason)
            )
        }
    }

    func testPointerButtonTranslatorSupportsKnownButtonsOnly() {
        XCTAssertEqual(MacPointerButtonTranslator.button(for: 0), .left)
        XCTAssertEqual(MacPointerButtonTranslator.button(for: 1), .right)
        XCTAssertEqual(MacPointerButtonTranslator.button(for: 2), .middle)
        XCTAssertEqual(MacPointerButtonTranslator.button(for: 3), .back)
        XCTAssertEqual(MacPointerButtonTranslator.button(for: 4), .forward)
        XCTAssertNil(MacPointerButtonTranslator.button(for: 5))
        XCTAssertNil(MacPointerButtonTranslator.button(for: -1))
    }

    func testScrollDeltaNormalizerClampsPreciseAndNormalizesLineDeltas() {
        XCTAssertEqual(MacScrollDeltaNormalizer.remoteDelta(0.25, hasPreciseDeltas: true), 30)
        XCTAssertEqual(MacScrollDeltaNormalizer.remoteDelta(4, hasPreciseDeltas: true), 120)
        XCTAssertEqual(MacScrollDeltaNormalizer.remoteDelta(-2, hasPreciseDeltas: true), -120)
        XCTAssertEqual(MacScrollDeltaNormalizer.remoteDelta(0, hasPreciseDeltas: true), 0)
        XCTAssertEqual(MacScrollDeltaNormalizer.remoteDelta(0.01, hasPreciseDeltas: false), 120)
        XCTAssertEqual(MacScrollDeltaNormalizer.remoteDelta(-99, hasPreciseDeltas: false), -120)
        XCTAssertEqual(MacScrollDeltaNormalizer.remoteDelta(0, hasPreciseDeltas: false), 0)
        XCTAssertNil(MacScrollDeltaNormalizer.remoteDelta(.infinity, hasPreciseDeltas: true))
        XCTAssertNil(MacScrollDeltaNormalizer.remoteDelta(.nan, hasPreciseDeltas: false))
    }

    func testPointerPointUsesNestedViewRelativeBackingCoordinates() throws {
        let recorder = MacInputSampleRecorder()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 400),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 500, height: 400))
        let container = NSView(frame: NSRect(x: 41, y: 53, width: 260, height: 210))
        let view = MacStreamInputCaptureView(
            frame: NSRect(x: 17, y: 29, width: 160, height: 120),
            sampleHandler: { recorder.samples.append($0) }
        )
        view.bounds = NSRect(x: 11, y: 23, width: 160, height: 120)
        window.contentView = root
        root.addSubview(container)
        container.addSubview(view)

        let localPoint = NSPoint(x: 47, y: 61)
        let locationInWindow = view.convert(localPoint, to: nil)
        view.mouseMoved(with: try mouseEvent(
            type: .mouseMoved,
            location: locationInWindow,
            windowNumber: window.windowNumber
        ))

        let sample = try XCTUnwrap(recorder.pointerSamples.last)
        let actual = try XCTUnwrap(sample.localPoint)
        let backingPoint = view.convertToBacking(localPoint)
        let backingBounds = view.convertToBacking(view.bounds)
        XCTAssertEqual(actual.x, backingPoint.x - backingBounds.minX, accuracy: 0.000_001)
        XCTAssertEqual(actual.y, backingPoint.y - backingBounds.minY, accuracy: 0.000_001)
    }

    func testPointerMovementPreservesHostVerifiedVerticalDirectionAndPressedButtonState() throws {
        let recorder = MacInputSampleRecorder()
        let view = makeView(recorder: recorder)

        view.mouseDown(with: try mouseEvent(type: .leftMouseDown))
        view.rightMouseDown(with: try mouseEvent(type: .rightMouseDown))
        view.rightMouseDragged(with: try cgMouseEvent(
            type: .rightMouseDragged,
            buttonNumber: 1,
            deltaX: 7,
            deltaY: -3
        ))
        view.mouseUp(with: try mouseEvent(type: .leftMouseUp))
        view.mouseMoved(with: try cgMouseEvent(
            type: .mouseMoved,
            buttonNumber: 0,
            deltaX: -2,
            deltaY: 5
        ))

        XCTAssertEqual(recorder.pointerSamples.count, 2)
        XCTAssertEqual(recorder.pointerSamples[0].deltaX, 7)
        XCTAssertEqual(recorder.pointerSamples[0].deltaY, -3)
        XCTAssertEqual(recorder.pointerSamples[0].buttons, [.left, .right])
        XCTAssertEqual(recorder.pointerSamples[1].deltaX, -2)
        XCTAssertEqual(recorder.pointerSamples[1].deltaY, 5)
        XCTAssertEqual(recorder.pointerSamples[1].buttons, [.right])
    }

    func testEveryPointerMovementEntryPointPreservesVerticalDirection() throws {
        let recorder = MacInputSampleRecorder()
        let view = makeView(recorder: recorder)

        view.mouseMoved(with: try cgMouseEvent(
            type: .mouseMoved,
            buttonNumber: 0,
            deltaX: 1,
            deltaY: 2
        ))
        view.mouseDragged(with: try cgMouseEvent(
            type: .leftMouseDragged,
            buttonNumber: 0,
            deltaX: 3,
            deltaY: -4
        ))
        view.rightMouseDragged(with: try cgMouseEvent(
            type: .rightMouseDragged,
            buttonNumber: 1,
            deltaX: 5,
            deltaY: 6
        ))
        view.otherMouseDragged(with: try cgMouseEvent(
            type: .otherMouseDragged,
            buttonNumber: 2,
            deltaX: 7,
            deltaY: -8
        ))

        XCTAssertEqual(recorder.pointerSamples.map(\.deltaX), [1, 3, 5, 7])
        XCTAssertEqual(recorder.pointerSamples.map(\.deltaY), [2, -4, 6, -8])
    }

    func testPressedPointerDragOutsideSurfaceRemainsAValidCaptureSample() throws {
        let recorder = MacInputSampleRecorder()
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 240))
        let view = MacStreamInputCaptureView(
            frame: root.bounds,
            sampleHandler: { recorder.samples.append($0) }
        )
        let window = makeWindow(contentView: root)
        root.addSubview(view)
        view.mouseDown(with: try mouseEvent(
            type: .leftMouseDown,
            location: NSPoint(x: 160, y: 120),
            windowNumber: window.windowNumber
        ))

        view.mouseDragged(with: try mouseEvent(
            type: .leftMouseDragged,
            location: NSPoint(x: 480, y: -80),
            windowNumber: window.windowNumber
        ))

        let sample = try XCTUnwrap(recorder.pointerSamples.last)
        let localPoint = try XCTUnwrap(sample.localPoint)
        XCTAssertEqual(sample.buttons, [.left])
        XCTAssertGreaterThan(localPoint.x, Double(view.bounds.maxX))
        XCTAssertLessThan(localPoint.y, Double(view.bounds.minY))
    }

    func testButtonCallbacksMapLeftRightMiddleBackAndForward() throws {
        let recorder = MacInputSampleRecorder()
        let view = makeView(recorder: recorder)

        view.mouseDown(with: try mouseEvent(type: .leftMouseDown))
        view.rightMouseDown(with: try mouseEvent(type: .rightMouseDown))
        for buttonNumber in 2...4 {
            view.otherMouseDown(with: try cgMouseEvent(
                type: .otherMouseDown,
                buttonNumber: buttonNumber
            ))
        }
        view.mouseUp(with: try mouseEvent(type: .leftMouseUp))
        view.rightMouseUp(with: try mouseEvent(type: .rightMouseUp))
        for buttonNumber in 2...4 {
            view.otherMouseUp(with: try cgMouseEvent(
                type: .otherMouseUp,
                buttonNumber: buttonNumber
            ))
        }

        XCTAssertEqual(
            recorder.buttonTransitions.map(\.button),
            [.left, .right, .middle, .back, .forward, .left, .right, .middle, .back, .forward]
        )
        XCTAssertEqual(
            recorder.buttonTransitions.map(\.isDown),
            [true, true, true, true, true, false, false, false, false, false]
        )
    }

    func testUnsupportedOtherButtonRemainsLocal() throws {
        let recorder = MacInputSampleRecorder()
        let view = makeView(recorder: recorder)

        view.otherMouseDown(with: try cgMouseEvent(type: .otherMouseDown, buttonNumber: 5))
        view.otherMouseUp(with: try cgMouseEvent(type: .otherMouseUp, buttonNumber: 5))

        XCTAssertTrue(recorder.samples.isEmpty)
    }

    func testResetClearsLocalPointerButtonTracking() throws {
        let recorder = MacInputSampleRecorder()
        let view = makeView(recorder: recorder)

        view.mouseDown(with: try mouseEvent(type: .leftMouseDown))
        view.resetTransientInputState()
        view.mouseDragged(with: try cgMouseEvent(
            type: .leftMouseDragged,
            buttonNumber: 0,
            deltaX: 1,
            deltaY: 1
        ))

        XCTAssertEqual(recorder.pointerSamples.last?.buttons, [])
    }

    func testScrollWheelRoutesPreciseAndLineDeltasAndRejectsZero() throws {
        let recorder = MacInputSampleRecorder()
        let view = makeView(recorder: recorder)
        let precise = try scrollEvent(units: .pixel, vertical: 2, horizontal: -3)
        let line = try scrollEvent(units: .line, vertical: -4, horizontal: 5)

        XCTAssertTrue(precise.hasPreciseScrollingDeltas)
        XCTAssertFalse(line.hasPreciseScrollingDeltas)
        view.scrollWheel(with: precise)
        view.scrollWheel(with: line)
        view.scrollWheel(with: try scrollEvent(units: .line, vertical: 0, horizontal: 0))

        XCTAssertEqual(recorder.scrollSamples.count, 2)
        assertScrollSample(recorder.scrollSamples[0], matches: precise)
        assertScrollSample(recorder.scrollSamples[1], matches: line)
    }

    func testDisabledActualSurfaceDoesNotEmitInputSamples() throws {
        let recorder = MacInputSampleRecorder()
        let view = MacStreamInputCaptureView(
            isInputCaptureEnabled: false,
            sampleHandler: { recorder.samples.append($0) }
        )

        view.mouseDown(with: try mouseEvent(type: .leftMouseDown))
        view.mouseMoved(with: try cgMouseEvent(
            type: .mouseMoved,
            buttonNumber: 0,
            deltaX: 4,
            deltaY: 2
        ))
        view.scrollWheel(with: try scrollEvent(units: .line, vertical: 1, horizontal: 0))

        XCTAssertTrue(recorder.samples.isEmpty)
    }

    func testSurfaceWindowCallbackTracksActualViewAttachment() throws {
        let view = makeView()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 240),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        var observedWindows: [NSWindow?] = []
        view.onWindowChange = { observedWindows.append($0) }

        window.contentView = view
        window.contentView = NSView()

        XCTAssertEqual(observedWindows.count, 2)
        let attachedWindow = try XCTUnwrap(observedWindows[0])
        XCTAssertTrue(attachedWindow === window)
        XCTAssertNil(observedWindows[1])
    }

    func testSurfaceAttachmentOwnerIsIdempotentAndRejectsStaleDismantle() {
        let monitor = RecordingAppKitLifecycleMonitor()
        let owner = MacStreamSurfaceAttachmentOwner(lifecycleMonitor: monitor)
        let firstView = makeView()
        let replacementView = makeView()
        let firstWindow = makeWindow(contentView: firstView)
        let replacementWindow = makeWindow(contentView: replacementView)

        owner.attach(to: firstView)
        owner.attach(to: firstView)
        XCTAssertEqual(monitor.attachedWindowIDs, [ObjectIdentifier(firstWindow)])

        owner.attach(to: replacementView)
        XCTAssertEqual(monitor.detachCount, 1)
        XCTAssertEqual(
            monitor.attachedWindowIDs,
            [ObjectIdentifier(firstWindow), ObjectIdentifier(replacementWindow)]
        )

        owner.detach(from: firstView)
        XCTAssertEqual(monitor.detachCount, 1)

        replacementWindow.contentView = NSView()
        XCTAssertEqual(monitor.detachCount, 2)
        replacementWindow.contentView = replacementView
        XCTAssertEqual(
            monitor.attachedWindowIDs,
            [
                ObjectIdentifier(firstWindow),
                ObjectIdentifier(replacementWindow),
                ObjectIdentifier(replacementWindow)
            ]
        )

        owner.detach(from: replacementView)
        owner.detach(from: replacementView)
        XCTAssertEqual(monitor.detachCount, 3)
        XCTAssertNil(replacementView.onWindowChange)
        XCTAssertNil(replacementView.onGeometryChange)
    }

    func testLifecycleMonitorClearsStateWhenActualSurfaceDetaches() {
        let lifecycle = PlatformLifecycleState()
        let monitor = AppKitLifecycleMonitor(lifecycle: lifecycle)
        let surface = makeView()
        let window = makeWindow(contentView: surface)
        monitor.attach(to: window, surface: surface)
        lifecycle.isVisible = true
        lifecycle.isFocused = true
        lifecycle.drawableSize = PixelSize(width: 640, height: 480)
        lifecycle.updateRenderPolicy()

        monitor.detach()

        XCTAssertFalse(lifecycle.isVisible)
        XCTAssertFalse(lifecycle.isFocused)
        XCTAssertNil(lifecycle.displayID)
        XCTAssertNil(lifecycle.maximumDisplayFramesPerSecond)
        XCTAssertEqual(lifecycle.headroom, DisplayHeadroom())
        XCTAssertEqual(lifecycle.drawableSize, .zero)
    }

    func testDeferredVisibilityRefreshCorrectsPreOrderAttachment() async {
        let lifecycle = PlatformLifecycleState()
        let visibility = MutableWindowVisibility(false)
        let monitor = AppKitLifecycleMonitor(
            lifecycle: lifecycle,
            windowVisibilityProvider: { _ in visibility.value }
        )
        let surface = makeView()
        let window = makeWindow(contentView: surface)

        monitor.attach(to: window, surface: surface)
        XCTAssertFalse(lifecycle.isVisible)
        visibility.value = true
        await waitForNextMainQueueTurn()

        XCTAssertTrue(lifecycle.isVisible)
        monitor.detach()
    }

    func testWindowExposeRefreshesVisibilityWithoutOcclusionChange() async {
        let lifecycle = PlatformLifecycleState()
        let visibility = MutableWindowVisibility(false)
        let monitor = AppKitLifecycleMonitor(
            lifecycle: lifecycle,
            windowVisibilityProvider: { _ in visibility.value }
        )
        let surface = makeView()
        let window = makeWindow(contentView: surface)
        monitor.attach(to: window, surface: surface)
        await Task.yield()
        await Task.yield()
        XCTAssertFalse(lifecycle.isVisible)

        visibility.value = true
        NotificationCenter.default.post(
            name: NSWindow.didExposeNotification,
            object: window
        )
        await Task.yield()
        await Task.yield()

        XCTAssertTrue(lifecycle.isVisible)
        monitor.detach()
    }

    func testReplacementMonitorOwnsSharedLifecycleBeforeOldDismantle() {
        let lifecycle = PlatformLifecycleState()
        let oldMonitor = AppKitLifecycleMonitor(lifecycle: lifecycle)
        let replacementMonitor = AppKitLifecycleMonitor(lifecycle: lifecycle)
        let oldSurface = makeView()
        let replacementSurface = makeView()
        let oldWindow = makeWindow(contentView: oldSurface)
        let replacementWindow = makeWindow(contentView: replacementSurface)
        oldMonitor.attach(to: oldWindow, surface: oldSurface)
        replacementMonitor.attach(to: replacementWindow, surface: replacementSurface)
        lifecycle.isVisible = true
        lifecycle.isFocused = true
        lifecycle.drawableSize = PixelSize(width: 640, height: 480)
        lifecycle.updateRenderPolicy()

        oldMonitor.detach()

        XCTAssertTrue(lifecycle.isVisible)
        XCTAssertTrue(lifecycle.isFocused)
        XCTAssertEqual(lifecycle.drawableSize, PixelSize(width: 640, height: 480))

        replacementMonitor.detach()
        XCTAssertFalse(lifecycle.isVisible)
        XCTAssertFalse(lifecycle.isFocused)
        XCTAssertEqual(lifecycle.drawableSize, .zero)
    }

    func testStaleWindowNotificationCannotOverwriteReplacementSurface() async {
        let lifecycle = PlatformLifecycleState()
        let oldMonitor = AppKitLifecycleMonitor(lifecycle: lifecycle)
        let replacementMonitor = AppKitLifecycleMonitor(lifecycle: lifecycle)
        let oldSurface = MacStreamInputCaptureView(
            frame: NSRect(x: 0, y: 0, width: 100, height: 80),
            sampleHandler: { _ in }
        )
        let replacementSurface = MacStreamInputCaptureView(
            frame: NSRect(x: 0, y: 0, width: 300, height: 180),
            sampleHandler: { _ in }
        )
        let oldWindow = makeWindow(contentView: oldSurface)
        let replacementWindow = makeWindow(contentView: replacementSurface)
        oldMonitor.attach(to: oldWindow, surface: oldSurface)
        replacementMonitor.attach(
            to: replacementWindow,
            surface: replacementSurface
        )
        await waitForNextMainQueueTurn()
        let expectedDrawableSize = backingPixelSize(of: replacementSurface)
        let expectedDisplayID = lifecycle.displayID
        let expectedDisplayRevision = lifecycle.displayRevision
        lifecycle.isVisible = true
        lifecycle.isFocused = true

        oldSurface.setFrameSize(NSSize(width: 777, height: 555))
        NotificationCenter.default.post(
            name: NSWindow.didResizeNotification,
            object: oldWindow
        )
        NotificationCenter.default.post(
            name: NSWindow.didChangeOcclusionStateNotification,
            object: oldWindow
        )
        NotificationCenter.default.post(
            name: NSWindow.didResignKeyNotification,
            object: oldWindow
        )
        await Task.yield()
        await Task.yield()

        XCTAssertEqual(lifecycle.drawableSize, expectedDrawableSize)
        XCTAssertEqual(lifecycle.displayID, expectedDisplayID)
        XCTAssertEqual(lifecycle.displayRevision, expectedDisplayRevision)
        XCTAssertTrue(lifecycle.isVisible)
        XCTAssertTrue(lifecycle.isFocused)
        oldMonitor.detach()
        XCTAssertEqual(lifecycle.drawableSize, expectedDrawableSize)
        replacementMonitor.detach()
    }

    func testLifecycleUsesActualSurfaceBackingGeometryInsteadOfWindowContent() {
        let lifecycle = PlatformLifecycleState()
        let monitor = AppKitLifecycleMonitor(lifecycle: lifecycle)
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 640, height: 480))
        let surface = MacStreamInputCaptureView(
            frame: NSRect(x: 31, y: 47, width: 213, height: 117),
            sampleHandler: { _ in }
        )
        let window = makeWindow(contentView: root)
        root.addSubview(surface)

        monitor.attach(to: window, surface: surface)

        let expected = backingPixelSize(of: surface)
        XCTAssertEqual(lifecycle.drawableSize, expected)
        XCTAssertEqual(
            surface.drawableSize,
            CGSize(width: expected.width, height: expected.height)
        )
        XCTAssertNotEqual(lifecycle.drawableSize, backingPixelSize(of: root))
        XCTAssertEqual(lifecycle.displayID, displayIdentity(of: window))
    }

    func testSurfaceFrameAndBoundsChangesRefreshCurrentGeometry() {
        let lifecycle = PlatformLifecycleState()
        let monitor = AppKitLifecycleMonitor(lifecycle: lifecycle)
        let owner = MacStreamSurfaceAttachmentOwner(lifecycleMonitor: monitor)
        let surface = MacStreamInputCaptureView(
            frame: NSRect(x: 0, y: 0, width: 200, height: 100),
            sampleHandler: { _ in }
        )
        let window = makeWindow(contentView: surface)
        XCTAssertTrue(surface.window === window)
        owner.attach(to: surface)

        surface.setFrameSize(NSSize(width: 321, height: 179))
        XCTAssertEqual(lifecycle.drawableSize, backingPixelSize(of: surface))

        surface.setBoundsSize(NSSize(width: 160, height: 90))
        XCTAssertEqual(lifecycle.drawableSize, backingPixelSize(of: surface))
    }

    func testSameWindowSurfaceReplacementChangesGeometrySource() {
        let lifecycle = PlatformLifecycleState()
        let monitor = AppKitLifecycleMonitor(lifecycle: lifecycle)
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 640, height: 480))
        let first = MacStreamInputCaptureView(
            frame: NSRect(x: 0, y: 0, width: 100, height: 80),
            sampleHandler: { _ in }
        )
        let replacement = MacStreamInputCaptureView(
            frame: NSRect(x: 0, y: 0, width: 300, height: 180),
            sampleHandler: { _ in }
        )
        let window = makeWindow(contentView: root)
        root.addSubview(first)
        root.addSubview(replacement)

        monitor.attach(to: window, surface: first)
        XCTAssertEqual(lifecycle.drawableSize, backingPixelSize(of: first))
        monitor.attach(to: window, surface: replacement)
        XCTAssertEqual(lifecycle.drawableSize, backingPixelSize(of: replacement))
    }

    func testWindowAndApplicationDisplayNotificationsRefreshActualSurface() async {
        let lifecycle = PlatformLifecycleState()
        let monitor = AppKitLifecycleMonitor(lifecycle: lifecycle)
        let surface = MacStreamInputCaptureView(
            frame: NSRect(x: 0, y: 0, width: 200, height: 100),
            sampleHandler: { _ in }
        )
        let window = makeWindow(contentView: surface)
        monitor.attach(to: window, surface: surface)
        let initialDisplayRevision = lifecycle.displayRevision
        let expectedDisplayID = displayIdentity(of: window)
        let notifications: [(Notification.Name, Any?)] = [
            (NSWindow.didResizeNotification, window),
            (NSWindow.didEndLiveResizeNotification, window),
            (NSWindow.didChangeBackingPropertiesNotification, window),
            (NSWindow.didChangeScreenNotification, window),
            (NSApplication.didChangeScreenParametersNotification, nil)
        ]

        for (index, notification) in notifications.enumerated() {
            surface.setFrameSize(NSSize(width: 210 + index, height: 110 + index))
            NotificationCenter.default.post(name: notification.0, object: notification.1)
            await Task.yield()
            XCTAssertEqual(lifecycle.drawableSize, backingPixelSize(of: surface))
            XCTAssertEqual(lifecycle.displayID, expectedDisplayID)
            XCTAssertEqual(lifecycle.displayRevision, initialDisplayRevision)
        }
    }

    func testScreenNotificationsRefreshMaximumDisplayFrameRate() async {
        let lifecycle = PlatformLifecycleState()
        let frameRate = MutableFrameRate(60)
        let monitor = AppKitLifecycleMonitor(
            lifecycle: lifecycle,
            maximumFramesPerSecondProvider: { _ in frameRate.value }
        )
        let surface = makeView()
        let window = makeWindow(contentView: surface)
        monitor.attach(to: window, surface: surface)
        XCTAssertEqual(lifecycle.maximumDisplayFramesPerSecond, 60)

        frameRate.value = 120
        NotificationCenter.default.post(
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        await Task.yield()
        await Task.yield()

        XCTAssertEqual(lifecycle.maximumDisplayFramesPerSecond, 120)
        monitor.detach()
        XCTAssertNil(lifecycle.maximumDisplayFramesPerSecond)
    }

    func testInputAdmissionOwnsResponderOnlyWhileEnabledAndAttached() throws {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 240))
        let sibling = NSView(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
        let view = MacStreamInputCaptureView(
            frame: root.bounds,
            isInputCaptureEnabled: false,
            sampleHandler: { _ in }
        )
        let window = makeWindow(contentView: root)
        let initialMouseCoalescing = NSEvent.isMouseCoalescingEnabled
        root.addSubview(sibling)
        root.addSubview(view)
        XCTAssertTrue(window.makeFirstResponder(sibling))
        XCTAssertTrue(window.firstResponder === sibling)

        view.isInputCaptureEnabled = true
        XCTAssertTrue(window.firstResponder === view)
        XCTAssertTrue(view.requestFirstResponderIfNeeded())
        XCTAssertFalse(NSEvent.isMouseCoalescingEnabled)

        XCTAssertTrue(window.makeFirstResponder(sibling))
        view.mouseDown(with: try mouseEvent(
            type: .leftMouseDown,
            windowNumber: window.windowNumber
        ))
        XCTAssertTrue(window.firstResponder === view)

        view.isInputCaptureEnabled = false
        XCTAssertFalse(window.firstResponder === view)
        XCTAssertFalse(view.requestFirstResponderIfNeeded())
        XCTAssertEqual(NSEvent.isMouseCoalescingEnabled, initialMouseCoalescing)
    }

    func testClosingCaptureWindowRestoresMouseCoalescing() async throws {
        let initial = NSEvent.isMouseCoalescingEnabled
        weak var releasedView: MacStreamInputCaptureView?
        autoreleasepool {
            let view = MacStreamInputCaptureView(
                frame: NSRect(x: 0, y: 0, width: 320, height: 240),
                isInputCaptureEnabled: true,
                sampleHandler: { _ in }
            )
            view.isPaused = true
            releasedView = view
            let window = makeWindow(contentView: view)
            window.isReleasedWhenClosed = false
            XCTAssertFalse(NSEvent.isMouseCoalescingEnabled)
            window.makeFirstResponder(nil)
            window.contentView = nil
            window.close()
        }
        for _ in 0..<50 where releasedView != nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNil(releasedView)
        XCTAssertEqual(NSEvent.isMouseCoalescingEnabled, initial)
    }

    func testStaleWindowCallbackCannotReattachReplacementOwner() {
        let monitor = RecordingAppKitLifecycleMonitor()
        let owner = MacStreamSurfaceAttachmentOwner(lifecycleMonitor: monitor)
        let oldView = makeView()
        let replacementView = makeView()
        let oldWindow = makeWindow(contentView: oldView)
        let replacementWindow = makeWindow(contentView: replacementView)
        owner.attach(to: oldView)
        let staleCallback = oldView.onWindowChange

        owner.attach(to: replacementView)
        staleCallback?(oldWindow)

        XCTAssertEqual(monitor.attachedWindowIDs, [
            ObjectIdentifier(oldWindow),
            ObjectIdentifier(replacementWindow)
        ])
        XCTAssertEqual(monitor.detachCount, 1)
    }

    func testCoordinatorUpdateRoutesActualEventsToLatestHandlers() throws {
        let firstRecorder = MacInputSampleRecorder()
        let replacementRecorder = MacInputSampleRecorder()
        var firstExitCount = 0
        var replacementExitCount = 0
        let coordinator = makeSurfaceCoordinator(
            inputSampleHandler: { firstRecorder.samples.append($0) },
            captureExitHandler: { firstExitCount += 1 }
        )
        let view = MacStreamInputCaptureView(
            sampleHandler: { coordinator.handle($0) }
        )
        let window = makeWindow(contentView: view)
        XCTAssertTrue(view.window === window)

        view.keyDown(with: try keyEvent(
            type: .keyDown,
            keyCode: 0,
            characters: "a",
            modifiers: []
        ))
        coordinator.exitCapture()
        coordinator.update(
            renderState: StreamRenderState(),
            inputPolicy: directSurfacePolicy,
            view: view,
            inputSampleHandler: { replacementRecorder.samples.append($0) },
            captureExitHandler: { replacementExitCount += 1 }
        )
        view.keyUp(with: try keyEvent(
            type: .keyUp,
            keyCode: 0,
            characters: "a",
            modifiers: []
        ))
        coordinator.exitCapture()

        XCTAssertEqual(firstRecorder.keyboardSamples.map(\.isDown), [true])
        XCTAssertEqual(replacementRecorder.keyboardSamples.map(\.isDown), [false])
        XCTAssertEqual(firstExitCount, 1)
        XCTAssertEqual(replacementExitCount, 1)
    }

    func testCoordinatorUpdateAppliesResolvedConfigurationToActualMetalSurface()
        throws {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let drawableSize = PixelSize(width: 1_920, height: 1_080)
        let lifecycle = PlatformLifecycleState()
        _ = lifecycle.updateSurface(
            displayID: "display-a",
            headroom: DisplayHeadroom(
                potential: 4,
                current: 2.5,
                reference: 1
            ),
            drawableSize: drawableSize
        )
        let metadata = VideoColorMetadata.hdr10VideoRange()
        let renderState = StreamRenderState(transform: RenderTransform(
            sourceSize: drawableSize,
            drawableSize: drawableSize,
            mode: .fit
        ))
        renderState.policy = .active
        renderState.hdrRenderResolution = HDRRenderConfigurationResolver.resolve(
            HDRRenderConfigurationResolverInput(
                decodedLayout: HDRDecodedPixelBufferLayout(
                    pixelFormat:
                        kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange,
                    width: drawableSize.width,
                    height: drawableSize.height,
                    planes: [
                        HDRDecodedPlaneDimensions(
                            width: drawableSize.width,
                            height: drawableSize.height
                        ),
                        HDRDecodedPlaneDimensions(
                            width: drawableSize.width / 2,
                            height: drawableSize.height / 2
                        )
                    ]
                ),
                colorMetadata: metadata,
                decoderGeneration: 20,
                userAllowsHDR: true,
                platformCapabilities:
                    HDRPlatformOutputCapabilityAdapter.current.capabilities,
                displaySnapshot: lifecycle.displaySnapshot,
                isDisplayRevisionExhausted: false,
                drawableState: HDRDrawableState(
                    isAvailable: true,
                    appliedSurfaceContract: nil
                )
            )
        )
        let coordinator = MacStreamSurfaceCoordinator(
            presentationSource: StreamVideoPresentationSource(),
            renderState: renderState,
            lifecycle: lifecycle,
            inputSampleHandler: { _ in },
            captureExitHandler: {}
        )
        let view = MacStreamInputCaptureView(
            frame: NSRect(x: 0, y: 0, width: 1_920, height: 1_080),
            device: device,
            isInputCaptureEnabled: false,
            sampleHandler: { _ in }
        )
        coordinator.presenter.configure(view)

        coordinator.update(
            renderState: renderState,
            inputPolicy: .inactive,
            view: view,
            inputSampleHandler: { _ in },
            captureExitHandler: {}
        )

        let active = try XCTUnwrap(
            coordinator.presenter.snapshot().activeConfiguration
        )
        XCTAssertEqual(active.decoderGeneration, 20)
        XCTAssertEqual(active.mappingMode, .hdrEDR)
        XCTAssertEqual(view.colorPixelFormat, .rgba16Float)
        let layer = try XCTUnwrap(view.layer as? CAMetalLayer)
        XCTAssertTrue(layer.wantsExtendedDynamicRangeContent)
        XCTAssertEqual(
            coordinator.presenter.snapshot().configurationTransitionCount,
            1
        )

        coordinator.update(
            renderState: renderState,
            inputPolicy: .inactive,
            view: view,
            inputSampleHandler: { _ in },
            captureExitHandler: {}
        )
        XCTAssertEqual(
            coordinator.presenter.snapshot().configurationTransitionCount,
            1
        )

        renderState.hdrRenderResolution = .closed(.inactiveSession)
        coordinator.update(
            renderState: renderState,
            inputPolicy: .inactive,
            view: view,
            inputSampleHandler: { _ in },
            captureExitHandler: {}
        )
        XCTAssertNil(coordinator.presenter.snapshot().activeConfiguration)
        XCTAssertEqual(view.colorPixelFormat, .bgra8Unorm_srgb)
        XCTAssertFalse(layer.wantsExtendedDynamicRangeContent)
        coordinator.detach(view)
    }

    func testSurfaceCaptureControllerKeepsDirectAdmissionWithoutCursorOwnership() {
        let operations = SurfaceCursorOperationsStub()
        let broker = MacCursorCaptureBroker(
            owner: MacCursorCaptureOwner(operations: operations)
        )
        let controller = MacStreamSurfaceCaptureController(broker: broker)
        let view = MacStreamInputCaptureView(
            isInputCaptureEnabled: false,
            sampleHandler: { _ in }
        )
        let window = makeWindow(contentView: view)
        XCTAssertTrue(view.window === window)

        controller.update(relativeSurfacePolicy, for: view)
        XCTAssertTrue(view.isInputCaptureEnabled)
        XCTAssertEqual(operations.calls, [.association(false), .hide])

        controller.update(directSurfacePolicy, for: view)
        XCTAssertTrue(view.isInputCaptureEnabled)
        XCTAssertEqual(operations.calls, [
            .association(false),
            .hide,
            .association(true),
            .unhide
        ])
        XCTAssertFalse(broker.snapshot().ownsHiddenCursor)
        XCTAssertFalse(broker.snapshot().ownsPointerDisassociation)
    }

    func testReplacementCaptureLeaseRejectsStaleSurfaceRelease() {
        let operations = SurfaceCursorOperationsStub()
        let broker = MacCursorCaptureBroker(
            owner: MacCursorCaptureOwner(operations: operations)
        )
        let firstController = MacStreamSurfaceCaptureController(broker: broker)
        let replacementController = MacStreamSurfaceCaptureController(broker: broker)
        let firstView = MacStreamInputCaptureView(
            isInputCaptureEnabled: false,
            sampleHandler: { _ in }
        )
        let replacementView = MacStreamInputCaptureView(
            isInputCaptureEnabled: false,
            sampleHandler: { _ in }
        )
        let firstWindow = makeWindow(contentView: firstView)
        let replacementWindow = makeWindow(contentView: replacementView)
        XCTAssertTrue(firstView.window === firstWindow)
        XCTAssertTrue(replacementView.window === replacementWindow)

        firstController.update(relativeSurfacePolicy, for: firstView)
        replacementController.update(relativeSurfacePolicy, for: replacementView)
        firstController.detach(from: firstView)

        XCTAssertTrue(replacementView.isInputCaptureEnabled)
        XCTAssertTrue(broker.snapshot().ownsHiddenCursor)
        XCTAssertTrue(broker.snapshot().ownsPointerDisassociation)
        XCTAssertEqual(operations.calls, [.association(false), .hide])

        replacementController.detach(from: replacementView)
        XCTAssertEqual(operations.calls, [
            .association(false),
            .hide,
            .association(true),
            .unhide
        ])
    }

    func testStaleCoordinatorDismantleCannotReleaseReplacementCursorLease() {
        let operations = SurfaceCursorOperationsStub()
        let broker = MacCursorCaptureBroker(
            owner: MacCursorCaptureOwner(operations: operations)
        )
        let firstCoordinator = makeSurfaceCoordinator(cursorBroker: broker)
        let replacementCoordinator = makeSurfaceCoordinator(cursorBroker: broker)
        let firstView = MacStreamInputCaptureView(
            isInputCaptureEnabled: false,
            sampleHandler: { firstCoordinator.handle($0) }
        )
        let replacementView = MacStreamInputCaptureView(
            isInputCaptureEnabled: false,
            sampleHandler: { replacementCoordinator.handle($0) }
        )
        let firstWindow = makeWindow(contentView: firstView)
        let replacementWindow = makeWindow(contentView: replacementView)
        XCTAssertTrue(firstView.window === firstWindow)
        XCTAssertTrue(replacementView.window === replacementWindow)

        firstCoordinator.captureController.update(relativeSurfacePolicy, for: firstView)
        firstCoordinator.attachmentOwner.attach(to: firstView)
        replacementCoordinator.captureController.update(
            relativeSurfacePolicy,
            for: replacementView
        )
        replacementCoordinator.attachmentOwner.attach(to: replacementView)

        MetalStreamSurface.dismantleNSView(
            firstView,
            coordinator: firstCoordinator
        )

        XCTAssertTrue(replacementView.isInputCaptureEnabled)
        XCTAssertTrue(broker.snapshot().ownsHiddenCursor)
        XCTAssertTrue(broker.snapshot().ownsPointerDisassociation)
        XCTAssertEqual(operations.calls, [.association(false), .hide])

        MetalStreamSurface.dismantleNSView(
            replacementView,
            coordinator: replacementCoordinator
        )
        XCTAssertEqual(operations.calls, [
            .association(false),
            .hide,
            .association(true),
            .unhide
        ])
    }

    func testCaptureControllerCanMovePolicyToReplacementViewAfterDetach() {
        let operations = SurfaceCursorOperationsStub()
        let broker = MacCursorCaptureBroker(
            owner: MacCursorCaptureOwner(operations: operations)
        )
        let controller = MacStreamSurfaceCaptureController(broker: broker)
        let firstView = MacStreamInputCaptureView(
            isInputCaptureEnabled: false,
            sampleHandler: { _ in }
        )
        let replacementView = MacStreamInputCaptureView(
            isInputCaptureEnabled: false,
            sampleHandler: { _ in }
        )
        controller.update(relativeSurfacePolicy, for: firstView)
        controller.attachmentDidChange(for: firstView, isAttached: true)
        controller.attachmentDidChange(for: firstView, isAttached: false)
        controller.attachmentDidChange(for: replacementView, isAttached: true)

        XCTAssertFalse(firstView.isInputCaptureEnabled)
        XCTAssertTrue(replacementView.isInputCaptureEnabled)
        XCTAssertTrue(broker.snapshot().ownsHiddenCursor)
        XCTAssertTrue(broker.snapshot().ownsPointerDisassociation)
        XCTAssertEqual(operations.calls, [
            .association(false),
            .hide,
            .association(true),
            .unhide,
            .association(false),
            .hide
        ])

        controller.detach(from: replacementView)
    }

    func testCursorAssociationFailureKeepsSurfaceAdmissionClosed() {
        let operations = SurfaceCursorOperationsStub(failingAssociationCalls: [1])
        let broker = MacCursorCaptureBroker(
            owner: MacCursorCaptureOwner(operations: operations)
        )
        let controller = MacStreamSurfaceCaptureController(broker: broker)
        let view = MacStreamInputCaptureView(
            isInputCaptureEnabled: false,
            sampleHandler: { _ in }
        )
        let window = makeWindow(contentView: view)
        XCTAssertTrue(view.window === window)

        controller.update(relativeSurfacePolicy, for: view)

        XCTAssertFalse(view.isInputCaptureEnabled)
        XCTAssertEqual(broker.snapshot().transitionFailureCount, 1)
        XCTAssertFalse(broker.snapshot().ownsHiddenCursor)
        XCTAssertFalse(broker.snapshot().ownsPointerDisassociation)
    }

    func testEscapeDoesNotDisableDirectPointerAdmission() {
        let broker = MacCursorCaptureBroker(
            owner: MacCursorCaptureOwner(operations: SurfaceCursorOperationsStub())
        )
        let controller = MacStreamSurfaceCaptureController(broker: broker)
        let view = MacStreamInputCaptureView(
            isInputCaptureEnabled: false,
            sampleHandler: { _ in }
        )
        let window = makeWindow(contentView: view)
        XCTAssertTrue(view.window === window)
        controller.update(directSurfacePolicy, for: view)

        controller.exitRelativeCapture()

        XCTAssertTrue(view.isInputCaptureEnabled)
    }

    func testRepeatedDismantleClosesAdmissionAndClearsSurfaceOwnership() throws {
        let lifecycle = PlatformLifecycleState()
        let recorder = MacInputSampleRecorder()
        let coordinator = makeSurfaceCoordinator(
            lifecycle: lifecycle,
            inputSampleHandler: { recorder.samples.append($0) }
        )
        let view = MacStreamInputCaptureView(
            sampleHandler: { coordinator.handle($0) }
        )
        let window = makeWindow(contentView: view)
        coordinator.presenter.configure(view)
        coordinator.attachmentOwner.attach(to: view)
        coordinator.update(
            renderState: StreamRenderState(),
            inputPolicy: directSurfacePolicy,
            view: view,
            inputSampleHandler: { recorder.samples.append($0) },
            captureExitHandler: {}
        )
        lifecycle.isVisible = true
        lifecycle.isFocused = true
        lifecycle.drawableSize = PixelSize(width: 320, height: 240)
        lifecycle.updateRenderPolicy()
        view.isPaused = false
        XCTAssertTrue(window.firstResponder === view)

        view.mouseDown(with: try mouseEvent(
            type: .leftMouseDown,
            windowNumber: window.windowNumber
        ))
        MetalStreamSurface.dismantleNSView(view, coordinator: coordinator)
        MetalStreamSurface.dismantleNSView(view, coordinator: coordinator)
        view.mouseDragged(with: try cgMouseEvent(
            type: .leftMouseDragged,
            buttonNumber: 0,
            deltaX: 1,
            deltaY: 1
        ))

        XCTAssertFalse(view.isInputCaptureEnabled)
        XCTAssertNil(view.onWindowChange)
        XCTAssertNil(view.delegate)
        XCTAssertTrue(view.isPaused)
        XCTAssertFalse(window.firstResponder === view)
        XCTAssertFalse(lifecycle.isVisible)
        XCTAssertFalse(lifecycle.isFocused)
        XCTAssertEqual(lifecycle.drawableSize, .zero)
        XCTAssertEqual(recorder.samples.count, 1)
    }

    func testDisplayLinkOwnerUsesSourceCadenceOneFrameLatencyAndCleanTeardown()
        throws
    {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let view = MTKView(
            frame: NSRect(x: 0, y: 0, width: 320, height: 240),
            device: device
        )
        view.wantsLayer = true
        let runtime = RecordingMacMetalDisplayLinkRuntime()
        let owner = MacMetalDisplayLinkOwner { _ in runtime }
        let presenter = StreamMetalPresenter(
            presentationSource: StreamVideoPresentationSource(),
            renderState: StreamRenderState()
        )

        XCTAssertTrue(owner.attach(to: view, presenter: presenter))
        owner.apply(
            StreamMetalViewSchedule(
                isPaused: false,
                preferredFramesPerSecond: 144,
                requestsImmediateDraw: false
            ),
            to: view
        )

        XCTAssertTrue(view.isPaused)
        XCTAssertEqual(view.preferredFramesPerSecond, 144)
        XCTAssertEqual(runtime.addCount, 1)
        XCTAssertEqual(runtime.preferredFrameLatency, 1)
        XCTAssertEqual(runtime.preferredFrameRateRange.minimum, 144)
        XCTAssertEqual(runtime.preferredFrameRateRange.maximum, 144)
        XCTAssertEqual(runtime.preferredFrameRateRange.preferred, 144)
        XCTAssertFalse(runtime.isPaused)
        XCTAssertEqual(
            owner.snapshot(),
            MacMetalDisplayLinkSnapshot(
                isAttached: true,
                isUsingDisplayLink: true,
                isPaused: false,
                preferredFramesPerSecond: 144,
                preferredFrameLatency: 1
            )
        )

        owner.apply(
            StreamMetalViewSchedule(
                isPaused: true,
                preferredFramesPerSecond: 60,
                requestsImmediateDraw: true
            ),
            to: view
        )
        XCTAssertTrue(runtime.isPaused)
        owner.detach(from: view)
        XCTAssertEqual(runtime.invalidateCount, 1)
        XCTAssertNil(runtime.delegate)
        XCTAssertFalse(owner.snapshot().isAttached)
    }

    func testDisplayLinkOwnerFallsBackToMTKViewSchedulingWithoutMetalLayerRuntime()
        throws
    {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let view = MTKView(
            frame: NSRect(x: 0, y: 0, width: 320, height: 240),
            device: device
        )
        let owner = MacMetalDisplayLinkOwner { _ in nil }
        let presenter = StreamMetalPresenter(
            presentationSource: StreamVideoPresentationSource(),
            renderState: StreamRenderState()
        )
        XCTAssertFalse(owner.attach(to: view, presenter: presenter))

        owner.apply(
            StreamMetalViewSchedule(
                isPaused: false,
                preferredFramesPerSecond: 120,
                requestsImmediateDraw: false
            ),
            to: view
        )

        XCTAssertFalse(view.isPaused)
        XCTAssertEqual(view.preferredFramesPerSecond, 120)
        XCTAssertFalse(owner.snapshot().isUsingDisplayLink)
        owner.detach(from: view)
    }

    func testSurfaceCoordinatorDefersDisplayLinkUntilDecodedFrameIsReady()
        throws
    {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let view = MacStreamInputCaptureView(
            frame: NSRect(x: 0, y: 0, width: 320, height: 240),
            device: device,
            sampleHandler: { _ in }
        )
        view.wantsLayer = true
        let runtime = RecordingMacMetalDisplayLinkRuntime()
        let renderState = StreamRenderState()
        renderState.policy = .active
        renderState.negotiatedVideoFramesPerSecond = 144
        renderState.maximumDisplayFramesPerSecond = 144
        let coordinator = MacStreamSurfaceCoordinator(
            presentationSource: StreamVideoPresentationSource(),
            renderState: renderState,
            lifecycle: PlatformLifecycleState(),
            inputSampleHandler: { _ in },
            captureExitHandler: {},
            displayLinkRuntimeFactory: { _ in runtime }
        )

        coordinator.configure(view, renderState: renderState)

        XCTAssertEqual(runtime.addCount, 0)
        XCTAssertTrue(view.isPaused)
        XCTAssertFalse(coordinator.displayLinkOwner.snapshot().isAttached)

        let metadata = VideoColorMetadata.hdr10VideoRange()
        renderState.decodedVideoPresentationContract =
            StreamVideoDecodedPresentationContract(
                decoderGeneration: 1,
                colorMetadata: metadata,
                decodedLayout: HDRDecodedPixelBufferLayout(
                    pixelFormat:
                        kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange,
                    width: 320,
                    height: 240,
                    planes: [
                        HDRDecodedPlaneDimensions(width: 320, height: 240),
                        HDRDecodedPlaneDimensions(width: 160, height: 120)
                    ]
                )
            )
        let activeSchedule = coordinator.update(
            renderState: renderState,
            inputPolicy: .inactive,
            view: view,
            inputSampleHandler: { _ in },
            captureExitHandler: {}
        )

        XCTAssertEqual(runtime.addCount, 1)
        XCTAssertFalse(runtime.isPaused)
        XCTAssertEqual(activeSchedule.preferredFramesPerSecond, 144)

        renderState.decodedVideoPresentationContract = nil
        let waitingSchedule = coordinator.update(
            renderState: renderState,
            inputPolicy: .inactive,
            view: view,
            inputSampleHandler: { _ in },
            captureExitHandler: {}
        )

        XCTAssertTrue(waitingSchedule.isPaused)
        XCTAssertTrue(waitingSchedule.requestsImmediateDraw)
        XCTAssertEqual(runtime.invalidateCount, 1)
        XCTAssertTrue(view.isPaused)
        XCTAssertFalse(coordinator.displayLinkOwner.snapshot().isAttached)
    }

    private func makeView(
        recorder: MacInputSampleRecorder = MacInputSampleRecorder()
    ) -> MacStreamInputCaptureView {
        MacStreamInputCaptureView(
            forwardsSystemShortcuts: true,
            sampleHandler: { recorder.samples.append($0) }
        )
    }

    private func keyEvent(
        type: NSEvent.EventType,
        keyCode: UInt16,
        characters: String?,
        modifiers: NSEvent.ModifierFlags,
        isRepeat: Bool = false
    ) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(
            with: type,
            location: .zero,
            modifierFlags: modifiers,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: characters ?? "",
            charactersIgnoringModifiers: characters ?? "",
            isARepeat: isRepeat,
            keyCode: keyCode
        ))
    }

    private func mouseEvent(
        type: NSEvent.EventType,
        location: NSPoint = .zero,
        windowNumber: Int = 0
    ) throws -> NSEvent {
        try XCTUnwrap(NSEvent.mouseEvent(
            with: type,
            location: location,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: windowNumber,
            context: nil,
            eventNumber: 1,
            clickCount: 1,
            pressure: 1
        ))
    }

    private func makeWindow(contentView: NSView) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 240),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = contentView
        return window
    }

    private func makeSurfaceCoordinator(
        lifecycle: PlatformLifecycleState = PlatformLifecycleState(),
        inputSampleHandler: @escaping MacStreamInputCaptureView.SampleHandler = { _ in },
        captureExitHandler: @escaping @MainActor () -> Void = {},
        cursorBroker: MacCursorCaptureBroker = .shared
    ) -> MacStreamSurfaceCoordinator {
        MacStreamSurfaceCoordinator(
            presentationSource: StreamVideoPresentationSource(),
            renderState: StreamRenderState(),
            lifecycle: lifecycle,
            inputSampleHandler: inputSampleHandler,
            captureExitHandler: captureExitHandler,
            cursorBroker: cursorBroker
        )
    }

    private var relativeSurfacePolicy: MacInputSurfacePolicy {
        MacInputSurfacePolicy(
            admitsInput: true,
            cursorPolicy: CursorCapturePolicyResolver.resolve(
                isStreamActive: true,
                isVisible: true,
                isFocused: true,
                prefersRemotePointer: true
            ),
            forwardsSystemShortcuts: true
        )
    }

    private var directSurfacePolicy: MacInputSurfacePolicy {
        MacInputSurfacePolicy(
            admitsInput: true,
            cursorPolicy: CursorCapturePolicyResolver.resolve(
                isStreamActive: true,
                isVisible: true,
                isFocused: true,
                prefersRemotePointer: false
            ),
            forwardsSystemShortcuts: false
        )
    }

    private func backingPixelSize(of view: NSView) -> PixelSize {
        let backingBounds = view.convertToBacking(view.bounds)
        return PixelSize(
            width: Int(backingBounds.width.rounded()),
            height: Int(backingBounds.height.rounded())
        )
    }

    private func displayIdentity(of window: NSWindow) -> String? {
        (
            window.screen?.deviceDescription[
                NSDeviceDescriptionKey("NSScreenNumber")
            ] as? NSNumber
        ).map { String($0.uint32Value) }
    }

    private func cgMouseEvent(
        type: CGEventType,
        buttonNumber: Int,
        deltaX: Int64 = 0,
        deltaY: Int64 = 0
    ) throws -> NSEvent {
        let button = try XCTUnwrap(CGMouseButton(rawValue: UInt32(buttonNumber)))
        let event = try XCTUnwrap(CGEvent(
            mouseEventSource: nil,
            mouseType: type,
            mouseCursorPosition: .zero,
            mouseButton: button
        ))
        event.setIntegerValueField(.mouseEventDeltaX, value: deltaX)
        event.setIntegerValueField(.mouseEventDeltaY, value: deltaY)
        return try XCTUnwrap(NSEvent(cgEvent: event))
    }

    private func scrollEvent(
        units: CGScrollEventUnit,
        vertical: Int32,
        horizontal: Int32
    ) throws -> NSEvent {
        let event = try XCTUnwrap(CGEvent(
            scrollWheelEvent2Source: nil,
            units: units,
            wheelCount: 2,
            wheel1: vertical,
            wheel2: horizontal,
            wheel3: 0
        ))
        return try XCTUnwrap(NSEvent(cgEvent: event))
    }

    private func assertScrollSample(
        _ sample: MacScrollSample,
        matches event: NSEvent,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let expectedX = MacScrollDeltaNormalizer.remoteDelta(
            Double(event.scrollingDeltaX),
            hasPreciseDeltas: event.hasPreciseScrollingDeltas
        )
        let expectedY = MacScrollDeltaNormalizer.remoteDelta(
            Double(event.scrollingDeltaY),
            hasPreciseDeltas: event.hasPreciseScrollingDeltas
        )
        XCTAssertEqual(sample.deltaX, expectedX, file: file, line: line)
        XCTAssertEqual(sample.deltaY, expectedY, file: file, line: line)
        XCTAssertNotNil(sample.localPoint, file: file, line: line)
    }

    private func flagsEvent(
        keyCode: UInt16,
        modifiers: NSEvent.ModifierFlags
    ) throws -> NSEvent {
        try keyEvent(
            type: .flagsChanged,
            keyCode: keyCode,
            characters: nil,
            modifiers: modifiers
        )
    }

    private var coordinateSnapshot: StreamCoordinateSnapshot {
        StreamCoordinateSnapshot.resolve(
            revision: 1,
            sourceSize: PixelSize(width: 1920, height: 1080),
            drawableSize: PixelSize(width: 1920, height: 1080),
            mode: .fit
        )!
    }

    private func waitForNextMainQueueTurn() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                continuation.resume()
            }
        }
    }
}

@MainActor
private final class SurfaceCursorOperationsStub: MacCursorSystemOperating {
    enum Call: Equatable {
        case hide
        case unhide
        case association(Bool)
    }

    private(set) var calls: [Call] = []
    private let failingAssociationCalls: Set<Int>
    private var associationCallCount = 0

    init(failingAssociationCalls: Set<Int> = []) {
        self.failingAssociationCalls = failingAssociationCalls
    }

    func hideCursor() {
        calls.append(.hide)
    }

    func unhideCursor() {
        calls.append(.unhide)
    }

    func setPointerAssociation(enabled: Bool) -> Bool {
        associationCallCount += 1
        calls.append(.association(enabled))
        return !failingAssociationCalls.contains(associationCallCount)
    }
}

@MainActor
private final class MacInputSampleRecorder {
    var samples: [MacPlatformInputSample] = []

    var keyboardSamples: [MacKeyboardSample] {
        samples.compactMap {
            guard case let .keyboard(sample) = $0 else { return nil }
            return sample
        }
    }

    var pointerSamples: [MacPointerSample] {
        samples.compactMap {
            guard case let .pointerMove(sample) = $0 else { return nil }
            return sample
        }
    }

    var scrollSamples: [MacScrollSample] {
        samples.compactMap {
            guard case let .scroll(sample) = $0 else { return nil }
            return sample
        }
    }

    var buttonTransitions: [RecordedPointerButtonTransition] {
        samples.compactMap {
            guard case let .button(button, isDown, _) = $0 else { return nil }
            return RecordedPointerButtonTransition(button: button, isDown: isDown)
        }
    }
}

@MainActor
private final class RecordingMacMetalDisplayLinkRuntime:
    MacMetalDisplayLinkRuntiming {
    var delegate: (any CAMetalDisplayLinkDelegate)?
    var preferredFrameLatency: Float = 0
    var preferredFrameRateRange = CAFrameRateRange(
        minimum: 0,
        maximum: 0,
        preferred: 0
    )
    var isPaused = true
    private(set) var addCount = 0
    private(set) var invalidateCount = 0

    func add(to runLoop: RunLoop, forMode mode: RunLoop.Mode) {
        _ = runLoop
        _ = mode
        addCount += 1
    }

    func invalidate() {
        invalidateCount += 1
    }
}

private struct RecordedPointerButtonTransition {
    var button: PointerButton
    var isDown: Bool
}

@MainActor
private final class MutableWindowVisibility {
    var value: Bool

    init(_ value: Bool) {
        self.value = value
    }
}

@MainActor
private final class MutableFrameRate {
    var value: Int

    init(_ value: Int) {
        self.value = value
    }
}

@MainActor
private final class RecordingAppKitLifecycleMonitor: AppKitLifecycleMonitoring {
    private(set) var attachedWindowIDs: [ObjectIdentifier] = []
    private(set) var attachedSurfaceIDs: [ObjectIdentifier] = []
    private(set) var geometryChangeCount = 0
    private(set) var detachCount = 0

    func attach(to window: NSWindow, surface: NSView) {
        attachedWindowIDs.append(ObjectIdentifier(window))
        attachedSurfaceIDs.append(ObjectIdentifier(surface))
    }

    func surfaceGeometryDidChange() {
        geometryChangeCount += 1
    }

    func detach() {
        detachCount += 1
    }
}
#endif
