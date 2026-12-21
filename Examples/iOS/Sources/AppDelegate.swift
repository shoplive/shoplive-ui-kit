import UIKit
import ShoplivePlayerSDK

/// Stores the access key typed in Settings. Nothing is committed to the repository.
enum Sample {
    private static let keyName = "shoplive.sample.accessKey"

    static var accessKey: String? {
        ProcessInfo.processInfo.environment["SHOPLIVE_ACCESS_KEY"]
            ?? UserDefaults.standard.string(forKey: keyName)
    }

    static func save(accessKey: String) { UserDefaults.standard.set(accessKey, forKey: keyName) }

    /// Initializes the Shoplive SDK when a key exists. Returns `false` when there is no key.
    @discardableResult
    static func initializeSDK() -> Bool {
        guard let key = accessKey, !key.isEmpty else { return false }
        Shoplive.initialize(.init(accessKey: key))
        Shoplive.setUser(.guest)
        return true
    }

    /// Loads campaign keys for screens that need a campaign (card, preview, floating).
    static func loadCampaigns(size: Int = 10, statuses: [ShopliveCampaignListRequest.Status] = [.onAir, .closed],
                              completion: @escaping (Result<[ShopliveCampaignListItem], Error>) -> Void) {
        Task { @MainActor in
            do {
                let r = try await ShoplivePlayerAPI.getCampaigns(
                    ShopliveCampaignListRequest(page: ShopliveCampaignListRequest.minPage, size: size, statuses: statuses))
                completion(.success(r.campaigns))
            } catch {
                completion(.failure(error))
            }
        }
    }
}

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let hasKey = Sample.initializeSDK()
        let nav = UINavigationController(rootViewController: CatalogViewController())
        if !hasKey { nav.pushViewController(SettingsViewController(), animated: false) }
        window = UIWindow(frame: UIScreen.main.bounds)
        window?.rootViewController = nav
        window?.makeKeyAndVisible()
        return true
    }
}
