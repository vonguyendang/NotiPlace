import ApplicationServices
import Cocoa
import OSLog
import ServiceManagement

enum NotificationPosition: String, CaseIterable {
  case topLeft, topMiddle, topRight
  case middleLeft, deadCenter, middleRight
  case bottomLeft, bottomMiddle, bottomRight

  var displayName: String {
    switch self {
    case .topLeft: "Top Left"
    case .topMiddle: "Top Middle"
    case .topRight: "Top Right"
    case .middleLeft: "Middle Left"
    case .deadCenter: "Middle"
    case .middleRight: "Middle Right"
    case .bottomLeft: "Bottom Left"
    case .bottomMiddle: "Bottom Middle"
    case .bottomRight: "Bottom Right"
    }
  }
}

private enum AppConstants {
  static let notificationCenterBundleID = "com.apple.notificationcenterui"
  static let childrenChangedNotification = "AXChildrenChanged"
  static let orderedChildrenAttribute = "AXOrderedChildren"
  static let widgetEditorButtonIdentifier = "widget-editor-button"
  static let widgetIdentifierPrefix = "widget-local:"
  static let maxAccessibilityNodesPerWindow = 10_000
  static let dockPadding: CGFloat = 30
  static let bannerRightPadding: CGFloat = 16
  static let bannerSubroles: Set<String> = [
    "AXNotificationCenterBanner", "AXNotificationCenterAlert",
    "AXNotificationCenterNotification", "AXNotificationCenterBannerWindow",
  ]
  static let subsystem = "com.vonguyendang.NotiPlace"
}

enum PaddingPreset: String, CaseIterable {
  case compact, normal, wide
  var dockPadding: CGFloat {
    switch self {
    case .compact: return 10
    case .normal: return 30
    case .wide: return 56
    }
  }
  func title(vi: Bool) -> String {
    switch self {
    case .compact: return vi ? "Gọn (10px)" : "Compact (10px)"
    case .normal: return vi ? "Mặc định (30px)" : "Default (30px)"
    case .wide: return vi ? "Rộng (56px)" : "Wide (56px)"
    }
  }
}

private enum DefaultsKey {
  static let menuBarIconHidden = "isMenuBarIconHidden"
  static let notificationPosition = "notificationPosition"
  static let debugLoggingEnabled = "debugLoggingEnabled"
}

private enum LogLevel: String {
  case info = "INFO"
  case debug = "DEBUG"
  case error = "ERROR"
}

extension AXUIElement {
  fileprivate func attribute<T>(_ name: String, as _: T.Type = T.self) -> T? {
    var value: AnyObject?
    guard AXUIElementCopyAttributeValue(self, name as CFString, &value) == .success else {
      return nil
    }
    return value as? T
  }

  fileprivate func point(for attributeName: String) -> CGPoint? {
    guard
      let value = attribute(attributeName, as: AXValue.self),
      AXValueGetType(value) == .cgPoint
    else {
      return nil
    }
    var point = CGPoint.zero
    AXValueGetValue(value, .cgPoint, &point)
    return point
  }

  fileprivate func size(for attributeName: String) -> CGSize? {
    guard
      let value = attribute(attributeName, as: AXValue.self),
      AXValueGetType(value) == .cgSize
    else {
      return nil
    }
    var size = CGSize.zero
    AXValueGetValue(value, .cgSize, &size)
    return size
  }

  fileprivate func frame() -> CGRect? {
    guard let origin = point(for: kAXPositionAttribute), let size = size(for: kAXSizeAttribute)
    else {
      return nil
    }
    return CGRect(origin: origin, size: size)
  }

  fileprivate func isSettable(_ attribute: String) -> Bool {
    var settable: DarwinBoolean = false
    let result = AXUIElementIsAttributeSettable(self, attribute as CFString, &settable)
    return result == .success && settable.boolValue
  }

  fileprivate func setPosition(_ point: CGPoint) -> AXError {
    var point = point
    guard let value = AXValueCreate(.cgPoint, &point) else { return .failure }
    return AXUIElementSetAttributeValue(self, kAXPositionAttribute as CFString, value)
  }

  fileprivate func children() -> [AXUIElement] {
    let direct = attribute(kAXChildrenAttribute, as: [AXUIElement].self) ?? []
    let ordered = attribute(AppConstants.orderedChildrenAttribute, as: [AXUIElement].self) ?? []
    var seen = Set<AXUIElement>()
    return (direct + ordered).filter { seen.insert($0).inserted }
  }
}

