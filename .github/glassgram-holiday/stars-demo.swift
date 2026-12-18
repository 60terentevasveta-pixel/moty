import UIKit
import AppBundle
import Display

private enum GlassgramDemoStarsAction: Int, CaseIterable, Codable {
    case credit
    case purchase
    case donation
    case message

    var title: String {
        switch self {
        case .credit: return "Начислить звёзды"
        case .purchase: return "Купить звёзды"
        case .donation: return "Поддержать пост"
        case .message: return "Платное сообщение"
        }
    }

    var symbol: String {
        switch self {
        case .credit: return "plus.circle"
        case .purchase: return "cart"
        case .donation: return "heart"
        case .message: return "bubble.right"
        }
    }

    var addsStars: Bool { self == .credit || self == .purchase }
}

private struct GlassgramDemoStarsEntry: Codable {
    let action: GlassgramDemoStarsAction
    let amount: Int64
    let destination: String
    let body: String
    let date: Date
}

private struct GlassgramDemoStarsWallet: Codable {
    var balance: Int64 = 0
    var entries: [GlassgramDemoStarsEntry] = []
    var postTotals: [String: Int64]?

    mutating func record(_ entry: GlassgramDemoStarsEntry) -> Bool {
        guard entry.amount > 0 else { return false }
        if entry.action.addsStars {
            let (total, overflow) = self.balance.addingReportingOverflow(entry.amount)
            guard !overflow else { return false }
            self.balance = total
        } else {
            guard self.balance >= entry.amount else { return false }
            self.balance -= entry.amount
        }
        self.entries.insert(entry, at: 0)
        return true
    }
}

public final class GlassgramDemoStarsController: UITableViewController {
    static let changed = Notification.Name("GlassgramDemoStarsChanged")
    private let storageKey: String
    private let visibilityKey: String
    private var startWithPurchase: Bool
    private var wallet = GlassgramDemoStarsWallet()

    public init(accountId: Int64, startWithPurchase: Bool = false) {
        let key = Self.walletKey(accountId: accountId)
        self.storageKey = key
        self.visibilityKey = key + ".visible"
        self.startWithPurchase = startWithPurchase
        super.init(style: .insetGrouped)
    }

    public required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func walletKey(accountId: Int64) -> String {
        return "glassgram.demoStars.wallet." + String(accountId)
    }

    private static func loadWallet(key: String) -> GlassgramDemoStarsWallet {
        return UserDefaults.standard.data(forKey: key)
            .flatMap { try? JSONDecoder().decode(GlassgramDemoStarsWallet.self, from: $0) }
            ?? GlassgramDemoStarsWallet()
    }

    public static func postState(accountId: Int64, postKey: String) -> (balance: Int64, total: Int64) {
        let wallet = self.loadWallet(key: self.walletKey(accountId: accountId))
        return (wallet.balance, wallet.postTotals?[postKey] ?? 0)
    }

    public static func supportPost(accountId: Int64, postKey: String, destination: String, amount: Int64) -> Bool {
        let key = self.walletKey(accountId: accountId)
        var wallet = self.loadWallet(key: key)
        var totals = wallet.postTotals ?? [:]
        let (total, overflow) = (totals[postKey] ?? 0).addingReportingOverflow(amount)
        guard !overflow, wallet.record(GlassgramDemoStarsEntry(action: .donation, amount: amount, destination: destination, body: "", date: Date())) else {
            return false
        }
        totals[postKey] = total
        wallet.postTotals = totals
        guard let data = try? JSONEncoder().encode(wallet) else { return false }
        UserDefaults.standard.set(data, forKey: key)
        NotificationCenter.default.post(name: Self.changed, object: nil)
        return true
    }

    static func displayedBalance(accountId: Int64) -> Int64? {
        let key = self.walletKey(accountId: accountId)
        let defaults = UserDefaults.standard
        let enabled = defaults.object(forKey: key + ".visible") as? Bool ?? true
        guard enabled, let data = defaults.data(forKey: key) else { return nil }
        return (try? JSONDecoder().decode(GlassgramDemoStarsWallet.self, from: data))?.balance
    }

    private static let gold = UIColor(red: 0.79, green: 0.49, blue: 0.06, alpha: 1.0)

