import UIKit
import ShopliveUIKit

/// Adds one control for every `ShopliveCampaignCardView.Style` option.
func addCardStyleRows(_ p: OptionsPanel, _ style: ShopliveCampaignCardView.Style,
                      _ set: @escaping (ShopliveCampaignCardView.Style) -> Void) {
    var s = style
    func change(_ edit: @escaping (inout ShopliveCampaignCardView.Style) -> Void) -> () -> Void {
        { edit(&s); set(s) }
    }
    p.section("Card — poster")
    p.addSlider("Aspect ratio (w/h)", 0.4, 2.0, Float(s.posterAspectRatio), format: "%.2f") { v in
        s.posterAspectRatio = CGFloat(v); set(s)
    }
    p.addSlider("Corner radius", 0, 40, Float(s.cornerRadius), format: "%.0f") { v in
        s.cornerRadius = CGFloat(v); set(s)
    }
    p.section("Card — visible parts")
    p.addSwitch("Status badge", s.showsStatusBadge) { s.showsStatusBadge = $0; set(s) }
    p.addSwitch("Title", s.showsTitle) { s.showsTitle = $0; set(s) }
    p.addSwitch("Description", s.showsDescription) { s.showsDescription = $0; set(s) }
    p.addSwitch("Metrics", s.showsMetrics) { s.showsMetrics = $0; set(s) }
    p.addSwitch("Schedule", s.showsSchedule) { s.showsSchedule = $0; set(s) }
    p.addSwitch("Action button", s.actionTitle != nil) { s.actionTitle = $0 ? "알림 받기" : nil; set(s) }
    p.section("Card — fonts and colors")
    p.addSlider("Title font size", 10, 24, Float(s.titleFont.pointSize), format: "%.0f") { v in
        s.titleFont = .systemFont(ofSize: CGFloat(v), weight: .semibold); set(s)
    }
    p.addSlider("Subtitle font size", 9, 20, Float(s.subtitleFont.pointSize), format: "%.0f") { v in
        s.subtitleFont = .systemFont(ofSize: CGFloat(v)); set(s)
    }
    p.addSegment("Live badge color", ["Red", "Orange", "Purple"], 0) { i in
        s.liveColor = [UIColor.systemRed, .systemOrange, .systemPurple][i]; set(s)
    }
    p.addSegment("Texts", ["Korean", "English"], 0) { i in
        if i == 0 { s.liveText = "LIVE"; s.upcomingText = "예정"; s.closedText = "종료"; s.replayText = "다시보기" }
        else { s.liveText = "LIVE"; s.upcomingText = "UPCOMING"; s.closedText = "ENDED"; s.replayText = "REPLAY" }
        set(s)
    }
}
