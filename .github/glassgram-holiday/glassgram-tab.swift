private final class GlassgramTabController: ViewController, UITableViewDataSource, UITableViewDelegate {
    private let context: AccountContext
    private weak var root: TelegramRootController?
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let rows = [("Настройки", "slider.horizontal.3"), ("Сценарии", "text.bubble.fill")]

    init(context: AccountContext, root: TelegramRootController) {
        self.context = context
        self.root = root
        super.init(navigationBarPresentationData: nil)
        let icon = Self.blackIcon("square.stack.3d.up")
        let selectedIcon = Self.blackIcon("square.stack.3d.up.fill")
        self.tabBarItem = UITabBarItem(title: "Glassgram", image: icon, selectedImage: selectedIcon)
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func blackIcon(_ name: String) -> UIImage? {
        guard let symbol = UIImage(systemName: name)?.withTintColor(.black, renderingMode: .alwaysOriginal) else { return nil }
        return UIGraphicsImageRenderer(size: symbol.size).image { _ in
            symbol.draw(at: .zero)
        }.withRenderingMode(.alwaysOriginal)
    }

    override func loadDisplayNode() {
        self.displayNode = ASDisplayNode()
        self.displayNodeDidLoad()
        self.tableView.dataSource = self
        self.tableView.delegate = self
        self.tableView.estimatedRowHeight = 46
        self.tableView.contentInsetAdjustmentBehavior = .never
        if #available(iOS 15.0, *) { self.tableView.sectionHeaderTopPadding = 0 }
        self.displayNode.view.addSubview(self.tableView)
        self.applyTheme()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        self.applyTheme()
    }

    private func applyTheme() {
        let theme = self.context.sharedContext.currentPresentationData.with { $0.theme }
        self.statusBar.statusBarStyle = theme.rootController.statusBarStyle.style
        self.tableView.overrideUserInterfaceStyle = theme.overallDarkAppearance ? .dark : .light
        self.tableView.tintColor = theme.list.itemAccentColor
        self.tableView.backgroundColor = theme.list.blocksBackgroundColor
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        transition.updateFrame(view: self.tableView, frame: CGRect(origin: .zero, size: layout.size))
        self.tableView.contentInset = UIEdgeInsets(top: max(layout.safeInsets.top, layout.statusBarHeight ?? 0) + 10, left: 0, bottom: layout.intrinsicInsets.bottom, right: 0)
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { self.rows.count }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { "Glassgram" }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        let (title, icon) = self.rows[indexPath.row]
        var content = cell.defaultContentConfiguration()
        content.text = title
        content.image = UIImage(systemName: icon)
        content.imageProperties.tintColor = tableView.tintColor
        cell.contentConfiguration = content
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let studio = GlassgramScenarioListController(context: self.context, onPlay: { [weak self] scenario in
            self?.chooseChat(for: scenario)
        })
        let navigation: UINavigationController
        if indexPath.row == 0 {
            let settings = studio.makeHeaderSettings()
            navigation = UINavigationController(rootViewController: settings)
            settings.navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: settings, action: #selector(GlassgramHeaderSettingsController.closeFromTab))
        } else {
            navigation = UINavigationController(rootViewController: studio)
        }
        let theme = self.context.sharedContext.currentPresentationData.with { $0.theme }
        navigation.overrideUserInterfaceStyle = theme.overallDarkAppearance ? .dark : .light
        navigation.navigationBar.tintColor = theme.list.itemAccentColor
        navigation.modalPresentationStyle = .pageSheet
        self.present(navigation, animated: true)
    }

    private func chooseChat(for scenario: GlassgramScenario) {
        guard let root = self.root else { return }
        let picker = self.context.sharedContext.makePeerSelectionController(PeerSelectionControllerParams(
            context: self.context, filter: [.onlyPrivateChats, .excludeSecretChats, .excludeBots, .excludeSavedMessages, .doNotSearchMessages],
            title: "Чат для сценария"
        ))
        picker.peerSelected = { [weak self, weak root, weak picker] peer, _ in
            guard let self, let root, let picker else { return }
            guard let chat = self.context.sharedContext.makeChatController(
                context: self.context, chatLocation: .peer(id: peer.id), subject: nil,
                botStart: nil, mode: .standard(.default), params: nil
            ) as? ChatControllerImpl else { return }
            var stack = root.viewControllers
            guard let index = stack.firstIndex(where: { $0 === picker }) else { return }
            stack.replaceSubrange(index..., with: [chat])
            root.openChatsController(activateSearch: false)
            root.setViewControllers(stack, animated: true)
            chat.loadViewIfNeeded()
            chat.chatDisplayNode.glassgramPlayScenario(scenario)
        }
        root.pushViewController(picker, animated: true)
    }
}
