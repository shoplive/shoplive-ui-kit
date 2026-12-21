import UIKit
import ShoplivePlayerSDK

/// A card for one campaign: poster, status badge, title, metrics, schedule and an optional action button.
@MainActor
public final class ShopliveCampaignCardView: UIView {

    public struct Style {
        // Poster
        /// Poster width divided by height.
        public var posterAspectRatio: CGFloat = 9.0 / 16.0
        public var cornerRadius: CGFloat = 12
        public var placeholderColor: UIColor = UIColor(white: 0.9, alpha: 1)

        // Visibility
        public var showsStatusBadge = true
        public var showsTitle = true
        public var showsDescription = false
        public var showsMetrics = true
        public var showsSchedule = false
        /// Title of the action button. `nil` hides the button.
        public var actionTitle: String? = nil

        // Fonts and colors
        public var titleFont: UIFont = .systemFont(ofSize: 14, weight: .semibold)
        public var titleColor: UIColor = .label
        public var subtitleFont: UIFont = .systemFont(ofSize: 12)
        public var subtitleColor: UIColor = .secondaryLabel
        public var badgeFont: UIFont = .systemFont(ofSize: 11, weight: .bold)
        public var liveColor: UIColor = UIColor(red: 1, green: 0.2, blue: 0.25, alpha: 1)
        public var upcomingColor: UIColor = UIColor(red: 0.2, green: 0.4, blue: 1, alpha: 1)
        public var closedColor: UIColor = UIColor(white: 0.35, alpha: 1)

        // Text. Replace them to localize.
        public var liveText = "LIVE"
        public var upcomingText = "예정"
        public var closedText = "종료"
        public var replayText = "다시보기"
        /// Called with the viewer count and the like count.
        public var metricsText: (_ viewers: Int?, _ likes: Int?) -> String = { viewers, likes in
            [viewers.map { "시청 \($0)" }, likes.map { "좋아요 \($0)" }].compactMap { $0 }.joined(separator: " · ")
        }
        public var dateFormatter: DateFormatter = {
            let f = DateFormatter()
            f.dateFormat = "M월 d일 a h:mm"
            return f
        }()

        public init() {}

        /// Height of the text area under the poster, from the visible parts.
        var infoHeight: CGFloat {
            var h: CGFloat = 8
            if showsTitle { h += titleFont.lineHeight * 2 + 2 }
            if showsDescription { h += subtitleFont.lineHeight + 2 }
            if showsMetrics { h += subtitleFont.lineHeight + 2 }
            if showsSchedule { h += subtitleFont.lineHeight + 2 }
            if actionTitle != nil { h += 36 }
            return h.rounded(.up)
        }
    }

    public var style: Style { didSet { applyStyle(); if let item { configure(with: item) } } }
    /// Called when the action button is tapped.
    public var onActionTapped: ((ShopliveCampaignListItem) -> Void)?

    public private(set) var item: ShopliveCampaignListItem?

    private let posterView = UIImageView()
    private let badgeLabel = PaddedLabel()
    private let textStack = UIStackView()
    private let titleLabel = UILabel()
    private let descriptionLabel = UILabel()
    private let metricsLabel = UILabel()
    private let scheduleLabel = UILabel()
    private let actionButton = UIButton(type: .system)
    private var imageTask: Task<Void, Never>?

