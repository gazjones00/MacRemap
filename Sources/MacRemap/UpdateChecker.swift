import Cocoa

// MARK: - Update Checker

/// Compares the running version with the latest GitHub release. Only contacts GitHub
/// when the user asks, and leaves downloading and installing to them.
enum UpdateChecker {
    enum Outcome {
        case updateAvailable(version: String)
        case upToDate
        case failed(reason: String)
    }

    private struct Release: Decodable {
        let tagName: String

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
        }
    }

    private static let latestReleaseAPI = URL(string: "https://api.github.com/repos/gazjones00/MacRemap/releases/latest")!
    private static let downloadPage = URL(string: "https://github.com/gazjones00/MacRemap/releases/latest")!
    private static let timeout: TimeInterval = 10
    private static var isChecking = false

    /// `swift run` has no bundle to read a version from, so it always counts as outdated.
    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    static func checkAndPresentResult() {
        guard !isChecking else { return }
        isChecking = true

        fetchOutcome { outcome in
            DispatchQueue.main.async {
                isChecking = false
                present(outcome)
            }
        }
    }

    // MARK: - Checking

    static func fetchOutcome(completion: @escaping (Outcome) -> Void) {
        var request = URLRequest(url: latestReleaseAPI, timeoutInterval: timeout)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

        URLSession.shared.dataTask(with: request) { data, response, error in
            completion(outcome(data: data, statusCode: (response as? HTTPURLResponse)?.statusCode, error: error))
        }.resume()
    }

    static func outcome(data: Data?, statusCode: Int?, error: Error?) -> Outcome {
        if let error {
            return .failed(reason: error.localizedDescription)
        }

        guard statusCode == 200, let data,
              let release = try? JSONDecoder().decode(Release.self, from: data)
        else {
            return .failed(reason: "GitHub returned an unexpected response. Try again later.")
        }

        let latest = release.tagName.hasPrefix("v") ? String(release.tagName.dropFirst()) : release.tagName
        return isVersion(latest, newerThan: currentVersion) ? .updateAvailable(version: latest) : .upToDate
    }

    static func isVersion(_ version: String, newerThan other: String) -> Bool {
        version.compare(other, options: .numeric) == .orderedDescending
    }

    // MARK: - Presenting

    private static func present(_ outcome: Outcome) {
        NSApp.activate(ignoringOtherApps: true)
        let response = makeAlert(for: outcome).runModal()

        if case .updateAvailable = outcome, response == .alertFirstButtonReturn {
            NSWorkspace.shared.open(downloadPage)
        }
    }

    static func makeAlert(for outcome: Outcome) -> NSAlert {
        let alert = NSAlert()

        switch outcome {
        case let .updateAvailable(version):
            alert.messageText = "MacRemap \(version) is available"
            alert.informativeText = "You have \(currentVersion). Download the new version, quit MacRemap, then replace the app in your Applications folder. You may need to grant Accessibility permission again."
            alert.addButton(withTitle: "Open Download Page")
            alert.addButton(withTitle: "Later")
        case .upToDate:
            alert.messageText = "MacRemap is up to date"
            alert.informativeText = "You have \(currentVersion)."
        case let .failed(reason):
            alert.alertStyle = .warning
            alert.messageText = "Couldn't check for updates"
            alert.informativeText = reason
        }

        return alert
    }
}
