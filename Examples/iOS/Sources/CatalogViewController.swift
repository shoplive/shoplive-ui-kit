import UIKit

/// Home of the catalog: one row per component.
final class CatalogViewController: UITableViewController {
    private let rows: [(String, String, () -> UIViewController)] = [
        ("Feed view", "Paging feed. Direction, infinite, prefetch, playback", { FeedScreen() }),
        ("Campaign list", "Grid, list, carousel, upcoming, custom layout", { ListScreen() }),
        ("Campaign card", "One card. Every style option", { CardScreen() }),
        ("Preview player", "Muted preview of a campaign", { PreviewScreen() }),
        ("Floating player", "In-app picture-in-picture", { FloatingScreen() }),
    ]

    init() { super.init(style: .insetGrouped) }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Shoplive UI Kit"
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Settings", primaryAction: UIAction { [weak self] _ in
            self?.navigationController?.pushViewController(SettingsViewController(), animated: true)
        })
    }

    override func tableView(_ tv: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count }

    override func tableView(_ tv: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.text = rows[indexPath.row].0
        cell.detailTextLabel?.text = rows[indexPath.row].1
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tv: UITableView, didSelectRowAt indexPath: IndexPath) {
        tv.deselectRow(at: indexPath, animated: true)
        let vc = rows[indexPath.row].2()
        vc.title = rows[indexPath.row].0
        navigationController?.pushViewController(vc, animated: true)
    }
}