    public override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Демо-звёзды"
        if self.startWithPurchase {
            self.navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(self.closeDemo))
        }
        self.reloadWallet()
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if self.startWithPurchase {
            self.startWithPurchase = false
            self.enterOperation(.purchase)
        }
    }

    @objc private func closeDemo() { self.dismiss(animated: true) }

    @objc private func toggleBalanceDisplay(_ sender: UISwitch) {
        UserDefaults.standard.set(sender.isOn, forKey: self.visibilityKey)
        NotificationCenter.default.post(name: Self.changed, object: nil)
    }

    private func reloadWallet() {
        self.wallet = Self.loadWallet(key: self.storageKey)
    }

    private func formatted(_ amount: Int64) -> String {
        return NumberFormatter.localizedString(from: NSNumber(value: amount), number: .decimal)
    }

    public override func numberOfSections(in tableView: UITableView) -> Int { 3 }

    public override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: return 2
        case 1: return GlassgramDemoStarsAction.allCases.count
        default: return max(1, self.wallet.entries.count)
        }
    }

    public override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section {
        case 0: return "Визуальный баланс"
        case 2: return "История операций"
        default: return nil
        }
    }

    public override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        return section == 0 ? "Демо-режим. Операции видны только на этом устройстве." : nil
    }

    public override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.numberOfLines = 0
        cell.detailTextLabel?.numberOfLines = 0
        if indexPath.section == 0 && indexPath.row == 0 {
            cell.textLabel?.text = self.formatted(self.wallet.balance)
            cell.imageView?.image = UIImage(bundleImageName: "Premium/Stars/StarSmall")
            cell.textLabel?.font = .preferredFont(forTextStyle: .title1)
            cell.textLabel?.textColor = Self.gold
            cell.selectionStyle = .none
        } else if indexPath.section == 0 {
            let toggle = UISwitch()
            toggle.isOn = UserDefaults.standard.object(forKey: self.visibilityKey) as? Bool ?? true
            toggle.addTarget(self, action: #selector(self.toggleBalanceDisplay(_:)), for: .valueChanged)
            cell.textLabel?.text = "Показывать в разделе «Звёзды»"
            cell.accessoryView = toggle
            cell.selectionStyle = .none
        } else if indexPath.section == 1 {
            let action = GlassgramDemoStarsAction.allCases[indexPath.row]
            cell.textLabel?.text = action.title
            cell.imageView?.image = UIImage(systemName: action.symbol)
            cell.imageView?.tintColor = Self.gold
            cell.accessoryType = .disclosureIndicator
        } else if self.wallet.entries.isEmpty {
            cell.textLabel?.text = "Операций пока нет"
            cell.textLabel?.textColor = .secondaryLabel
            cell.selectionStyle = .none
        } else {
            let entry = self.wallet.entries[indexPath.row]
            let sign = entry.action.addsStars ? "+" : "−"
            cell.textLabel?.text = entry.action.title + " · " + sign + self.formatted(entry.amount) + " ★"
            cell.detailTextLabel?.text = entry.destination.isEmpty
                ? DateFormatter.localizedString(from: entry.date, dateStyle: .short, timeStyle: .short)
                : entry.destination
            cell.accessoryType = .disclosureIndicator
        }
        return cell
    }

    public override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 1 {
            self.enterOperation(GlassgramDemoStarsAction.allCases[indexPath.row])
        } else if indexPath.section == 2, !self.wallet.entries.isEmpty {
            self.openReceipt(self.wallet.entries[indexPath.row])
        }
    }

    private func enterOperation(_ action: GlassgramDemoStarsAction) {
        let alert = UIAlertController(title: action.title, message: nil, preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "Количество звёзд"
            field.keyboardType = .numberPad
        }
        if !action.addsStars {
            alert.addTextField { field in
                field.placeholder = action == .donation ? "Ссылка или название поста" : "Имя получателя"
                field.autocapitalizationType = .none
            }
            alert.addTextField { field in
                field.placeholder = action == .donation ? "Текст поста для превью" : "Текст сообщения"
            }
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: action == .purchase ? "Купить в демо" : "Подтвердить", style: .default) { [weak self, weak alert] _ in
            let fields = alert?.textFields?.map { ($0.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) } ?? []
            DispatchQueue.main.async { [weak self] in self?.commit(action, fields: fields) }
        })
        self.present(alert, animated: true)
    }

    private func commit(_ action: GlassgramDemoStarsAction, fields: [String]) {
        guard let input = fields.first, let amount = Int64(input), amount > 0 else {
            self.notice("Введи целое положительное число.")
            return
        }
        let destination = fields.count > 1 ? fields[1] : ""
        let body = fields.count > 2 ? fields[2] : ""
        if !action.addsStars && (destination.isEmpty || (action == .message && body.isEmpty)) {
            self.notice(action == .donation ? "Укажи пост." : "Укажи получателя и напиши сообщение.")
            return
        }
        let entry = GlassgramDemoStarsEntry(action: action, amount: amount, destination: destination, body: body, date: Date())
        self.reloadWallet()
        var updated = self.wallet
        guard updated.record(entry) else {
            self.notice(action.addsStars ? "Эта сумма не помещается на балансе." : "На демобалансе не хватает звёзд.")
            return
        }
        guard let data = try? JSONEncoder().encode(updated) else {
            self.notice("Не удалось сохранить операцию.")
            return
        }
        UserDefaults.standard.set(data, forKey: self.storageKey)
        self.wallet = updated
        NotificationCenter.default.post(name: Self.changed, object: nil)
        self.tableView.reloadData()
        self.openReceipt(entry)
    }

    private func notice(_ message: String) {
        let alert = UIAlertController(title: "Демо-звёзды", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "ОК", style: .default))
        self.present(alert, animated: true)
    }

    private func openReceipt(_ entry: GlassgramDemoStarsEntry) {
        let sign = entry.action.addsStars ? "+" : "−"
        let value = sign + self.formatted(entry.amount) + " ★"
        let detail = GlassgramDemoStarsReceiptController(
            action: entry.action, destination: entry.destination, body: entry.body,
            value: value, balance: self.formatted(self.wallet.balance)
        )
        self.navigationController?.pushViewController(detail, animated: true)
    }
}

