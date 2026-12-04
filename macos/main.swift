import Cocoa
import WebKit

// MARK: - Transparent Non-Activating Floating Panel

final class FloatingPetPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        return frameRect
    }
}

// MARK: - Hook State Model

struct NekoHookState: Codable {
    var hookEventName: String?
    var conversationId: String?
    var title: String?
    var model: String?
    var toolName: String?
    var inputTokens: Int?
    var cacheReadTokens: Int?
    var outputTokens: Int?
    var error: String?
    var terminationReason: String?
    var transcriptPath: String?
    var updatedAt: Double?
}

// MARK: - Main Application Controller

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate {
    // Compact size cleanly frames the cat, centered bilingual bubbles, and pixel parachute
    // while keeping 100% of the panel inside Antigravity's active window & monitor visibleFrame.
    private let compactW: CGFloat = 280
    private let compactH: CGFloat = 200
    private let expandedW: CGFloat = 300
    private let expandedH: CGFloat = 468
    private var panelW: CGFloat = 280
    private var panelH: CGFloat = 200
    private let catEdgePad: CGFloat = 18

    private var panel: FloatingPetPanel!
    private var webView: WKWebView!

    private var hitRects: [CGRect] = []
    private var isDragging = false
    private var isParachuting = false
    private var isDialogOpen = false
    private var catSize: CGFloat = 76
    private var openBelow = false
    private var webReady = false

    // Screen-space drag & parachute state
    private var dragStartMouse: NSPoint = .zero
    private var dragStartOrigin: NSPoint = .zero
    private var lastMouseX: CGFloat = 0
    private var dragContainmentRect: NSRect?
    private var homeFloorCatBottomY: CGFloat = 120
    private var dragTimer: Timer?
    private var parachuteTimer: Timer?
    private var parachuteBaseX: CGFloat = 0
    private var parachuteStartCatY: CGFloat = 0
    private var parachuteTargetCatY: CGFloat = 0
    private var parachuteLastTick: TimeInterval = 0
    private var parachuteElapsed: TimeInterval = 0
    private var hitTestTimer: Timer?
    private var statePollTimer: Timer?

    private var globalMouseDownMonitor: Any?
    private var globalMouseUpMonitor: Any?
    private var appearanceObservation: NSKeyValueObservation?

    // Preferences & bilingual locale
    private let defaults = UserDefaults.standard
    private let kOnlyAntigravity = "onlyShowForAntigravity"
    private let kSavedOriginX = "panelOriginX"
    private let kSavedOriginY = "panelOriginY"
    private let kHasSavedOrigin = "hasSavedOrigin"
    private let kPreferredLang = "preferredLang"

    private var currentLang: String {
        get {
            if let saved = defaults.string(forKey: kPreferredLang), saved == "zh" || saved == "en" {
                return saved
            }
            let sys = Locale.preferredLanguages.first?.lowercased() ?? "en"
            return sys.hasPrefix("zh") ? "zh" : "en"
        }
        set {
            let norm = newValue.lowercased().hasPrefix("zh") ? "zh" : "en"
            defaults.set(norm, forKey: kPreferredLang)
        }
    }

    private var isChinese: Bool { currentLang == "zh" }

    private var onlyShowForAntigravity: Bool {
        get { defaults.object(forKey: kOnlyAntigravity) == nil ? true : defaults.bool(forKey: kOnlyAntigravity) }
        set {
            defaults.set(newValue, forKey: kOnlyAntigravity)
            applySpaceCollectionBehavior()
            updateVisibilityForFrontmostApp()
        }
    }
    private var manuallyHidden = false
    private var isPanelShown = true

    private let stateDirURL: URL = {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".antigravity-neko")
    }()
    private var stateFileURL: URL { stateDirURL.appendingPathComponent("state.json") }
    private var pidFileURL: URL { stateDirURL.appendingPathComponent("neko.pid") }
    private var appPathFileURL: URL { stateDirURL.appendingPathComponent("app_path.txt") }
    private var mutedPidFileURL: URL { stateDirURL.appendingPathComponent("muted_agy_pid.txt") }
    private var lastStateModTime: Date?
    private var lastTranscriptPath: String?
    private var lastTranscriptModTime: Date?
    private var lastTranscriptSize: UInt64 = 0
    private var lastActiveHookEvent: String = "Stop"
    private var lastActivityTimestamp: Double = 0
    private var lastRawState: String = "idle"
    private var lastTotalTokens: Int = 0
    private var lastMaxTokens: Int = 1000000
    private var watchdogTimer: Timer?
    private var antigravityMissingSince: TimeInterval?
    private let exitGraceSeconds: TimeInterval = 15.0
    private var lockedScreenFrame: NSRect?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        writeRuntimeMarkers()
        setupPanelAndWebView()
        setupObservers()
        startTimers()
        if !isAntigravityRunning() {
            antigravityMissingSince = Date().timeIntervalSince1970
            fadePanel(visible: false, animated: false)
        } else {
            updateVisibilityForFrontmostApp()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        dragTimer?.invalidate()
        parachuteTimer?.invalidate()
        hitTestTimer?.invalidate()
        statePollTimer?.invalidate()
        watchdogTimer?.invalidate()
        if let m = globalMouseDownMonitor { NSEvent.removeMonitor(m) }
        if let m = globalMouseUpMonitor { NSEvent.removeMonitor(m) }
        try? FileManager.default.removeItem(at: pidFileURL)
    }

    private func isAntigravityRunning() -> Bool {
        return NSWorkspace.shared.runningApplications.contains { app in
            let bid = app.bundleIdentifier ?? ""
            let name = app.localizedName ?? ""
            return bid == "com.google.antigravity" || name == "Antigravity"
        }
    }

    private func writeRuntimeMarkers() {
        try? FileManager.default.createDirectory(at: stateDirURL, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: mutedPidFileURL)
        let pidStr = "\(ProcessInfo.processInfo.processIdentifier)"
        try? pidStr.write(to: pidFileURL, atomically: true, encoding: .utf8)
        let bundlePath = Bundle.main.bundlePath
        if bundlePath.hasSuffix(".app") {
            try? bundlePath.write(to: appPathFileURL, atomically: true, encoding: .utf8)
        }
    }

    // MARK: - Bilingual Right-Click Context Menu (Zero Top Menu Bar Footprint)

    private func formattedStatusSummary() -> String {
        let stateMapZH: [String: String] = [
            "idle": "待机中", "thinking": "思考中", "tool_use": "干活中",
            "done": "完成啦", "error": "出错了", "sleep": "打盹中",
        ]
        let stateMapEN: [String: String] = [
            "idle": "Idle", "thinking": "Thinking", "tool_use": "Working",
            "done": "Done", "error": "Error", "sleep": "Zzz",
        ]
        let stateLabel = (isChinese ? stateMapZH[lastRawState] : stateMapEN[lastRawState]) ?? lastRawState
        let tokStr = lastTotalTokens >= 1000
            ? String(format: "%.1fk", Double(lastTotalTokens) / 1000.0)
            : "\(lastTotalTokens)"
        let pctStr = lastMaxTokens > 0
            ? " (\(min(100, Int(round(Double(lastTotalTokens) * 100.0 / Double(lastMaxTokens)))))%)"
            : ""
        return "\(stateLabel) · \(tokStr)\(pctStr)"
    }

    private func buildContextMenu() -> NSMenu {
        let menu = NSMenu()
        let zh = isChinese

        let status = NSMenuItem(
            title: zh ? "状态：\(formattedStatusSummary())" : "Status: \(formattedStatusSummary())",
            action: nil,
            keyEquivalent: ""
        )
        status.isEnabled = false
        menu.addItem(status)
        menu.addItem(.separator())

        let onlyAgy = NSMenuItem(
            title: zh ? "仅在 Antigravity 前台显示" : "Only show when Antigravity is active",
            action: #selector(toggleOnlyAntigravity),
            keyEquivalent: ""
        )
        onlyAgy.target = self
        onlyAgy.state = onlyShowForAntigravity ? .on : .off
        menu.addItem(onlyAgy)

        let snapItem = NSMenuItem(
            title: zh ? "归位到 Antigravity 输入框附近" : "Snap back to composer corner",
            action: #selector(resetPositionToAntigravity),
            keyEquivalent: ""
        )
        snapItem.target = self
        menu.addItem(snapItem)

        let testItem = NSMenuItem(
            title: zh ? "测试思考彩虹动效 (3秒)" : "Test rainbow thinking glow (3s)",
            action: #selector(testThinkingAnimation),
            keyEquivalent: ""
        )
        testItem.target = self
        menu.addItem(testItem)

        let langItem = NSMenuItem(
            title: zh ? "Switch to English" : "切换为简体中文",
            action: #selector(toggleLanguageFromMenu),
            keyEquivalent: ""
        )
        langItem.target = self
        menu.addItem(langItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: zh ? "退出 Antigravity Neko" : "Quit Antigravity Neko",
            action: #selector(quitApp),
            keyEquivalent: ""
        )
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    private func popupContextMenu(webX: CGFloat, webY: CGFloat) {
        let menu = buildContextMenu()
        let viewPt = NSPoint(x: webX, y: max(0, webView.bounds.height - webY))
        menu.popUp(positioning: nil, at: viewPt, in: webView)
    }

    @objc private func toggleOnlyAntigravity() {
        onlyShowForAntigravity.toggle()
    }

    @objc private func toggleLanguageFromMenu() {
        let next = isChinese ? "en" : "zh"
        currentLang = next
        evalJS("window.__agyPet?.setLanguage('\(next)', false)")
    }

    @objc private func resetPositionToAntigravity() {
        manuallyHidden = false
        defaults.set(false, forKey: kHasSavedOrigin)
        positionPanelNearAntigravity(save: true)
        updateVisibilityForFrontmostApp()
    }

    @objc private func testThinkingAnimation() {
        manuallyHidden = false
        showPanelOnCurrentSpace(animated: true)
        evalJS("window.__agyPet?.setState('thinking')")
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
            self?.evalJS("window.__agyPet?.setState('done')")
        }
    }

    @objc private func quitApp() {
        if let agy = NSWorkspace.shared.runningApplications.first(where: {
            ($0.bundleIdentifier ?? "") == "com.google.antigravity" || ($0.localizedName ?? "") == "Antigravity"
        }) {
            try? FileManager.default.createDirectory(at: stateDirURL, withIntermediateDirectories: true)
            try? "\(agy.processIdentifier)".write(to: mutedPidFileURL, atomically: true, encoding: .utf8)
        }
        NSApp.terminate(nil)
    }

    // MARK: - Panel & WKWebView Setup

    private func setupPanelAndWebView() {
        let initialOrigin = computeInitialOrigin()
        homeFloorCatBottomY = catBottomScreenY(for: initialOrigin)
        let rect = NSRect(origin: initialOrigin, size: NSSize(width: panelW, height: panelH))

        panel = FloatingPetPanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        applySpaceCollectionBehavior()

        let config = WKWebViewConfiguration()
        config.userContentController.add(self, name: "petBridge")

        // Inject auto-detected language + skins.json at document start (zero file:// CORS friction)
        config.userContentController.addUserScript(WKUserScript(
            source: "window.__AGY_LANG__ = '\(currentLang)';",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))
        if let resURL = Bundle.main.resourceURL {
            let skinsURL = resURL.appendingPathComponent("assets/skins.json")
            if let skinsText = try? String(contentsOf: skinsURL, encoding: .utf8) {
                config.userContentController.addUserScript(WKUserScript(
                    source: "window.__AGY_SKINS__ = \(skinsText);",
                    injectionTime: .atDocumentStart,
                    forMainFrameOnly: true
                ))
            }
        }

        webView = WKWebView(frame: NSRect(origin: .zero, size: rect.size), configuration: config)
        webView.navigationDelegate = self
        webView.setValue(false, forKey: "drawsBackground")
        webView.autoresizingMask = [.width, .height]

        panel.contentView = webView

        if let resURL = Bundle.main.resourceURL {
            let htmlURL = resURL.appendingPathComponent("desktop.html")
            webView.loadFileURL(htmlURL, allowingReadAccessTo: resURL)
        }

        panel.orderFrontRegardless()
    }

    // MARK: - Strict Current-Window & Single-Screen Containment (Zero Cross-Monitor Escape)

    private func antigravityWindowAppKitFrame() -> NSRect? {
        guard let primaryH = NSScreen.screens.first?.frame.height,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        var bestRect: CGRect?
        var bestArea: CGFloat = 0
        for win in list {
            let owner = (win[kCGWindowOwnerName as String] as? String) ?? ""
            let layer = (win[kCGWindowLayer as String] as? Int) ?? 1
            let alpha = (win[kCGWindowAlpha as String] as? Double) ?? 1.0
            guard layer == 0, alpha > 0.01, owner == "Antigravity" else { continue }
            if let boundsDict = win[kCGWindowBounds as String] as? NSDictionary,
               let cgRect = CGRect(dictionaryRepresentation: boundsDict),
               cgRect.width > 400, cgRect.height > 300 {
                let area = cgRect.width * cgRect.height
                if area > bestArea {
                    bestArea = area
                    bestRect = cgRect
                }
            }
        }
        guard let r = bestRect else { return nil }
        return NSRect(x: r.origin.x, y: primaryH - r.maxY, width: r.width, height: r.height)
    }

    private func screenForRect(_ rect: NSRect) -> NSScreen {
        var bestScreen = NSScreen.main ?? NSScreen.screens.first!
        var bestOverlap: CGFloat = -1
        for s in NSScreen.screens {
            let inter = s.frame.intersection(rect)
            let area = inter.isNull ? 0 : inter.width * inter.height
            if area > bestOverlap {
                bestOverlap = area
                bestScreen = s
            }
        }
        return bestScreen
    }

    private func antigravityScreen() -> NSScreen {
        if let winRect = antigravityWindowAppKitFrame() {
            return screenForRect(winRect)
        }
        return NSScreen.main ?? NSScreen.screens.first!
    }

    private func activeLockedScreen() -> NSScreen {
        if let locked = lockedScreenFrame,
           let matched = NSScreen.screens.first(where: { $0.frame == locked }) {
            return matched
        }
        let s = antigravityScreen()
        lockedScreenFrame = s.frame
        return s
    }

    /// Strict containment rectangle: Antigravity's current window intersected with the monitor's
    /// safe visibleFrame (excluding menu bar, Dock, and secondary monitor seams), inset by 4px.
    private func computeContainmentRect(on screen: NSScreen? = nil, useCachedDragRect: Bool = false) -> NSRect {
        if useCachedDragRect, let cached = dragContainmentRect {
            return cached
        }
        let targetScreen = screen ?? activeLockedScreen()
        let safeScreen = targetScreen.visibleFrame.insetBy(dx: 4, dy: 4)
        if let winRect = antigravityWindowAppKitFrame() {
            let inter = winRect.intersection(safeScreen)
            if !inter.isNull, inter.width >= panelW + 4, inter.height >= panelH + 4 {
                return inter
            }
        }
        return safeScreen
    }

    private func originFromAntigravityWindow(_ appKitWin: NSRect, on screen: NSScreen) -> NSPoint {
        let catCenterX = appKitWin.maxX - 110
        let catBottomAppKitY = appKitWin.minY + 104
        let originX = catCenterX - panelW / 2
        let originY = catBottomAppKitY - catEdgePad
        return clampPanelOrigin(NSPoint(x: originX, y: originY), on: screen)
    }

    private func computeInitialOrigin() -> NSPoint {
        let agyScreen = antigravityScreen()
        lockedScreenFrame = agyScreen.frame
        if defaults.bool(forKey: kHasSavedOrigin) {
            let saved = NSPoint(
                x: CGFloat(defaults.double(forKey: kSavedOriginX)),
                y: CGFloat(defaults.double(forKey: kSavedOriginY))
            )
            let savedCenter = catScreenCenter(for: saved)
            if agyScreen.visibleFrame.contains(savedCenter) {
                return clampPanelOrigin(saved, on: agyScreen)
            }
        }
        return preferredAntigravityOrigin()
    }

    private func preferredAntigravityOrigin() -> NSPoint {
        if let winRect = antigravityWindowAppKitFrame() {
            let screen = screenForRect(winRect)
            lockedScreenFrame = screen.frame
            return originFromAntigravityWindow(winRect, on: screen)
        }
        let screen = activeLockedScreen()
        let vf = screen.visibleFrame
        let originX = vf.maxX - 130 - panelW / 2
        let originY = vf.minY + 110
        return clampPanelOrigin(NSPoint(x: originX, y: originY), on: screen)
    }

    private func syncScreenWithAntigravityIfNeeded() {
        guard !isDragging, !isParachuting, let panel else { return }
        guard let winRect = antigravityWindowAppKitFrame() else { return }
        let agyScreen = screenForRect(winRect)
        let curCenter = catScreenCenter(for: panel.frame.origin)
        if lockedScreenFrame != agyScreen.frame || !agyScreen.visibleFrame.contains(curCenter) {
            lockedScreenFrame = agyScreen.frame
            let targetOrigin = originFromAntigravityWindow(winRect, on: agyScreen)
            panel.setFrameOrigin(targetOrigin)
            homeFloorCatBottomY = catBottomScreenY(for: targetOrigin)
            savePanelOrigin(targetOrigin)
            syncDesktopMetrics()
        } else {
            // Also keep the cat cleanly inside Antigravity's current window if the window moved/resized
            let clamped = clampPanelOrigin(panel.frame.origin, on: agyScreen)
            if abs(clamped.x - panel.frame.origin.x) > 2 || abs(clamped.y - panel.frame.origin.y) > 2 {
                panel.setFrameOrigin(clamped)
                homeFloorCatBottomY = catBottomScreenY(for: clamped)
                savePanelOrigin(clamped)
                syncDesktopMetrics()
            }
        }
    }

    private func positionPanelNearAntigravity(save: Bool) {
        cancelParachute()
        let origin = preferredAntigravityOrigin()
        panel.setFrameOrigin(origin)
        homeFloorCatBottomY = catBottomScreenY(for: origin)
        if save { savePanelOrigin(origin) }
        syncDesktopMetrics()
    }

    private func catBottomScreenY(for origin: NSPoint) -> CGFloat {
        let catH = catSize * 38.0 / 36.0
        let catBottomFromPanelBottom: CGFloat = openBelow ? (panelH - catEdgePad - catH) : catEdgePad
        return origin.y + catBottomFromPanelBottom
    }

    private func savePanelOrigin(_ origin: NSPoint) {
        let center = catScreenCenter(for: origin)
        let bottomY = catBottomScreenY(for: origin)
        defaults.set(Double(center.x - compactW / 2), forKey: kSavedOriginX)
        defaults.set(Double(bottomY - catEdgePad), forKey: kSavedOriginY)
        defaults.set(true, forKey: kHasSavedOrigin)
    }

    private func catScreenCenter(for origin: NSPoint) -> NSPoint {
        let catH = catSize * 38.0 / 36.0
        let catCenterX = origin.x + panelW / 2
        let catBottomFromPanelBottom: CGFloat = openBelow ? (panelH - catEdgePad - catH) : catEdgePad
        let catCenterY = origin.y + catBottomFromPanelBottom + catH / 2
        return NSPoint(x: catCenterX, y: catCenterY)
    }

    private func clampPanelOrigin(_ origin: NSPoint, on screen: NSScreen? = nil, useCachedDragRect: Bool = false) -> NSPoint {
        let bounds = computeContainmentRect(on: screen, useCachedDragRect: useCachedDragRect)
        let minOriginX = bounds.minX
        let maxOriginX = max(minOriginX, bounds.maxX - panelW)
        let minOriginY = bounds.minY
        let maxOriginY = max(minOriginY, bounds.maxY - panelH)

        return NSPoint(
            x: max(minOriginX, min(maxOriginX, origin.x)),
            y: max(minOriginY, min(maxOriginY, origin.y))
        )
    }

    private func resizePanelForDialog(open: Bool) {
        guard let panel else { return }
        let oldOrigin = panel.frame.origin
        let catCenterX = oldOrigin.x + panelW / 2
        let catBottomY = catBottomScreenY(for: oldOrigin)
        let catH = catSize * 38.0 / 36.0
        let screen = activeLockedScreen()
        let bounds = computeContainmentRect(on: screen)

        if open {
            panelW = expandedW
            panelH = expandedH
            let spaceAbove = bounds.maxY - (catBottomY + catH)
            openBelow = spaceAbove < (expandedH - catH - catEdgePad)
        } else {
            panelW = compactW
            panelH = compactH
            openBelow = false
        }

        let newBottomOffset: CGFloat = openBelow ? (panelH - catEdgePad - catH) : catEdgePad
        let rawOrigin = NSPoint(x: catCenterX - panelW / 2, y: catBottomY - newBottomOffset)
        let clampedOrigin = clampPanelOrigin(rawOrigin, on: screen)
        panel.setFrame(NSRect(origin: clampedOrigin, size: NSSize(width: panelW, height: panelH)), display: true)
        syncDesktopMetrics()
    }

    private func syncDesktopMetrics() {
        guard webReady else { return }
        let origin = panel.frame.origin
        let center = catScreenCenter(for: origin)
        let bounds = computeContainmentRect(useCachedDragRect: isDragging || isParachuting)
        let facing = center.x >= bounds.midX ? "left" : "right"
        evalJS("window.__agyPet?.setDesktopMetrics({ facing: '\(facing)', openBelow: \(openBelow ? "true" : "false") })")
    }

    // MARK: - Observers & Timers

    private func setupObservers() {
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(frontmostAppChanged),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(activeSpaceChanged),
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(appTerminated(_:)),
            name: NSWorkspace.didTerminateApplicationNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(appLaunched(_:)),
            name: NSWorkspace.didLaunchApplicationNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        appearanceObservation = NSApp.observe(\.effectiveAppearance, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor in
                self?.syncSystemTheme()
            }
        }

        globalMouseDownMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isDialogOpen else { return }
                if !self.isMouseInsideHitRects() {
                    self.evalJS("window.__agyPet?.closeDialog()")
                }
            }
        }

        globalMouseUpMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp]) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isDragging else { return }
                self.finishScreenDrag()
            }
        }
    }

    @objc private func frontmostAppChanged() {
        syncScreenWithAntigravityIfNeeded()
        updateVisibilityForFrontmostApp()
    }

    @objc private func activeSpaceChanged() {
        syncScreenWithAntigravityIfNeeded()
        updateVisibilityForFrontmostApp()
    }

    @objc private func screenParametersChanged() {
        syncScreenWithAntigravityIfNeeded()
    }

    @objc private func appTerminated(_ notification: Notification) {
        checkAntigravityLifecycle()
    }

    @objc private func appLaunched(_ notification: Notification) {
        if isAntigravityRunning() {
            antigravityMissingSince = nil
            updateVisibilityForFrontmostApp()
        }
    }

    private func checkAntigravityLifecycle() {
        if isAntigravityRunning() {
            if antigravityMissingSince != nil {
                antigravityMissingSince = nil
                updateVisibilityForFrontmostApp()
            }
            syncScreenWithAntigravityIfNeeded()
            return
        }
        // Grace window (15s) keeps the cat alive across quick Antigravity auto-update restarts
        if isDialogOpen { evalJS("window.__agyPet?.closeDialog()") }
        fadePanel(visible: false, animated: true)

        let now = Date().timeIntervalSince1970
        if let missingSince = antigravityMissingSince {
            if now - missingSince >= exitGraceSeconds {
                NSApp.terminate(nil)
            }
        } else {
            antigravityMissingSince = now
        }
    }

    private func applySpaceCollectionBehavior() {
        guard let panel else { return }
        if onlyShowForAntigravity {
            panel.collectionBehavior = [.fullScreenAuxiliary]
        } else {
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        }
    }

    private func fadePanel(visible: Bool, animated: Bool = true) {
        isPanelShown = visible
        if !visible {
            panel.ignoresMouseEvents = true
        }
        let targetAlpha: CGFloat = visible ? 1.0 : 0.0
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.12
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = targetAlpha
            }
        } else {
            panel.alphaValue = targetAlpha
        }
    }

    private func showPanelOnCurrentSpace(animated: Bool = true) {
        if !panel.isVisible || !panel.isOnActiveSpace {
            if onlyShowForAntigravity {
                panel.alphaValue = 0
                panel.orderOut(nil)
                panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
                panel.orderFrontRegardless()
                panel.collectionBehavior = [.fullScreenAuxiliary]
            } else {
                panel.orderFrontRegardless()
            }
        }
        fadePanel(visible: true, animated: animated)
    }

    private func updateVisibilityForFrontmostApp() {
        if manuallyHidden {
            if isDialogOpen { evalJS("window.__agyPet?.closeDialog()") }
            fadePanel(visible: false, animated: false)
            panel.orderOut(nil)
            return
        }
        if !onlyShowForAntigravity {
            applySpaceCollectionBehavior()
            if !panel.isVisible { panel.orderFrontRegardless() }
            fadePanel(visible: true, animated: true)
            return
        }
        guard let front = NSWorkspace.shared.frontmostApplication else { return }
        let bid = front.bundleIdentifier ?? ""
        let name = front.localizedName ?? ""
        let isAgy = bid == "com.google.antigravity"
            || bid == "io.github.antigravity-neko"
            || name.localizedCaseInsensitiveContains("Antigravity")

        if isAgy {
            showPanelOnCurrentSpace(animated: true)
        } else {
            if isDialogOpen { evalJS("window.__agyPet?.closeDialog()") }
            if panel.isOnActiveSpace {
                fadePanel(visible: false, animated: true)
            }
        }
    }

    private func syncSystemTheme() {
        guard webReady else { return }
        let isDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        evalJS("document.documentElement.setAttribute('data-theme', '\(isDark ? "dark" : "light")')")
    }

    private func startTimers() {
        hitTestTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.updateClickThrough()
            }
        }
        RunLoop.main.add(hitTestTimer!, forMode: .common)

        statePollTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollHookStateAndTranscript()
            }
        }
        RunLoop.main.add(statePollTimer!, forMode: .common)

        watchdogTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.checkAntigravityLifecycle()
            }
        }
        RunLoop.main.add(watchdogTimer!, forMode: .common)
    }

    private func isMouseInsideHitRects() -> Bool {
        let mouse = NSEvent.mouseLocation
        let frame = panel.frame
        guard frame.contains(mouse) else { return false }
        let wx = mouse.x - frame.origin.x
        let wy = frame.height - (mouse.y - frame.origin.y)
        let pt = CGPoint(x: wx, y: wy)
        if hitRects.isEmpty {
            return CGRect(x: (panelW - 96) / 2, y: panelH - 120, width: 96, height: 100).contains(pt)
        }
        return hitRects.contains { $0.contains(pt) }
    }

    private func updateClickThrough() {
        guard panel.isVisible, panel.isOnActiveSpace, isPanelShown else {
            if !panel.ignoresMouseEvents { panel.ignoresMouseEvents = true }
            return
        }
        let shouldAcceptMouse = isDragging || isMouseInsideHitRects()
        if panel.ignoresMouseEvents == shouldAcceptMouse {
            panel.ignoresMouseEvents = !shouldAcceptMouse
        }
    }

    // MARK: - Window-Contained 60fps Scruff Dragging & Pixel Parachute Descent

    private func beginScreenDrag() {
        cancelParachute()
        if isDialogOpen {
            isDialogOpen = false
            evalJS("window.__agyPet?.closeDialog()")
        }
        if panelW != compactW || panelH != compactH || openBelow {
            resizePanelForDialog(open: false)
        }

        // Snapshot strict current-window containment box once at drag start for buttery 60fps clamping
        dragContainmentRect = computeContainmentRect(on: activeLockedScreen(), useCachedDragRect: false)

        isDragging = true
        panel.ignoresMouseEvents = false
        dragStartMouse = NSEvent.mouseLocation
        dragStartOrigin = panel.frame.origin
        lastMouseX = dragStartMouse.x

        dragTimer?.invalidate()
        dragTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tickScreenDrag()
            }
        }
        RunLoop.main.add(dragTimer!, forMode: .common)
    }

    private func tickScreenDrag() {
        guard isDragging else { return }
        let mouse = NSEvent.mouseLocation
        let dx = mouse.x - dragStartMouse.x
        let dy = mouse.y - dragStartMouse.y
        let vx = mouse.x - lastMouseX
        lastMouseX = mouse.x

        let nextOrigin = clampPanelOrigin(
            NSPoint(x: dragStartOrigin.x + dx, y: dragStartOrigin.y + dy),
            useCachedDragRect: true
        )
        panel.setFrameOrigin(nextOrigin)

        let center = catScreenCenter(for: nextOrigin)
        let bounds = computeContainmentRect(useCachedDragRect: true)
        let facing = center.x >= bounds.midX ? "left" : "right"
        evalJS("window.__agyPet?.updateDesktopDrag(\(String(format: "%.2f", vx)), '\(facing)')")
    }

    private func finishScreenDrag() {
        guard isDragging else { return }
        isDragging = false
        dragTimer?.invalidate()
        dragTimer = nil

        let curOrigin = panel.frame.origin
        let curCatY = catBottomScreenY(for: curOrigin)
        let liftedHeight = curCatY - homeFloorCatBottomY

        if liftedHeight >= 55 {
            beginParachuteDescent(targetCatBottomY: homeFloorCatBottomY)
            return
        }

        dragContainmentRect = nil
        homeFloorCatBottomY = curCatY
        savePanelOrigin(curOrigin)
        syncDesktopMetrics()
        evalJS("window.__agyPet?.endDesktopDrag()")
    }

    private func beginParachuteDescent(targetCatBottomY: CGFloat) {
        isParachuting = true
        parachuteBaseX = panel.frame.origin.x
        parachuteStartCatY = catBottomScreenY(for: panel.frame.origin)
        parachuteTargetCatY = targetCatBottomY
        parachuteLastTick = CACurrentMediaTime()
        parachuteElapsed = 0

        evalJS("window.__agyPet?.startDesktopParachute()")

        parachuteTimer?.invalidate()
        parachuteTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tickParachuteDescent()
            }
        }
        RunLoop.main.add(parachuteTimer!, forMode: .common)
    }

    private func tickParachuteDescent() {
        guard isParachuting else { return }
        let now = CACurrentMediaTime()
        let dt = min(0.05, max(0.001, now - parachuteLastTick))
        parachuteLastTick = now
        parachuteElapsed += dt

        let curOrigin = panel.frame.origin
        let curCatY = catBottomScreenY(for: curOrigin)
        let remaining = curCatY - parachuteTargetCatY
        let totalDist = max(1.0, parachuteStartCatY - parachuteTargetCatY)

        let speed: CGFloat = 76.0
        let easeFactor: CGFloat = remaining < 36 ? (0.55 + 0.45 * max(0, remaining) / 36.0) : 1.0
        let nextCatY = curCatY - speed * easeFactor * CGFloat(dt)

        let catBottomOffset: CGFloat = openBelow ? (panelH - catEdgePad - catSize * 38.0 / 36.0) : catEdgePad
        if nextCatY <= parachuteTargetCatY {
            let finalOrigin = clampPanelOrigin(
                NSPoint(x: parachuteBaseX, y: parachuteTargetCatY - catBottomOffset),
                useCachedDragRect: true
            )
            panel.setFrameOrigin(finalOrigin)
            isParachuting = false
            dragContainmentRect = nil
            parachuteTimer?.invalidate()
            parachuteTimer = nil
            savePanelOrigin(finalOrigin)
            syncDesktopMetrics()
            evalJS("window.__agyPet?.endDesktopParachute()")
            return
        }

        let progress = min(1.0, max(0.0, (parachuteStartCatY - nextCatY) / totalDist))
        let taper = remaining < 48 ? max(0.0, remaining / 48.0) : 1.0
        let swayX = CGFloat(sin(parachuteElapsed * 2.5)) * 20.0 * taper
        let tiltDeg = cos(parachuteElapsed * 2.5) * 9.5 * Double(taper)

        let nextOrigin = clampPanelOrigin(
            NSPoint(x: parachuteBaseX + swayX, y: nextCatY - catBottomOffset),
            useCachedDragRect: true
        )
        panel.setFrameOrigin(nextOrigin)

        let center = catScreenCenter(for: nextOrigin)
        let bounds = computeContainmentRect(useCachedDragRect: true)
        let facing = center.x >= bounds.midX ? "left" : "right"
        evalJS("window.__agyPet?.updateDesktopParachute(\(String(format: "%.2f", tiltDeg)), \(String(format: "%.3f", progress)), '\(facing)')")
    }

    private func cancelParachute() {
        guard isParachuting else { return }
        isParachuting = false
        dragContainmentRect = nil
        parachuteTimer?.invalidate()
        parachuteTimer = nil
    }

    // MARK: - WKScriptMessageHandler & WKNavigationDelegate

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "petBridge", let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }

        switch type {
        case "ready":
            webReady = true
            syncSystemTheme()
            syncDesktopMetrics()
            lastStateModTime = nil
            pollHookStateAndTranscript()

        case "hitRects":
            if let arr = body["rects"] as? [[String: Any]] {
                hitRects = arr.compactMap { d in
                    guard let x = d["x"] as? CGFloat ?? (d["x"] as? Double).map({ CGFloat($0) }),
                          let y = d["y"] as? CGFloat ?? (d["y"] as? Double).map({ CGFloat($0) }),
                          let w = d["w"] as? CGFloat ?? (d["w"] as? Double).map({ CGFloat($0) }),
                          let h = d["h"] as? CGFloat ?? (d["h"] as? Double).map({ CGFloat($0) }) else { return nil }
                    return CGRect(x: x, y: y, width: w, height: h)
                }
            }
            if let open = body["isDialogOpen"] as? Bool { isDialogOpen = open }
            if let sz = body["size"] as? Double { catSize = CGFloat(sz) }
            updateClickThrough()

        case "dragStart":
            beginScreenDrag()

        case "dragEnd":
            finishScreenDrag()

        case "dialogState":
            let open = (body["open"] as? Bool) ?? false
            isDialogOpen = open
            resizePanelForDialog(open: open)

        case "langChange":
            if let lang = body["lang"] as? String {
                currentLang = lang
            }

        case "contextMenu":
            let x = body["x"] as? CGFloat ?? (body["x"] as? Double).map({ CGFloat($0) }) ?? (panelW / 2)
            let y = body["y"] as? CGFloat ?? (body["y"] as? Double).map({ CGFloat($0) }) ?? (panelH - 60)
            popupContextMenu(webX: x, webY: y)

        case "snapshot":
            if let snap = body["snapshot"] as? [String: Any] {
                if let lang = snap["lang"] as? String { currentLang = lang }
                if let state = snap["state"] as? String { lastRawState = state }
                if let ctx = snap["context"] as? [String: Any] {
                    let inp = (ctx["inputTokens"] as? Int) ?? 0
                    let cache = (ctx["cacheReadTokens"] as? Int) ?? 0
                    lastTotalTokens = inp + cache
                    lastMaxTokens = (ctx["maxTokens"] as? Int) ?? 0
                }
            }

        default:
            break
        }
    }

    // MARK: - Live Antigravity Hook & Transcript Watcher

    private func pollHookStateAndTranscript() {
        guard webReady else { return }
        let fm = FileManager.default

        if let attrs = try? fm.attributesOfItem(atPath: stateFileURL.path),
           let modDate = attrs[.modificationDate] as? Date,
           modDate != lastStateModTime {
            lastStateModTime = modDate
            if let data = try? Data(contentsOf: stateFileURL),
               let st = try? JSONDecoder().decode(NekoHookState.self, from: data) {
                lastActiveHookEvent = st.hookEventName ?? "Stop"
                lastActivityTimestamp = Date().timeIntervalSince1970
                if let tp = st.transcriptPath, !tp.isEmpty {
                    lastTranscriptPath = tp
                }
                pushHookPayloadToJS(st)
            }
        }

        if let tp = lastTranscriptPath,
           let attrs = try? fm.attributesOfItem(atPath: tp),
           let modDate = attrs[.modificationDate] as? Date,
           let size = attrs[.size] as? UInt64 {
            if modDate != lastTranscriptModTime || size != lastTranscriptSize {
                lastTranscriptModTime = modDate
                lastTranscriptSize = size
                lastActivityTimestamp = Date().timeIntervalSince1970
                inspectTranscriptTail(path: tp)
            }
        }

        if (lastActiveHookEvent == "PreInvocation" || lastActiveHookEvent == "PostToolUse" || lastActiveHookEvent == "PostInvocation"),
           lastActivityTimestamp > 0,
           Date().timeIntervalSince1970 - lastActivityTimestamp > 95 {
            lastActiveHookEvent = "Stop"
            evalJS("window.__agyPet?.setState('idle')")
        }
    }

    private func toolCategoryKey(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("read") || lower.contains("view") || lower.contains("list") { return "read" }
        if lower.contains("edit") || lower.contains("write") { return "edit" }
        if lower.contains("command") || lower.contains("shell") { return "command" }
        if lower.contains("search") || lower.contains("grep") || lower.contains("find") { return "search" }
        if lower.contains("browser") { return "browser" }
        if lower.contains("subagent") { return "subagent" }
        if lower.contains("mcp") { return "mcp" }
        return "work"
    }

    private func friendlyModelName(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        let l = raw.lowercased()
        if l.hasPrefix("gemini-4") { return "Gemini 4" }
        if l.hasPrefix("gemini-3") { return "Gemini 3" }
        if l.hasPrefix("gemini-2.5") { return "Gemini 2.5" }
        if l.contains("claude") && l.contains("sonnet") { return "Claude Sonnet" }
        if l.contains("claude") && l.contains("opus") { return "Claude Opus" }
        return raw
    }

    private func inspectTranscriptTail(path: String) {
        guard let fh = FileHandle(forReadingAtPath: path) else { return }
        defer { try? fh.close() }
        let fileSize = fh.seekToEndOfFile()
        let readLen: UInt64 = min(fileSize, 65536)
        fh.seek(toFileOffset: fileSize - readLen)
        let data = fh.readDataToEndOfFile()
        guard let text = String(data: data, encoding: .utf8) else { return }

        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        var latestTokens: (model: String?, inp: Int, cache: Int, out: Int)?
        var latestTool: String?

        for (idx, line) in lines.reversed().enumerated() {
            guard let lineData = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else { continue }
            let type = obj["type"] as? String ?? ""
            if idx == 0, type == "PLANNER_RESPONSE",
               let calls = obj["tool_calls"] as? [[String: Any]],
               let firstName = calls.first?["name"] as? String,
               lastActiveHookEvent != "Stop" {
                latestTool = toolCategoryKey(firstName)
            }
            if latestTokens == nil, type == "PLANNER_RESPONSE",
               let inp = obj["input_tokens"] as? Int {
                let cache = (obj["cache_read_tokens"] as? Int) ?? 0
                let out = (obj["output_tokens"] as? Int) ?? 0
                let model = obj["model"] as? String
                latestTokens = (model, inp, cache, out)
            }
            if latestTokens != nil && idx > 0 { break }
        }

        if let t = latestTokens {
            var patch: [String: Any] = [
                "inputTokens": t.inp,
                "cacheReadTokens": t.cache,
                "outputTokens": t.out,
            ]
            if let m = friendlyModelName(t.model) { patch["model"] = m }
            if let json = toJSONString(patch) {
                evalJS("window.__agyPet?.updateContextUsage(\(json))")
            }
        }

        if let tool = latestTool {
            if let json = toJSONString(["toolName": tool]) {
                evalJS("window.__agyPet?.setState('tool_use', \(json))")
            }
        }
    }

    private func pushHookPayloadToJS(_ st: NekoHookState) {
        var payload: [String: Any] = [:]
        if let ev = st.hookEventName { payload["hookEventName"] = ev }
        if let cid = st.conversationId { payload["conversationId"] = cid }
        if let title = st.title, !title.isEmpty { payload["title"] = title }
        if let m = friendlyModelName(st.model) { payload["model"] = m }
        if let tn = st.toolName, !tn.isEmpty { payload["toolName"] = toolCategoryKey(tn) }
        if let inp = st.inputTokens { payload["inputTokens"] = inp }
        if let cache = st.cacheReadTokens { payload["cacheReadTokens"] = cache }
        if let out = st.outputTokens { payload["outputTokens"] = out }
        if let err = st.error, !err.isEmpty { payload["error"] = err }
        if let reason = st.terminationReason, !reason.isEmpty { payload["terminationReason"] = reason }

        if let json = toJSONString(payload) {
            evalJS("window.__agyPet?.applyHookEvent(\(json))")
        }
    }

    private func toJSONString(_ obj: Any) -> String? {
        guard let data = try? JSONSerialization.data(withJSONObject: obj),
              let str = String(data: data, encoding: .utf8) else { return nil }
        return str
    }

    private func evalJS(_ js: String) {
        webView?.evaluateJavaScript(js, completionHandler: nil)
    }
}

// MARK: - Entrypoint

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