private enum NotificationCenterWindowKind {
  case panel
  case desktopWidget
  case banner(AXUIElement)
  case other
  case indeterminate
}

private struct WindowPlacementState {
  let originalOrigin: CGPoint
  let baselineWindowFrame: CGRect
  let baselineBannerFrame: CGRect
}

extension AXError {
  fileprivate var name: String {
    switch self {
    case .success: "success"
    case .failure: "failure"
    case .illegalArgument: "illegalArgument"
    case .invalidUIElement: "invalidUIElement"
    case .invalidUIElementObserver: "invalidUIElementObserver"
    case .cannotComplete: "cannotComplete"
    case .attributeUnsupported: "attributeUnsupported"
    case .actionUnsupported: "actionUnsupported"
    case .notificationUnsupported: "notificationUnsupported"
    case .notImplemented: "notImplemented"
    case .notificationAlreadyRegistered: "notificationAlreadyRegistered"
    case .notificationNotRegistered: "notificationNotRegistered"
    case .apiDisabled: "apiDisabled"
    case .noValue: "noValue"
    case .parameterizedAttributeUnsupported: "parameterizedAttributeUnsupported"
    case .notEnoughPrecision: "notEnoughPrecision"
    @unknown default: "unknown(\(rawValue))"
    }
  }
}

extension Logger {
  fileprivate static let app = Logger(subsystem: AppConstants.subsystem, category: "app")
}

