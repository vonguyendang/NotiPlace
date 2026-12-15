import Foundation

func assertTrue(_ condition: Bool, _ message: String) {
  if !condition {
    fputs("FAIL: \(message)\n", stderr)
    exit(1)
  }
}

func compareVersions(_ latest: String, _ current: String) -> ComparisonResult {
  let cleanLatest = latest.hasPrefix("v") ? String(latest.dropFirst()) : latest
  let cleanCurrent = current.hasPrefix("v") ? String(current.dropFirst()) : current
  return cleanLatest.compare(cleanCurrent, options: .numeric)
}

// 1. Test Info.plist minimum macOS version
let plistURL = URL(fileURLWithPath: "src/Info.plist")
let plistData = try Data(contentsOf: plistURL)
let plist = try PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
assertTrue(plist?["LSMinimumSystemVersion"] as? String == "15.0", "LSMinimumSystemVersion must be 15.0")
assertTrue(plist?["CFBundleIdentifier"] as? String == "com.vonguyendang.PingPlace", "CFBundleIdentifier mismatch")

// 2. Test semantic version comparison for auto-updater
assertTrue(compareVersions("v1.4.3", "1.4.2") == .orderedDescending, "v1.4.3 should be newer than 1.4.2")
assertTrue(compareVersions("1.5.0", "1.4.2") == .orderedDescending, "1.5.0 should be newer than 1.4.2")
assertTrue(compareVersions("2.0.0", "1.9.9") == .orderedDescending, "2.0.0 should be newer than 1.9.9")
assertTrue(compareVersions("v1.4.2", "1.4.2") == .orderedSame, "v1.4.2 should equal 1.4.2")
assertTrue(compareVersions("1.4.1", "1.4.2") == .orderedAscending, "1.4.1 should be older than 1.4.2")

print("All PingPlace unit tests passed!")
