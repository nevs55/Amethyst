import Cocoa
import CryptoKit
import Silica
import SwiftyJSON

indirect enum DesktopRegion {
    case slot(UUID)
    case split(vertical: Bool, ratio: CGFloat, first: DesktopRegion, second: DesktopRegion)

    func slots(in bounds: CGRect) -> [(UUID, CGRect)] {
        switch self {
        case .slot(let id): return [(id, bounds)]
        case let .split(vertical, ratio, first, second):
            let parts = bounds.divided(atDistance: (vertical ? bounds.width : bounds.height) * ratio,
                                       from: vertical ? .minXEdge : .minYEdge)
            return first.slots(in: parts.slice) + second.slots(in: parts.remainder)
        }
    }

    func splitting(_ id: UUID, vertical: Bool) -> DesktopRegion {
        switch self {
        case .slot(let key):
            return key == id ? .split(vertical: vertical, ratio: 0.5, first: self, second: .slot(UUID())) : self
        case let .split(axis, ratio, first, second):
            return .split(vertical: axis, ratio: ratio, first: first.splitting(id, vertical: vertical), second: second.splitting(id, vertical: vertical))
        }
    }

    func resizingParent(of id: UUID, ratio: CGFloat) -> DesktopRegion {
        switch self {
        case .slot: return self
        case let .split(axis, oldRatio, first, second):
            let immediate = [first, second].contains { if case .slot(let key) = $0 { return key == id }; return false }
            return .split(vertical: axis, ratio: immediate ? min(0.9, max(0.1, ratio)) : oldRatio,
                          first: first.resizingParent(of: id, ratio: ratio), second: second.resizingParent(of: id, ratio: ratio))
        }
    }
}

final class LayoutCanvas: NSView {
    var region = DesktopRegion.slot(UUID()) { didSet { needsDisplay = true } }
    var selected: UUID? { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
        for (id, frame) in region.slots(in: bounds.insetBy(dx: 6, dy: 6)) {
            (id == selected ? NSColor.controlAccentColor : NSColor.secondaryLabelColor).setFill()
            NSBezierPath(roundedRect: frame.insetBy(dx: 3, dy: 3), xRadius: 6, yRadius: 6).fill()
        }
    }
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        selected = region.slots(in: bounds.insetBy(dx: 6, dy: 6)).first { $0.1.contains(point) }?.0
    }
}

