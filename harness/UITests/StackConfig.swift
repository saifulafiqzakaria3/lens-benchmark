import Foundation

/// Which Lens app the harness drives, and how. Read from the test-runner environment.
///
/// `xcodebuild test` forwards every `TEST_RUNNER_<NAME>=value` variable to the test
/// process as `<NAME>=value`, so the run script passes `TEST_RUNNER_LENS_STACK=rn` and
/// this type reads `LENS_STACK`.
struct StackConfig: Sendable {
    enum ConfigError: LocalizedError, CustomStringConvertible {
        case missing(String)
        case unknownStack(String)
        case badValue(name: String, value: String, expected: String)

        var description: String {
            switch self {
            case .missing(let name):
                return "LENS harness config: \(name) is not set. Pass it as TEST_RUNNER_\(name)=… to xcodebuild."
            case .unknownStack(let value):
                return "LENS harness config: unknown LENS_STACK '\(value)'. Expected one of: \(StackConfig.knownStacks.joined(separator: ", "))."
            case let .badValue(name, value, expected):
                return "LENS harness config: \(name)='\(value)' is invalid; expected \(expected)."
            }
        }

        var errorDescription: String? { description }
    }

    static let knownStacks = ["swiftui", "rn", "flutter"]
    static let defaultBundlePrefix = "dev.lens"
    static let defaultIterations = 5

    /// `swiftui`, `rn` or `flutter`.
    let key: String
    /// `<prefix>.<key>`, for example `dev.lens.rn`.
    let bundleID: String
    /// `LENS_STALL=1` launches the app with `-stall 1` (calibration only).
    let stall: Bool
    /// Server base URL passed as `-baseURL`; nil means the app's default (`http://localhost:8080`).
    let baseURL: String?
    /// XCTest measure iterations (`LENS_ITERATIONS`, default 5).
    let iterations: Int
    /// Number of swipes in the scroll script (`LENS_SWIPES`, tuning only; default `SwipeScript.defaultSwipes`).
    let swipes: Int

    static func fromEnvironment(_ env: [String: String] = ProcessInfo.processInfo.environment) throws -> StackConfig {
        func value(_ name: String) -> String? {
            guard let raw = env[name]?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
            return raw
        }

        guard let key = value("LENS_STACK") else { throw ConfigError.missing("LENS_STACK") }
        guard knownStacks.contains(key) else { throw ConfigError.unknownStack(key) }

        let prefix = value("LENS_BUNDLE_PREFIX") ?? defaultBundlePrefix

        let stall: Bool
        switch value("LENS_STALL") ?? "0" {
        case "0": stall = false
        case "1": stall = true
        case let other: throw ConfigError.badValue(name: "LENS_STALL", value: other, expected: "0 or 1")
        }

        var baseURL: String?
        if let url = value("LENS_BASE_URL") {
            guard url.hasPrefix("http://") || url.hasPrefix("https://") else {
                throw ConfigError.badValue(name: "LENS_BASE_URL", value: url, expected: "an http:// URL such as http://192.168.1.10:8080")
            }
            baseURL = url
        }

        var iterations = defaultIterations
        if let raw = value("LENS_ITERATIONS") {
            guard let n = Int(raw), n >= 1 else {
                throw ConfigError.badValue(name: "LENS_ITERATIONS", value: raw, expected: "an integer ≥ 1")
            }
            iterations = n
        }

        var swipes = SwipeScript.defaultSwipes
        if let raw = value("LENS_SWIPES") {
            guard let n = Int(raw), n >= 1 else {
                throw ConfigError.badValue(name: "LENS_SWIPES", value: raw, expected: "an integer ≥ 1")
            }
            swipes = n
        }

        return StackConfig(key: key, bundleID: "\(prefix).\(key)", stall: stall, baseURL: baseURL,
                           iterations: iterations, swipes: swipes)
    }
}
