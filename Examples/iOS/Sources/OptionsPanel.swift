import UIKit

/// A bottom sheet with controls (switch, slider, segmented control, stepper) for one component.
final class OptionsPanel: UIViewController {
    private let stack = UIStackView()

    init(title: String) {
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let header = UILabel()
        header.text = title
        header.font = .systemFont(ofSize: 17, weight: .bold)
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        stack.addArrangedSubview(header)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.topAnchor, constant: 20),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -40),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -16),
        ])
    }

    func section(_ text: String) {
        let l = UILabel()
        l.text = text.uppercased()
        l.font = .systemFont(ofSize: 11, weight: .semibold)
        l.textColor = .secondaryLabel
        stack.addArrangedSubview(l)
    }

    func addSwitch(_ title: String, _ value: Bool, _ onChange: @escaping (Bool) -> Void) {
        let label = UILabel()
        label.text = title
        let sw = UISwitch()
        sw.isOn = value
        sw.addAction(UIAction { _ in onChange(sw.isOn) }, for: .valueChanged)
        let row = UIStackView(arrangedSubviews: [label, sw])
        row.alignment = .center
        stack.addArrangedSubview(row)
    }

    func addSlider(_ title: String, _ min: Float, _ max: Float, _ value: Float, format: String = "%.1f",
                   _ onChange: @escaping (Float) -> Void) {
        let label = UILabel()
        let update = { (v: Float) in label.text = "\(title): \(String(format: format, v))" }
        update(value)
        let slider = UISlider()
        slider.minimumValue = min
        slider.maximumValue = max
        slider.value = value
        slider.addAction(UIAction { _ in update(slider.value); onChange(slider.value) }, for: .valueChanged)
        let col = UIStackView(arrangedSubviews: [label, slider])
        col.axis = .vertical
        stack.addArrangedSubview(col)
    }

    func addSegment(_ title: String, _ items: [String], _ selected: Int, _ onChange: @escaping (Int) -> Void) {
        let label = UILabel()
        label.text = title
        let seg = UISegmentedControl(items: items)
        seg.selectedSegmentIndex = selected
        seg.addAction(UIAction { _ in onChange(seg.selectedSegmentIndex) }, for: .valueChanged)
        let col = UIStackView(arrangedSubviews: [label, seg])
        col.axis = .vertical
        col.spacing = 4
        stack.addArrangedSubview(col)
    }

    func addStepper(_ title: String, _ min: Int, _ max: Int, _ value: Int, _ onChange: @escaping (Int) -> Void) {
        let label = UILabel()
        let update = { (v: Int) in label.text = "\(title): \(v)" }
        update(value)
        let st = UIStepper()
        st.minimumValue = Double(min)
        st.maximumValue = Double(max)
        st.value = Double(value)
        st.addAction(UIAction { _ in update(Int(st.value)); onChange(Int(st.value)) }, for: .valueChanged)
        let row = UIStackView(arrangedSubviews: [label, st])
        row.alignment = .center
        stack.addArrangedSubview(row)
    }

    func addText(_ title: String, _ placeholder: String, _ onApply: @escaping (String) -> Void) {
        let label = UILabel()
        label.text = title
        let field = UITextField()
        field.placeholder = placeholder
        field.borderStyle = .roundedRect
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        let apply = UIButton(type: .system)
        apply.setTitle("Apply", for: .normal)
        apply.addAction(UIAction { _ in field.resignFirstResponder(); onApply(field.text ?? "") }, for: .touchUpInside)
        let row = UIStackView(arrangedSubviews: [field, apply])
        row.spacing = 8
        let col = UIStackView(arrangedSubviews: [label, row])
        col.axis = .vertical
        col.spacing = 4
        stack.addArrangedSubview(col)
    }

    func addButtons(_ items: [(String, () -> Void)]) {
        let row = UIStackView()
        row.distribution = .fillEqually
        row.spacing = 8
        for (title, action) in items {
            let b = UIButton(type: .system)
            b.setTitle(title, for: .normal)
            b.backgroundColor = .secondarySystemBackground
            b.layer.cornerRadius = 8
            b.heightAnchor.constraint(equalToConstant: 36).isActive = true
            b.addAction(UIAction { _ in action() }, for: .touchUpInside)
            row.addArrangedSubview(b)
        }
        stack.addArrangedSubview(row)
    }
}

extension UIViewController {
    /// Adds an "Options" button. `build` creates the panel with the current values each time.
    func installOptionsButton(_ build: @escaping () -> OptionsPanel) {
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Options", primaryAction: UIAction { [weak self] _ in
            let panel = build()
            panel.modalPresentationStyle = .pageSheet
            if let sheet = panel.sheetPresentationController {
                sheet.detents = [.medium(), .large()]
                sheet.largestUndimmedDetentIdentifier = .medium
                sheet.prefersGrabberVisible = true
            }
            self?.present(panel, animated: true)
        })
    }
}