final class DesktopLayoutEditor: NSWindowController {
    let canvas = LayoutCanvas(frame: NSRect(x: 20, y: 85, width: 600, height: 330))
    private let name = NSTextField(frame: NSRect(x: 20, y: 445, width: 600, height: 24))
    private var history: [DesktopRegion] = []
    var save: ((SavedDesktop) throws -> Void)?

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 490),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init(window: window)
        window.title = "Create Desktop Layout"
        window.center()
        name.placeholderString = "Layout name"
        window.contentView?.addSubview(name)
        window.contentView?.addSubview(canvas)
        canvas.selected = canvas.region.slots(in: canvas.bounds).first?.0
        let hint = NSTextField(labelWithString: "Select a region, split it, then adjust its divider.")
        hint.frame = NSRect(x: 20, y: 418, width: 600, height: 20)
        window.contentView?.addSubview(hint)
        button("Split Columns", originX: 20, action: #selector(splitColumns))
        button("Split Rows", originX: 165, action: #selector(splitRows))
        button("Undo", originX: 310, action: #selector(undoSplit))
        button("Save Layout", originX: 485, action: #selector(saveLayout))
        let slider = NSSlider(value: 50, minValue: 10, maxValue: 90, target: self, action: #selector(resize(_:)))
        slider.frame = NSRect(x: 20, y: 25, width: 600, height: 24)
        slider.toolTip = "Divider position for the selected region"
        slider.isContinuous = false
        window.contentView?.addSubview(slider)
    }
    required init?(coder: NSCoder) { fatalError("Use init()") }
    private func button(_ title: String, originX: CGFloat, action: Selector) {
        let button = NSButton(title: title, target: self, action: action)
        button.frame = NSRect(x: originX, y: 55, width: 135, height: 28)
        window?.contentView?.addSubview(button)
    }
    private func split(vertical: Bool) {
        guard let id = canvas.selected else { return }
        history.append(canvas.region)
        canvas.region = canvas.region.splitting(id, vertical: vertical)
    }
    @objc private func splitColumns() { split(vertical: true) }
    @objc private func splitRows() { split(vertical: false) }
    @objc private func undoSplit() {
        guard let previous = history.popLast() else { return }
        canvas.region = previous
        canvas.selected = previous.slots(in: canvas.bounds).first?.0
    }
    @objc private func resize(_ slider: NSSlider) {
        guard let id = canvas.selected else { return }
        history.append(canvas.region)
        canvas.region = canvas.region.resizingParent(of: id, ratio: CGFloat(slider.doubleValue / 100))
    }
    @objc private func saveLayout() {
        let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
        guard let template = SavedDesktop(name: name.stringValue, frames: canvas.region.slots(in: unit).map { $0.1 }, in: unit) else {
            name.becomeFirstResponder()
            return
        }
        do { try save?(template); close() } catch { NSApp.presentError(error) }
    }
}

struct PreviewRelease: Decodable {
    struct Asset: Decodable {
        enum CodingKeys: String, CodingKey {
            case name, digest
            case downloadURL = "browser_download_url"
        }
        let name: String
        let downloadURL: URL
        let digest: String?
    }
    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case draft, assets
    }
    let tagName: String
    let draft: Bool
    let assets: [Asset]
    var build: Int? {
        assets.compactMap { asset -> Int? in
            guard asset.name.hasPrefix("Amethyst-preview-"), asset.name.hasSuffix(".dmg") else { return nil }
            return Int(asset.name.dropFirst("Amethyst-preview-".count).dropLast(4))
        }.max()
    }
    static func newest(in releases: [PreviewRelease]) -> PreviewRelease? {
        releases.filter { !$0.draft && $0.tagName.hasPrefix("per-display-preview.") && $0.build != nil }
            .max { ($0.build ?? 0) < ($1.build ?? 0) }
    }
}

final class PersonalPreviewUpdater {
    private var busy = false
    func check() {
        guard !busy else { return }
        busy = true
        let url = URL(string: "https://api.github.com/repos/nevs55/Amethyst/releases?per_page=100")!
        URLSession.shared.dataTask(with: url) { data, response, error in
            DispatchQueue.main.async {
                self.busy = false
                do {
                    if let error { throw error }
                    guard (response as? HTTPURLResponse)?.statusCode == 200, let data,
                          let release = PreviewRelease.newest(in: try JSONDecoder().decode([PreviewRelease].self, from: data)) else {
                        throw CocoaError(.fileReadUnknown)
                    }
                    self.present(release)
                } catch { NSApp.presentError(error) }
            }
        }.resume()
    }
    private func present(_ release: PreviewRelease) {
        let installed = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0") ?? 0
        let alert = NSAlert()
        guard let build = release.build, build > installed else {
            alert.messageText = "Amethyst is up to date"
            alert.informativeText = "Installed build \(installed)."
            alert.runModal()
            return
        }
        alert.messageText = "Amethyst build \(build) is available"
        alert.informativeText = "Installed build \(installed). Download and run the Personal installer in Terminal using your Apple Development certificate. Xcode is required."
        alert.addButton(withTitle: "Download and Install")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        guard let asset = release.assets.first(where: { $0.name == "Build-Amethyst-Personal.command" }),
              asset.downloadURL.host == "github.com",
              asset.downloadURL.path.hasPrefix("/nevs55/Amethyst/releases/download/"),
              let digest = asset.digest, digest.hasPrefix("sha256:") else {
            NSWorkspace.shared.open(URL(string: "https://github.com/nevs55/Amethyst/releases/tag/\(release.tagName)")!)
            return
        }
        busy = true
        URLSession.shared.dataTask(with: asset.downloadURL) { data, response, error in
            DispatchQueue.main.async {
                self.busy = false
                do {
                    if let error { throw error }
                    guard (response as? HTTPURLResponse)?.statusCode == 200, let data,
                          "sha256:" + SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == digest else {
                        throw CocoaError(.fileReadCorruptFile)
                    }
                    let folder = try FileManager.default.url(for: .downloadsDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                        .appendingPathComponent("Amethyst-Update-\(UUID().uuidString)", isDirectory: true)
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    let script = folder.appendingPathComponent("Build-Amethyst-Personal.command")
                    try data.write(to: script, options: .atomic)
                    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
                    let terminal = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
                    NSWorkspace.shared.open([script], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration()) { _, error in
                        if let error { DispatchQueue.main.async { NSApp.presentError(error) } }
                    }
                } catch { NSApp.presentError(error) }
            }
        }.resume()
    }
}

private struct LayoutPreviewScreen: ScreenType {
    static var availableScreens: [Self] { [] }
    static var screensHaveSeparateSpaces: Bool { true }
    static func screenDescriptions() -> [SwiftyJSON.JSON]? { nil }
    func adjustedFrame(disableWindowMargins: Bool) -> CGRect { frame() }
    func frameIncludingDockAndMenu() -> CGRect { frame() }
    func frameWithoutDockOrMenu() -> CGRect { frame() }
    func frame() -> CGRect { CGRect(x: 0, y: 0, width: 600, height: 400) }
    func screenID() -> String? { "layout-preview" }
    func focusScreen() {}
}

private final class LayoutPreviewWindow: WindowType {
    typealias Screen = LayoutPreviewScreen
    typealias WindowID = UUID
    private let key = UUID()
    init() {}
    init?(element: SIAccessibilityElement?) { return nil }
    static func currentlyFocused() -> LayoutPreviewWindow? { nil }
    func id() -> UUID { key }
    func cgID() -> CGWindowID { 0 }
    func frame() -> CGRect { .zero }
    func screen() -> Screen? { Screen() }
    func setFrame(_ frame: CGRect, withThreshold threshold: CGSize) {}
    func isFocused() -> Bool { false }
    func pid() -> pid_t { 0 }
    func title() -> String? { nil }
    func shouldBeManaged() -> Bool { true }
    func shouldFloat() -> Bool { false }
    func isActive() -> Bool { true }
    func focus() -> Bool { false }
    func minimize() -> Bool { false }
    func moveScaled(to screen: Screen) {}
    func isOnScreen() -> Bool { true }
    func move(toSpace space: UInt) {}
    func move(toSpaceAtIndex space: UInt) {}
    func move(toSpace space: CGSSpaceID) {}
    static func == (lhs: LayoutPreviewWindow, rhs: LayoutPreviewWindow) -> Bool { lhs.key == rhs.key }
}

enum LayoutPreview {
    static func image(for key: String) -> NSImage? {
        if case .custom = LayoutType<LayoutPreviewWindow>.from(key: key) { return nil }
        guard let layout = LayoutType<LayoutPreviewWindow>.layoutForKey(key) else { return nil }
        let count = (layout as? SavedDesktopLayout<LayoutPreviewWindow>)?.template.slots.count ?? 4
        let windows = (0..<count).map { _ in LayoutPreviewWindow() }
        if let stateful = layout as? StatefulLayout<LayoutPreviewWindow> {
            windows.forEach { stateful.updateWithChange(.add(window: $0)) }
        }
        let set = WindowSet<LayoutPreviewWindow>(windows: windows.map { LayoutWindow(id: $0.id(), frame: .zero, isFocused: false) },
                                                isWindowWithIDActive: { _ in true }, isWindowWithIDFloating: { _ in false }, windowForID: { _ in nil })
        let frames = layout.frameAssignments(set, on: LayoutPreviewScreen())?.map { $0.frameAssignment.frame } ?? []
        let image = NSImage(size: NSSize(width: 42, height: 28), flipped: false) { bounds in
            NSColor.labelColor.setStroke()
            NSBezierPath(rect: bounds.insetBy(dx: 0.5, dy: 0.5)).stroke()
            NSColor.labelColor.setFill()
            for frame in frames {
                let tile = CGRect(x: frame.minX * 0.07, y: 28 - frame.maxY * 0.07, width: frame.width * 0.07, height: frame.height * 0.07)
                NSBezierPath(rect: tile.insetBy(dx: 1.2, dy: 1.2)).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}

final class WindowAccessDashboard: NSWindowController {
    private let report = NSTextView(frame: .zero)
    private let queue = OperationQueue()
    private var generation = UUID()
    var trackedCount: ((pid_t) -> Int)?
    var retry: (() -> Void)?

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 450),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        super.init(window: window)
        window.title = "Window-Control Status"
        window.center()
        queue.maxConcurrentOperationCount = 3
        let scroll = NSScrollView(frame: NSRect(x: 15, y: 65, width: 590, height: 370))
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        report.isEditable = false
        report.isSelectable = true
        report.font = NSFont.systemFont(ofSize: 13)
        report.autoresizingMask = [.width]
        scroll.documentView = report
        report.frame = scroll.bounds
        window.contentView?.addSubview(scroll)
        for (title, originX, action) in [("Refresh", CGFloat(15), #selector(refresh)),
                                   ("Retry Access", CGFloat(155), #selector(retryAccess)),
                                   ("Permission Settings", CGFloat(345), #selector(settings))] {
            let button = NSButton(title: title, target: self, action: action)
            button.frame = NSRect(x: originX, y: 20, width: originX == 15 ? 130 : 190, height: 30)
            window.contentView?.addSubview(button)
        }
    }
    required init?(coder: NSCoder) { fatalError("Use init()") }
    @objc func refresh() {
        queue.cancelAllOperations()
        generation = UUID()
        let token = generation
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            .sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
        var rows = apps.map { "\($0.localizedName ?? "App") — checking…" }
        let trusted = AXIsProcessTrusted() ? "granted" : "not granted"
        let header = "Process-wide permission is \(trusted). Individual apps may grant access separately.\n\n"
        report.string = header + rows.joined(separator: "\n\n")
        for (index, app) in apps.enumerated() {
            let pid = app.processIdentifier
            let name = app.localizedName ?? "App"
            let tracked = trackedCount?(pid) ?? 0
            queue.addOperation { [weak self] in
                let element = AXUIElementCreateApplication(pid)
                AXUIElementSetMessagingTimeout(element, 0.5)
                var count = 0
                let result = AXUIElementGetAttributeValueCount(element, kAXWindowsAttribute as CFString, &count)
                let status: String
                switch result {
                case .success: status = "window list readable, \(count) windows"
                case .apiDisabled: status = "access denied by macOS (AX \(result.rawValue))"
                default: status = "window list unavailable (AX \(result.rawValue))"
                }
                DispatchQueue.main.async {
                    guard let self, self.generation == token else { return }
                    rows[index] = "\(name) — \(status), \(tracked) tracked"
                    self.report.string = header + rows.joined(separator: "\n\n")
                }
            }
        }
    }
    @objc private func retryAccess() { retry?(); refresh() }
    @objc private func settings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security")!)
    }
}
