import UIKit

final class SettingsViewController: UIViewController {
    private let field = UITextField()
    private let status = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Settings"
        view.backgroundColor = .systemBackground
        field.placeholder = "Shoplive access key"
        field.borderStyle = .roundedRect
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.text = Sample.accessKey
        let apply = UIButton(type: .system)
        apply.setTitle("Save and initialize", for: .normal)
        apply.addTarget(self, action: #selector(save), for: .touchUpInside)
        status.numberOfLines = 0
        status.font = .systemFont(ofSize: 13)
        status.text = Sample.accessKey == nil
            ? "Enter your access key, then open the other tabs."
            : "Access key is set. Restart the app after you change it."
        let stack = UIStackView(arrangedSubviews: [field, apply, status])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
        ])
    }

    @objc private func save() {
        guard let key = field.text, !key.isEmpty else { return }
        Sample.save(accessKey: key)
        Sample.initializeSDK()
        view.endEditing(true)
        status.text = "Saved. Restart the app so every tab uses the new key."
    }
}
