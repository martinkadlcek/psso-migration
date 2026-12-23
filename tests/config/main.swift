// Unit tests for AppConfig. Compiled together with the app sources it needs;
// see `make test-config`.
import Foundation

var failures = 0
func check(_ name: String, _ condition: Bool) {
    print("  \(condition ? "ok  " : "FAIL") \(name)")
    if !condition { failures += 1 }
}
func load(_ values: [String: Any]) -> (AppConfig, [String]) {
    var warnings: [String] = []
    let config = AppConfig(values: values) { warnings.append($0) }
    return (config, warnings)
}

print("== defaults ==")
var (config, warnings) = load([:])
check("empty input equals defaults", config == AppConfig() && warnings.isEmpty)
check("no kiosk behaviour by default", !config.preventQuit && !config.lockScreenAfterDeadline)
check("no deadline by default", config.migrationDeadline == nil)

print("== valid values ==")
(config, warnings) = load([
    "OrganizationName": " Contoso ", "EmailDomain": "@contoso.com", "AccentColor": "#dc2626",
    "SupportURL": "https://help.contoso.com", "MDMName": "Jamf Pro", "MDMAgentPath": "/Applications/Self Service.app",
    "MigrationDeadline": "2030-01-31T17:00:00Z", "PreventQuit": true, "ReminderIntervalHours": 0,
    "RemoveAppWhenComplete": false
])
check("no warnings", warnings.isEmpty)
check("strings trimmed", config.organizationName == "Contoso")
check("leading @ dropped", config.emailDomain == "contoso.com")
check("colour normalized", config.accentColor == "DC2626")
check("URL parsed", config.supportURL?.host == "help.contoso.com")
check("ISO date parsed", config.migrationDeadline == Date(timeIntervalSince1970: 1_896_109_200))
check("booleans applied", config.preventQuit && !config.removeAppWhenComplete)
check("reminder can be disabled", config.reminderIntervalHours == 0)
check("native plist date", load(["MigrationDeadline": Date.distantFuture]).0.migrationDeadline == .distantFuture)

print("== Workspace ONE preset ==")
(config, _) = load(["MDMProvider": "WorkspaceONE"])
check("name and agent filled", config.mdmName == "Workspace ONE" && config.mdmAgentPath != nil)
check("name can be overridden", load(["MDMProvider": "workspaceone", "MDMName": "Hub"]).0.mdmName == "Hub")

print("== invalid values keep defaults and warn ==")
(config, warnings) = load([
    "OrganizationName": 5, "AccentColor": "blue", "SupportURL": "javascript:alert(1)", "LogoPath": "logo.png",
    "MDMProvider": "other", "MigrationDeadline": "tomorrow", "PreventQuit": "yes", "ReminderIntervalHours": 0.01
])
check("equals defaults", config == AppConfig())
check("one warning per key", warnings.count == 8)
check("empty string counts as unset", load(["SupportPhone": ""]) .0.supportPhone == nil)

print("== every documented key is loaded ==")
let example = NSDictionary(contentsOfFile: CommandLine.arguments[1]) as? [String: Any] ?? [:]
check("example has only known keys", !example.isEmpty && Set(example.keys).isSubset(of: AppConfig.keys))
check("example has no invalid values", load(example).1.isEmpty)
let profile = NSDictionary(contentsOfFile: CommandLine.arguments[2]) as? [String: Any] ?? [:]
let payload = (profile["PayloadContent"] as? [[String: Any]])?.first ?? [:]
let settings = payload.filter { !$0.key.hasPrefix("Payload") }
check("profile has only known keys", !settings.isEmpty && Set(settings.keys).isSubset(of: AppConfig.keys))
check("profile has no invalid values", load(settings).1.isEmpty)
let xcconfig = (try? String(contentsOfFile: CommandLine.arguments[3], encoding: .utf8)) ?? ""
check("profile targets the bundle identifier",
      xcconfig.contains("PRODUCT_BUNDLE_IDENTIFIER = \(payload["PayloadType"] as? String ?? "?")\n"))
let docs = (try? String(contentsOfFile: CommandLine.arguments[4], encoding: .utf8)) ?? ""
check("docs describe every key", AppConfig.keys.allSatisfy { docs.contains("`\($0)`") })

print("== placeholders ==")
(config, _) = load(["OrganizationName": "Contoso", "MDMName": "Jamf Pro"])
check("expanded", config.expand("{org} {mdm} {email}", userEmail: "a@b.c") == "Contoso Jamf Pro a@b.c")
check("format specifiers survive", config.expand("%d %@", userEmail: "") == "%d %@")

print("== derived email ==")
check("diacritics folded", CurrentUser.derivedEmail(fullName: "Zoë Müller-Šimek", domain: "x.com") == "zoe.muller-simek@x.com")
check("fallback", CurrentUser.derivedEmail(fullName: "", domain: "x.com") == "first.last@x.com")

print("failed=\(failures)")
exit(failures == 0 ? 0 : 1)