private final class GlassgramDemoStarsReceiptController: UIViewController {
    private let action: GlassgramDemoStarsAction
    private let destination: String
    private let body: String
    private let value: String
    private let balance: String

    init(action: GlassgramDemoStarsAction, destination: String, body: String, value: String, balance: String) {
        self.action = action
        self.destination = destination
        self.body = body
        self.value = value
        self.balance = balance
        super.init(nibName: nil, bundle: nil)
        self.title = action.title
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .systemGroupedBackground
        let scroll = UIScrollView()
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 14
        stack.isLayoutMarginsRelativeArrangement = true
        stack.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 20, leading: 20, bottom: 20, trailing: 20)
        stack.backgroundColor = .secondarySystemGroupedBackground
        stack.layer.cornerRadius = 24
        stack.layer.cornerCurve = .continuous
        stack.addArrangedSubview(self.label("Демо", style: .caption1, color: .secondaryLabel))
        if !self.destination.isEmpty {
            stack.addArrangedSubview(self.label(self.destination, style: .headline))
        }
        if !self.body.isEmpty {
            let content = self.label(self.body, style: .body)
            if self.action == .message {
                let bubble = UIStackView(arrangedSubviews: [
                    content,
                    self.label("Платное сообщение · " + self.value, style: .caption1, color: .secondaryLabel)
                ])
                bubble.axis = .vertical
                bubble.spacing = 8
                bubble.isLayoutMarginsRelativeArrangement = true
                bubble.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
                bubble.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.13)
                bubble.layer.cornerRadius = 18
                stack.addArrangedSubview(bubble)
            } else {
                stack.addArrangedSubview(content)
            }
        }
        if self.action != .message {
            stack.addArrangedSubview(self.label(self.value, style: .title1, color: .systemOrange))
        }
        stack.addArrangedSubview(self.label("Баланс " + self.balance + " ★", style: .subheadline, color: .secondaryLabel))
        self.view.addSubview(scroll)
        scroll.addSubview(stack)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        let safe = self.view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: safe.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: safe.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 24),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -16),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32)
        ])
    }

    private func label(_ text: String, style: UIFont.TextStyle, color: UIColor = .label) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = color
        label.numberOfLines = 0
        return label
    }
}