private func axObserverCallback(
  _: AXObserver, _ element: AXUIElement, _ notification: CFString,
  _ refcon: UnsafeMutableRawPointer?
) {
  guard let refcon else { return }
  let appDelegate = Unmanaged<AppDelegate>.fromOpaque(refcon).takeUnretainedValue()
  appDelegate.handleAXNotification(notification as String, element: element)
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
  private var axObserver: AXObserver?
  private var statusItem: NSStatusItem?
  private var observedWindows = Set<AXUIElement>()
  private var placementByWindow = [AXUIElement: WindowPlacementState]()

  private let logger = Logger.app
  private let logFileURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Logs/NotiPlace.log")
  private var isVietnamese: Bool {
    if let saved = UserDefaults.standard.string(forKey: "appLanguage") {
      return saved == "vi"
    }
    return Locale.preferredLanguages.first?.hasPrefix("vi") ?? false
  }

  private var currentPadding: PaddingPreset {
    get {
      PaddingPreset(rawValue: UserDefaults.standard.string(forKey: "paddingPreset") ?? "") ?? .normal
    }
    set {
      UserDefaults.standard.set(newValue.rawValue, forKey: "paddingPreset")
      statusItem?.menu = buildMenu()
    }
  }

  private var isIconHidden = UserDefaults.standard.bool(forKey: DefaultsKey.menuBarIconHidden)
  private var isDebugLoggingEnabled: Bool {
    UserDefaults.standard.bool(forKey: DefaultsKey.debugLoggingEnabled)
  }

  private var currentPosition: NotificationPosition = {
    UserDefaults.standard.string(forKey: DefaultsKey.notificationPosition)
      .flatMap(NotificationPosition.init(rawValue:)) ?? .topMiddle
  }()

  func launch() {
    prepareLogFile()
    info("Launch started")
    guard requestAccessibilityIfNeeded() else {
      NSApp.terminate(nil)
      return
    }
    setupAXObserver()
    if !isIconHidden { setupStatusItem() }
    moveAll()
  }

  func applicationWillBecomeActive(_: Notification) {
    guard isIconHidden else { return }
    isIconHidden = false
    UserDefaults.standard.set(false, forKey: DefaultsKey.menuBarIconHidden)
    setupStatusItem()
  }

  private func requestAccessibilityIfNeeded() -> Bool {
    if AXIsProcessTrusted() { return true }
    let alert = NSAlert()
    alert.messageText =
      isVietnamese ? "Cần cấp quyền Accessibility" : "Accessibility Permission Required"
    alert.informativeText =
      isVietnamese
      ? "NotiPlace cần quyền Accessibility để di chuyển thông báo.\n\nLưu ý: Nếu bạn vừa cập nhật app và thấy công tắc NotiPlace vẫn đang Bật, hãy chọn NotiPlace → bấm dấu (-) ở góc dưới để xóa, rồi mở lại app và bật lại."
      : "NotiPlace needs Accessibility permission to reposition notifications.\n\nNote: If you just updated the app and NotiPlace is already toggled ON, select NotiPlace → click (-) to remove it, then relaunch and enable it again."
    alert.addButton(withTitle: isVietnamese ? "Mở Cài đặt" : "Open Settings")
    alert.runModal()
    let options =
      [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
    return AXIsProcessTrustedWithOptions(options)
  }

  private var notificationCenterApp: NSRunningApplication? {
    NSWorkspace.shared.runningApplications.first {
      $0.bundleIdentifier == AppConstants.notificationCenterBundleID
    }
  }

  private var notificationCenterElement: AXUIElement? {
    notificationCenterApp.map { AXUIElementCreateApplication($0.processIdentifier) }
  }

  private func setupAXObserver() {
    guard let app = notificationCenterApp, let appElement = notificationCenterElement else {
      info("Notification Center not running")
      return
    }

    var obs: AXObserver?
    guard AXObserverCreate(app.processIdentifier, axObserverCallback, &obs) == .success, let obs
    else {
      error("Failed to create AXObserver")
      return
    }

    axObserver = obs
    CFRunLoopAddSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(obs), .defaultMode)

    register(
      kAXWindowCreatedNotification as String, for: appElement, label: "Notification Center app")
    register(
      AppConstants.childrenChangedNotification, for: appElement, label: "Notification Center app")
    refreshWindowObservers()
    info("AXObserver ready for Notification Center pid=\(app.processIdentifier)")
  }

  private var notificationCenterWindows: [AXUIElement] {
    notificationCenterElement?.attribute(kAXWindowsAttribute, as: [AXUIElement].self) ?? []
  }

  private func register(_ notification: String, for element: AXUIElement, label: String) {
    guard let axObserver else { return }
    let result = AXObserverAddNotification(
      axObserver, element, notification as CFString, Unmanaged.passUnretained(self).toOpaque())

    switch result {
    case .success, .notificationAlreadyRegistered:
      debug("Registered \(notification) for \(label)")
    case .notificationUnsupported:
      debug("Notification unsupported \(notification) for \(label)")
    default:
      error("Failed to register \(notification) for \(label) result=\(result.name)")
    }
  }

  private func refreshWindowObservers() {
    let currentWindows = Set(notificationCenterWindows)
    observedWindows.formIntersection(currentWindows)
    placementByWindow = placementByWindow.filter { currentWindows.contains($0.key) }

    for window in currentWindows {
      guard observedWindows.insert(window).inserted else { continue }
      register(
        AppConstants.childrenChangedNotification, for: window, label: "Notification Center window")
      register(kAXCreatedNotification as String, for: window, label: "Notification Center window")
      register(
        kAXUIElementDestroyedNotification as String, for: window,
        label: "Notification Center window")
    }
  }

  fileprivate func handleAXNotification(_ notification: String, element: AXUIElement) {
    debug("Observed \(notification) on \(summary(for: element))")
    refreshWindowObservers()
    moveAll()
  }

  private func classify(_ root: AXUIElement) -> NotificationCenterWindowKind {
    var pending = [root]
    var visited = Set<AXUIElement>()
    var containsDesktopWidget = false
    var banner: AXUIElement?

    while let element = pending.popLast() {
      guard visited.insert(element).inserted else { continue }
      guard visited.count <= AppConstants.maxAccessibilityNodesPerWindow else {
        return .indeterminate
      }

      if let identifier = element.attribute(kAXIdentifierAttribute, as: String.self) {
        if identifier == AppConstants.widgetEditorButtonIdentifier {
          return .panel
        }
        if identifier.hasPrefix(AppConstants.widgetIdentifierPrefix) {
          containsDesktopWidget = true
        }
      }

      if banner == nil,
        let subrole = element.attribute(kAXSubroleAttribute, as: String.self),
        AppConstants.bannerSubroles.contains(subrole)
      {
        banner = element
      }

      pending.append(contentsOf: element.children().reversed())
    }

    if containsDesktopWidget { return .desktopWidget }
    if let banner { return .banner(banner) }
    return .other
  }

  private func summary(for element: AXUIElement) -> String {
    let role = element.attribute(kAXRoleAttribute, as: String.self) ?? "?"
    let subrole = element.attribute(kAXSubroleAttribute, as: String.self) ?? "?"
    let title = element.attribute(kAXTitleAttribute, as: String.self) ?? ""
    return "role=\(role) subrole=\(subrole) title=\(title)"
  }

  private func move(_ window: AXUIElement) {
    let banner: AXUIElement
    switch classify(window) {
    case .panel:
      restoreWindowIfNeeded(window, reason: "Notification Center panel opened")
      debug("Skipping Notification Center panel state")
      return
    case .desktopWidget:
      debug("Skipping desktop widget window")
      return
    case .banner(let element):
      banner = element
    case .other:
      restoreWindowIfNeeded(window, reason: "No banner visible")
      debug("Skipping window without banner")
      return
    case .indeterminate:
      error(
        "Skipping window after visiting more than \(AppConstants.maxAccessibilityNodesPerWindow) accessibility nodes"
      )
      return
    }

    guard
      let bannerFrame = banner.frame(),
      let windowFrame = window.frame()
    else {
      restoreWindowIfNeeded(window, reason: "No banner visible")
      debug("Skipping window without banner")
      return
    }

    guard window.isSettable(kAXPositionAttribute) else {
      debug("Notification Center window position not settable")
      return
    }

    let existingPlacement = placementByWindow[window]
    let placement =
      existingPlacement
      ?? WindowPlacementState(
        originalOrigin: windowFrame.origin,
        baselineWindowFrame: windowFrame,
        baselineBannerFrame: bannerFrame
      )

    if existingPlacement == nil {
      debug(
        "Captured baseline window=\(NSStringFromRect(windowFrame)) banner=\(NSStringFromRect(bannerFrame))"
      )
    }

    guard
      let target = targetOrigin(
        for: placement.baselineWindowFrame,
        bannerFrame: placement.baselineBannerFrame
      )
    else {
      debug("Skipping window without containing screen for banner")
      return
    }

    let result = window.setPosition(target)
    let updatedFrame = window.frame()
    if result == .success {
      placementByWindow[window] = placement
    }
    debug(
      "Set window position result=\(result.name) target=\(NSStringFromPoint(target)) after=\(updatedFrame.map(NSStringFromRect) ?? "nil")"
    )
  }

  private func moveAll() {
    notificationCenterWindows.forEach(move)
  }

  private func restoreWindowIfNeeded(_ window: AXUIElement, reason: String) {
    guard let placement = placementByWindow[window] else { return }
    let result = window.setPosition(placement.originalOrigin)
    let updatedFrame = window.frame()
    debug(
      "Restored window position reason=\(reason) result=\(result.name) target=\(NSStringFromPoint(placement.originalOrigin)) after=\(updatedFrame.map(NSStringFromRect) ?? "nil")"
    )
    if result == .success {
      placementByWindow.removeValue(forKey: window)
    }
  }

  private func containingScreen(for windowFrame: CGRect) -> NSScreen? {
    let globalTopY = NSScreen.screens.map(\.frame.maxY).max() ?? 0
    let appKitPoint = CGPoint(
      x: windowFrame.midX,
      y: globalTopY - (windowFrame.minY + windowFrame.height / 2)
    )
    return NSScreen.screens.first { $0.frame.contains(appKitPoint) }
  }

  private func targetOrigin(for windowFrame: CGRect, bannerFrame: CGRect) -> CGPoint? {
    guard let screen = containingScreen(for: windowFrame) else { return nil }
    let screenFrame = screen.frame
    let visibleFrame = screen.visibleFrame

    let localBannerX = max(
      0, windowFrame.width - bannerFrame.width - AppConstants.bannerRightPadding)
    let rightPadding = max(0, windowFrame.width - (localBannerX + bannerFrame.width))

    let x: CGFloat
    switch currentPosition {
    case .topLeft, .middleLeft, .bottomLeft:
      x = rightPadding - localBannerX
    case .topMiddle, .deadCenter, .bottomMiddle:
      x = screenFrame.minX + (screenFrame.width - bannerFrame.width) / 2 - localBannerX
    case .topRight, .middleRight, .bottomRight:
      x = 0
    }

    let bannerLocalY = max(0, bannerFrame.minY - windowFrame.minY)
    let bottomDockHeight = max(0, visibleFrame.minY - screenFrame.minY)
    let bottomMargin = bottomDockHeight + currentPadding.dockPadding
    let y: CGFloat
    switch currentPosition {
    case .topLeft, .topMiddle, .topRight:
      y = 0
    case .middleLeft, .deadCenter, .middleRight:
      y = (screenFrame.height - bannerFrame.height) / 2 - bannerLocalY
    case .bottomLeft, .bottomMiddle, .bottomRight:
      y = screenFrame.height - bottomMargin - bannerLocalY - bannerFrame.height
    }

    debug(
      "targetOrigin position=\(currentPosition.rawValue) window=\(NSStringFromRect(windowFrame)) banner=\(NSStringFromRect(bannerFrame)) screen=\(NSStringFromRect(screenFrame)) visible=\(NSStringFromRect(visibleFrame)) localBannerX=\(localBannerX) rightPadding=\(rightPadding) target=\(NSStringFromPoint(CGPoint(x: x, y: y)))"
    )

    return CGPoint(x: x, y: y)
  }

  private func setupStatusItem() {
    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    if let btn = statusItem?.button,
       let icon = NSImage(
         systemSymbolName: "bell.and.waves.left.and.right.fill",
         accessibilityDescription: "NotiPlace")
    {
      icon.isTemplate = true
      icon.size = NSSize(width: 18, height: 18)
      btn.image = icon
      btn.imagePosition = .imageOnly
      btn.imageScaling = .scaleProportionallyDown
    }
    statusItem?.menu = buildMenu()
  }

  private func symbolName(for position: NotificationPosition) -> String {
    switch position {
    case .topLeft: return "arrow.up.left"
    case .topMiddle: return "arrow.up"
    case .topRight: return "arrow.up.right"
    case .middleLeft: return "arrow.left"
    case .deadCenter: return "circle"
    case .middleRight: return "arrow.right"
    case .bottomLeft: return "arrow.down.left"
    case .bottomMiddle: return "arrow.down"
    case .bottomRight: return "arrow.down.right"
    }
  }

  private func buildMenu() -> NSMenu {
    let menu = NSMenu()
    for (index, pos) in NotificationPosition.allCases.enumerated() {
      let item = NSMenuItem(
        title: pos.displayName, action: #selector(selectPosition(_:)),
        keyEquivalent: "\(index + 1)")
      item.representedObject = pos
      item.state = pos == currentPosition ? .on : .off
      item.image = NSImage(systemSymbolName: symbolName(for: pos), accessibilityDescription: nil)
      menu.addItem(item)
    }
    menu.addItem(.separator())
    let testItem = NSMenuItem(
      title: isVietnamese ? "Gửi thông báo thử" : "Test Notification",
      action: #selector(sendTestNotification), keyEquivalent: "t")
    testItem.image = NSImage(systemSymbolName: "bell.badge", accessibilityDescription: nil)
    menu.addItem(testItem)
    menu.addItem(.separator())
    let loginItem = NSMenuItem(
      title: isVietnamese ? "Mở cùng macOS" : "Launch at Login",
      action: #selector(toggleLoginItem(_:)), keyEquivalent: "")
    loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    menu.addItem(loginItem)

    let paddingMenuItem = NSMenuItem(
      title: isVietnamese ? "Khoảng cách lề" : "Bottom Margin", action: nil, keyEquivalent: "")
    let paddingSub = NSMenu()
    for preset in PaddingPreset.allCases {
      let pItem = NSMenuItem(
        title: preset.title(vi: isVietnamese), action: #selector(selectPadding(_:)),
        keyEquivalent: "")
      pItem.representedObject = preset
      pItem.state = preset == currentPadding ? .on : .off
      paddingSub.addItem(pItem)
    }
    paddingMenuItem.submenu = paddingSub
    menu.addItem(paddingMenuItem)

    let langItem = NSMenuItem(
      title: isVietnamese ? "Ngôn ngữ: Tiếng Việt" : "Language: English",
      action: #selector(toggleLanguage), keyEquivalent: "")
    menu.addItem(langItem)

    menu.addItem(
      NSMenuItem(
        title: isVietnamese ? "Ẩn biểu tượng Menu Bar" : "Hide Menu Bar Icon",
        action: #selector(hideIcon), keyEquivalent: ""))
    menu.addItem(.separator())

    let donate = NSMenuItem(title: "Donate", action: nil, keyEquivalent: "")
    let dm = NSMenu()
    dm.addItem(
      NSMenuItem(title: "Ko-fi", action: #selector(openDonationLink(_:)), keyEquivalent: ""))
    dm.addItem(
      NSMenuItem(
        title: "Buy Me a Coffee", action: #selector(openDonationLink(_:)), keyEquivalent: ""))
    donate.submenu = dm
    menu.addItem(donate)

    let version =
      Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    let versionItem = NSMenuItem(title: "Version \(version)", action: nil, keyEquivalent: "")
    versionItem.isEnabled = false
    menu.addItem(versionItem)

    menu.addItem(
      NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdatesMenu), keyEquivalent: ""))
    menu.addItem(NSMenuItem(title: "About", action: #selector(showAbout), keyEquivalent: ""))
    menu.addItem(.separator())
    menu.addItem(
      NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q"))
    return menu
  }

  @objc private func sendTestNotification() {
    let title = "NotiPlace"
    let body = isVietnamese ? "Thông báo thử nghiệm tại vị trí đã chọn." : "Test notification at selected position."
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    task.arguments = ["-e", "display notification \"\(body)\" with title \"\(title)\""]
    try? task.run()
  }

  @objc private func selectPadding(_ sender: NSMenuItem) {
    guard let preset = sender.representedObject as? PaddingPreset else { return }
    currentPadding = preset
  }

  @objc private func toggleLanguage() {
    UserDefaults.standard.set(isVietnamese ? "en" : "vi", forKey: "appLanguage")
    statusItem?.menu = buildMenu()
  }

  @objc private func checkForUpdatesMenu() {
    checkForUpdates(silent: false)
  }

  func checkForUpdates(silent: Bool = false) {
    let url = URL(string: "https://api.github.com/repos/vonguyendang/NotiPlace/releases/latest")!
    var request = URLRequest(url: url)
    request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

    URLSession.shared.dataTask(with: request) { [weak self] data, _, error in
      DispatchQueue.main.async {
        guard let self = self else { return }
        if let error = error {
          if !silent {
            self.showUpdateAlert(title: "Update Check Failed", message: error.localizedDescription)
          }
          return
        }
        guard let data = data,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tagName = json["tag_name"] as? String
        else {
          if !silent {
            self.showUpdateAlert(title: "Update Check Failed", message: "Could not parse release info.")
          }
          return
        }

        let latestVersion = tagName.hasPrefix("v") ? String(tagName.dropFirst()) : tagName
        let currentVersion =
          Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"

        if latestVersion.compare(currentVersion, options: .numeric) == .orderedDescending {
          let assets = json["assets"] as? [[String: Any]] ?? []
          let zipAsset = assets.first { ($0["name"] as? String) == "NotiPlace.app.zip" }
          let downloadURLString =
            (zipAsset?["browser_download_url"] as? String)
            ?? (json["html_url"] as? String)
            ?? "https://github.com/vonguyendang/NotiPlace/releases/latest"

          let alert = NSAlert()
          alert.messageText = "Update Available: v\(latestVersion)"
          alert.informativeText =
            "You are currently running v\(currentVersion). Would you like to download and install the update?"
          alert.addButton(withTitle: "Update & Restart")
          alert.addButton(withTitle: "Later")

          if alert.runModal() == .alertFirstButtonReturn,
             let downloadURL = URL(string: downloadURLString)
          {
            if zipAsset != nil {
              self.downloadAndInstallUpdate(from: downloadURL)
            } else {
              NSWorkspace.shared.open(downloadURL)
            }
          }
        } else if !silent {
          self.showUpdateAlert(
            title: "You're Up to Date",
            message: "NotiPlace v\(currentVersion) is the latest version.")
        }
      }
    }.resume()
  }

  private func downloadAndInstallUpdate(from url: URL) {
    URLSession.shared.downloadTask(with: url) { [weak self] tempURL, _, error in
      guard let self = self else { return }
      if let error = error {
        DispatchQueue.main.async {
          self.showUpdateAlert(title: "Download Failed", message: error.localizedDescription)
        }
        return
      }
      guard let tempURL = tempURL else { return }

      let fm = FileManager.default
      let workDir = fm.temporaryDirectory.appendingPathComponent("NotiPlaceUpdate-\(UUID().uuidString)")
      try? fm.createDirectory(at: workDir, withIntermediateDirectories: true)
      let zipPath = workDir.appendingPathComponent("NotiPlace.app.zip")
      try? fm.moveItem(at: tempURL, to: zipPath)

      let unzip = Process()
      unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
      unzip.arguments = ["-xk", zipPath.path, workDir.path]
      try? unzip.run()
      unzip.waitUntilExit()

      let newApp = workDir.appendingPathComponent("NotiPlace.app")
      let currentApp = Bundle.main.bundleURL

      guard unzip.terminationStatus == 0, fm.fileExists(atPath: newApp.path) else {
        DispatchQueue.main.async {
          self.showUpdateAlert(title: "Update Failed", message: "Could not extract NotiPlace.app.")
        }
        return
      }

      let bundleID = Bundle.main.bundleIdentifier ?? "com.vonguyendang.NotiPlace"
      let script = """
        sleep 1
        rm -rf "\(currentApp.path)"
        mv "\(newApp.path)" "\(currentApp.path)"
        /usr/bin/tccutil reset Accessibility "\(bundleID)" >/dev/null 2>&1 || true
        open "\(currentApp.path)"
        rm -rf "\(workDir.path)"
        """
      let updater = Process()
      updater.executableURL = URL(fileURLWithPath: "/bin/sh")
      updater.arguments = ["-c", script]
      try? updater.run()

      DispatchQueue.main.async {
        NSApp.terminate(nil)
      }
    }.resume()
  }

  private func showUpdateAlert(title: String, message: String) {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = message
    alert.addButton(withTitle: "OK")
    alert.runModal()
  }

  @objc private func selectPosition(_ sender: NSMenuItem) {
    guard let pos = sender.representedObject as? NotificationPosition else { return }
    currentPosition = pos
    UserDefaults.standard.set(pos.rawValue, forKey: DefaultsKey.notificationPosition)
    for item in sender.menu?.items ?? [] {
      guard let itemPosition = item.representedObject as? NotificationPosition else { continue }
      item.state = itemPosition == pos ? .on : .off
    }
    moveAll()
  }

  @objc private func toggleLoginItem(_ sender: NSMenuItem) {
    do {
      if SMAppService.mainApp.status == .enabled {
        try SMAppService.mainApp.unregister()
        sender.state = .off
      } else {
        try SMAppService.mainApp.register()
        sender.state = .on
      }
    } catch {
      let a = NSAlert()
      a.messageText = "Error"
      a.informativeText = error.localizedDescription
      a.runModal()
    }
  }

  @objc private func hideIcon() {
    let alert = NSAlert()
    alert.messageText = "Hide Menu Bar Icon"
    alert.informativeText = "The menu bar icon will be hidden. Launch NotiPlace again to show it."
    alert.addButton(withTitle: "Hide Icon")
    alert.addButton(withTitle: "Cancel")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    isIconHidden = true
    UserDefaults.standard.set(true, forKey: DefaultsKey.menuBarIconHidden)
    statusItem = nil
  }

  @objc private func openDonationLink(_ sender: NSMenuItem) {
    let urls = [
      "Ko-fi": "https://ko-fi.com/vonguyendang",
      "Buy Me a Coffee": "https://buymeacoffee.com/dangvo",
    ]
    if let url = urls[sender.title].flatMap(URL.init) { NSWorkspace.shared.open(url) }
  }

  @objc private func showAbout() {
    let windowWidth: CGFloat = 320
    let windowHeight: CGFloat = 220
    let horizontalPadding: CGFloat = 24
    let iconSize: CGFloat = 80
    let titleHeight: CGFloat = 22
    let lineHeight: CGFloat = 18
    let linkHeight: CGFloat = 20
    let copyrightHeight: CGFloat = 16

    let win = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight),
      styleMask: [.titled, .closable], backing: .buffered, defer: false)
    win.title = "About NotiPlace"
    win.center()
    win.delegate = self

    let content = NSView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight))
    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "N/A"
    let copyright = Bundle.main.infoDictionary?["NSHumanReadableCopyright"] as? String ?? ""

    let contentWidth = windowWidth - (horizontalPadding * 2)
    let footerSpacing: CGFloat = 4
    let lineSpacing: CGFloat = 2
    let titleSpacing: CGFloat = 6

    let contentStackHeight =
      copyrightHeight + footerSpacing + linkHeight + lineSpacing + lineHeight + lineSpacing
      + lineHeight + lineSpacing + titleHeight + titleSpacing + iconSize
    let verticalPadding = max(12, floor((windowHeight - contentStackHeight) / 2))

    let copyrightY = verticalPadding
    let linkY = copyrightY + copyrightHeight + footerSpacing
    let subtitleY = linkY + linkHeight + lineSpacing
    let versionY = subtitleY + lineHeight + lineSpacing
    let titleY = versionY + lineHeight + lineSpacing
    let iconY = titleY + titleHeight + titleSpacing

    let views: [(NSView, NSRect)] = [
      (
        {
          let v = NSImageView()
          v.image = NSApp.applicationIconImage
          v.imageScaling = .scaleProportionallyDown
          return v
        }(),
        NSRect(x: (windowWidth - iconSize) / 2, y: iconY, width: iconSize, height: iconSize)
      ),

      (
        {
          let f = NSTextField(labelWithString: "NotiPlace")
          f.alignment = .center
          f.font = .boldSystemFont(ofSize: 16)
          return f
        }(),
        NSRect(x: horizontalPadding, y: titleY, width: contentWidth, height: titleHeight)
      ),

      (
        {
          let f = NSTextField(labelWithString: "Version \(version) (Universal)")
          f.alignment = .center
          f.textColor = .secondaryLabelColor
          f.font = .systemFont(ofSize: 12)
          return f
        }(),
        NSRect(x: horizontalPadding, y: versionY, width: contentWidth, height: lineHeight)
      ),

      (
        {
          let f = NSTextField(
            labelWithString: isVietnamese ? "Phát triển bởi Dang Vo" : "Developed by Dang Vo")
          f.alignment = .center
          f.font = .systemFont(ofSize: 12, weight: .medium)
          return f
        }(),
        NSRect(x: horizontalPadding, y: subtitleY, width: contentWidth, height: lineHeight)
      ),

      (
        {
          let b = NSButton()
          b.title = "@vonguyendang"
          b.bezelStyle = .inline
          b.isBordered = false
          b.target = self
          b.action = #selector(openTwitter)
          b.attributedTitle = NSAttributedString(
            string: "@vonguyendang",
            attributes: [
              .foregroundColor: NSColor.linkColor,
              .underlineStyle: NSUnderlineStyle.single.rawValue,
            ])
          return b
        }(),
        NSRect(x: horizontalPadding, y: linkY, width: contentWidth, height: linkHeight)
      ),

      (
        {
          let f = NSTextField(labelWithString: copyright)
          f.alignment = .center
          f.font = .systemFont(ofSize: 10)
          f.textColor = .secondaryLabelColor
          return f
        }(),
        NSRect(x: horizontalPadding, y: copyrightY, width: contentWidth, height: copyrightHeight)
      ),
    ]

    for (view, frame) in views {
      view.frame = frame
      content.addSubview(view)
    }

    win.contentView = content
    win.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }

  @objc private func quitApp() {
    NSApp.terminate(nil)
  }

  @objc private func openTwitter() {
    NSWorkspace.shared.open(URL(string: "https://github.com/vonguyendang/NotiPlace")!)
  }

  // MARK: NSWindowDelegate

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    sender.orderOut(nil)
    return false
  }

  private func info(_ message: String) {
    log(.info, message)
  }

  private func debug(_ message: String) {
    guard isDebugLoggingEnabled else { return }
    log(.debug, message)
  }

  private func error(_ message: String) {
    log(.error, message)
  }

  private func prepareLogFile() {
    let directoryURL = logFileURL.deletingLastPathComponent()
    try? FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    if !FileManager.default.fileExists(atPath: logFileURL.path) {
      FileManager.default.createFile(atPath: logFileURL.path, contents: nil)
    }
  }

  private func log(_ level: LogLevel, _ message: String) {
    switch level {
    case .info:
      logger.info("\(message, privacy: .public)")
    case .debug:
      logger.debug("\(message, privacy: .public)")
    case .error:
      logger.error("\(message, privacy: .public)")
    }

    let timestamp = ISO8601DateFormatter().string(from: Date())
    let line = "[\(level.rawValue)] \(timestamp) \(message)\n"
    let data = Data(line.utf8)
    guard let fileHandle = try? FileHandle(forWritingTo: logFileURL) else { return }
    defer { try? fileHandle.close() }
    _ = try? fileHandle.seekToEnd()
    try? fileHandle.write(contentsOf: data)
  }
}

@main
enum NotiPlaceMain {
  static func main() {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    delegate.launch()
    delegate.checkForUpdates(silent: true)
    app.run()
  }
}