    public init(style: Style = Style()) {
        self.style = style
        super.init(frame: .zero)
        setUp()
        applyStyle()
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func setUp() {
        posterView.contentMode = .scaleAspectFill
        posterView.clipsToBounds = true
        posterView.translatesAutoresizingMaskIntoConstraints = false
        badgeLabel.textColor = .white
        badgeLabel.layer.cornerRadius = 4
        badgeLabel.clipsToBounds = true
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.numberOfLines = 2
        descriptionLabel.numberOfLines = 1
        actionButton.addTarget(self, action: #selector(actionTapped), for: .touchUpInside)
        actionButton.contentHorizontalAlignment = .center

        textStack.axis = .vertical
        textStack.spacing = 2
        textStack.alignment = .fill
        textStack.translatesAutoresizingMaskIntoConstraints = false
        [titleLabel, descriptionLabel, metricsLabel, scheduleLabel, actionButton].forEach(textStack.addArrangedSubview)

        addSubview(posterView)
        addSubview(textStack)
        posterView.addSubview(badgeLabel)
        NSLayoutConstraint.activate([
            posterView.topAnchor.constraint(equalTo: topAnchor),
            posterView.leadingAnchor.constraint(equalTo: leadingAnchor),
            posterView.trailingAnchor.constraint(equalTo: trailingAnchor),
            badgeLabel.topAnchor.constraint(equalTo: posterView.topAnchor, constant: 8),
            badgeLabel.leadingAnchor.constraint(equalTo: posterView.leadingAnchor, constant: 8),
            textStack.topAnchor.constraint(equalTo: posterView.bottomAnchor, constant: 8),
            textStack.leadingAnchor.constraint(equalTo: leadingAnchor),
            textStack.trailingAnchor.constraint(equalTo: trailingAnchor),
            textStack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
        ])
        // Lets a self-sizing layout (for example a compositional layout) measure the card.
        let fit = textStack.bottomAnchor.constraint(equalTo: bottomAnchor)
        fit.priority = .defaultHigh
        fit.isActive = true
    }

    private var aspectConstraint: NSLayoutConstraint?

    private func applyStyle() {
        aspectConstraint?.isActive = false
        aspectConstraint = posterView.widthAnchor.constraint(equalTo: posterView.heightAnchor, multiplier: style.posterAspectRatio)
        aspectConstraint?.isActive = true
        posterView.layer.cornerRadius = style.cornerRadius
        posterView.backgroundColor = style.placeholderColor
        badgeLabel.font = style.badgeFont
        titleLabel.font = style.titleFont
        titleLabel.textColor = style.titleColor
        [descriptionLabel, metricsLabel, scheduleLabel].forEach {
            $0.font = style.subtitleFont
            $0.textColor = style.subtitleColor
        }
        titleLabel.isHidden = !style.showsTitle
        descriptionLabel.isHidden = !style.showsDescription
        metricsLabel.isHidden = !style.showsMetrics
        scheduleLabel.isHidden = !style.showsSchedule
        actionButton.isHidden = style.actionTitle == nil
        actionButton.setTitle(style.actionTitle, for: .normal)
    }

    /// Shows a campaign.
    public func configure(with item: ShopliveCampaignListItem) {
        self.item = item
        titleLabel.text = item.title
        descriptionLabel.text = item.description
        scheduleLabel.text = item.scheduledAt.map { style.dateFormatter.string(from: $0) }
        let metrics = item.metrics
        let viewers = (metrics?.showUserCount ?? false) ? metrics?.userCount : nil
        metricsLabel.text = style.metricsText(viewers, metrics?.adoreCount)
        metricsLabel.isHidden = !style.showsMetrics || (metricsLabel.text ?? "").isEmpty

        let (text, color) = badge(for: item)
        badgeLabel.text = text
        badgeLabel.backgroundColor = color
        badgeLabel.isHidden = !style.showsStatusBadge

        imageTask?.cancel()
        posterView.image = nil
        imageTask = ShopliveImageLoader.load(item.posterUrl) { [weak self] image in
            self?.posterView.image = image
        }
    }

    private func badge(for item: ShopliveCampaignListItem) -> (String, UIColor) {
        switch item.lifecycle.status {
        case .onAir: return (style.liveText, style.liveColor)
        case .closed: return (item.archiveStream ? style.replayText : style.closedText, style.closedColor)
        default: return (style.upcomingText, style.upcomingColor)
        }
    }

    /// Resets the card for reuse.
    public func prepareForReuse() {
        imageTask?.cancel()
        imageTask = nil
        posterView.image = nil
        item = nil
    }

    @objc private func actionTapped() {
        if let item { onActionTapped?(item) }
    }

    /// Card height for a given width and style. Use it to size cards in a custom layout.
    public static func height(forWidth width: CGFloat, style: Style) -> CGFloat {
        (width / style.posterAspectRatio).rounded(.up) + 8 + style.infoHeight
    }
}

private final class PaddedLabel: UILabel {
    var insets = UIEdgeInsets(top: 2, left: 6, bottom: 2, right: 6)
    override func drawText(in rect: CGRect) { super.drawText(in: rect.inset(by: insets)) }
    override var intrinsicContentSize: CGSize {
        let s = super.intrinsicContentSize
        return CGSize(width: s.width + insets.left + insets.right, height: s.height + insets.top + insets.bottom)
    }
}
