import AppKit

enum SettingsSection: String, CaseIterable {
    case general, trackpad, dock, keyboard

    var title: String { localized("section." + rawValue) }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .trackpad: return "rectangle.and.hand.point.up.left"
        case .dock: return "dock.rectangle"
        case .keyboard: return "keyboard"
        }
    }
}

final class SettingsPage: NSViewController {
    static let size = NSSize(width:540,height:572)
    private let stack = NSStackView()
    private var rows: NSStackView?

    init(_ section: SettingsSection) {
        super.init(nibName:nil,bundle:nil)
        title = section.title
        view = NSView(frame:NSRect(origin:.zero,size:Self.size))
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo:view.leadingAnchor,constant:24),
            stack.trailingAnchor.constraint(equalTo:view.trailingAnchor,constant:-24),
            stack.topAnchor.constraint(equalTo:view.topAnchor,constant:20)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    func group(_ title: String) {
        if let last = stack.arrangedSubviews.last { stack.setCustomSpacing(18,after:last) }
        let label = NSTextField(labelWithString:title)
        label.font = .systemFont(ofSize:13,weight:.semibold)
        stack.addArrangedSubview(label)
        let box = NSBox()
        box.titlePosition = .noTitle
        box.boxType = .custom
        box.cornerRadius = 9
        box.borderWidth = 1
        box.borderColor = .separatorColor
        box.fillColor = .controlBackgroundColor
        box.contentViewMargins = NSSize(width:0,height:0)
        let list = NSStackView()
        list.orientation = .vertical
        list.alignment = .width
        list.spacing = 0
        box.contentView = list
        stack.addArrangedSubview(box)
        box.widthAnchor.constraint(equalTo:stack.widthAnchor).isActive = true
        // NSBox sizes its content view to fit its bounds. Drive its height from its rows.
        rows = list
    }

    @discardableResult
    func addSwitch(_ title: String, detail: String? = nil, key: String, enabled: Bool,
                   target: AnyObject, action: Selector) -> NSSwitch {
        guard let rows else { preconditionFailure("Missing settings group") }
        if !rows.arrangedSubviews.isEmpty {
            let rule = NSBox()
            rule.boxType = .separator
            rows.addArrangedSubview(rule)
        }
        let name = NSTextField(labelWithString:title)
        let captions = NSStackView(views:[name])
        captions.orientation = .vertical
        captions.alignment = .leading
        captions.spacing = 2
        if let detail {
            let hint = NSTextField(wrappingLabelWithString:detail)
            hint.font = .systemFont(ofSize:11)
            hint.textColor = .secondaryLabelColor
            captions.addArrangedSubview(hint)
        }
        let toggle = NSSwitch()
        toggle.identifier = NSUserInterfaceItemIdentifier(key)
        toggle.setAccessibilityIdentifier(key)
        toggle.setAccessibilityLabel(title)
        if let detail { toggle.setAccessibilityHelp(detail) }
        toggle.target = target
        toggle.action = action
        toggle.state = enabled ? .on : .off
        let row = NSStackView(views:[captions,NSView(),toggle])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        row.edgeInsets = NSEdgeInsets(top:7,left:13,bottom:7,right:13)
        rows.addArrangedSubview(row)
        row.heightAnchor.constraint(greaterThanOrEqualToConstant:39).isActive = true
        return toggle
    }

    func addFooter(_ control: NSView) { stack.addArrangedSubview(control) }
}
