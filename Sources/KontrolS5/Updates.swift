import AppKit
import Sparkle

/// Updates from the GitHub releases: Sparkle reads the appcast each release
/// carries (`releases/latest/download/appcast.xml`), downloads the disk image
/// and checks it against the key in Info.plist before installing.
@MainActor
final class Updates: NSObject, @MainActor SPUStandardUserDriverDelegate {
    static let shared = Updates()

    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self)

    /// A build without a feed (`swift run`) has nothing to check.
    private var available: Bool { Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil }

    func start() {
        guard available, !Engine.pictures else { return }
        controller.startUpdater()
    }

    func check() {
        guard available else { return }
        NSApp.activate()
        controller.checkForUpdates(nil)
    }

    // MARK: SPUStandardUserDriverDelegate

    /// The app lives in the menu bar, so Sparkle's window would open behind
    /// whatever's in front; this brings it forward when an update turns up.
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem,
                                                   state: SPUUserUpdateState) {
        NSApp.activate()
    }
}
