import UIKit
import Combine

final class WeChatAIPanelController: UIViewController,
                                    UITableViewDataSource,
                                    UITableViewDelegate,
                                    UITextFieldDelegate {

    private let chat = ChatViewModel()
    private let store = SettingsStore.shared

    private let table = UITableView(frame: .zero, style: .plain)
    private let bar = UIView()
    private let field = UITextField()
    private let sendButton = UIButton(type: .system)

    private var bag = Set<AnyCancellable>()
    private var lastBanner: String?

    override func viewDidLoad() {
        super.viewDidLoad()
        SHXLog("panel viewDidLoad")
        title = "ShellX AI"
        view.backgroundColor = .systemBackground

        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "关闭",
                                                           style: .plain,
                                                           target: self,
                                                           action: #selector(closeTapped))
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "设置",
                                                            style: .plain,
                                                            target: self,
                                                            action: #selector(settingsTapped))

        buildBar()
        buildTable()
        observe()
    }

    // MARK: - UI

    private func buildBar() {
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.backgroundColor = .secondarySystemBackground
        view.addSubview(bar)

        field.translatesAutoresizingMaskIntoConstraints = false
        field.placeholder = "输入问题…"
        field.borderStyle = .roundedRect
        field.returnKeyType = .send
        field.delegate = self
        bar.addSubview(field)

        sendButton.translatesAutoresizingMaskIntoConstraints = false
        sendButton.setTitle("发送", for: .normal)
        sendButton.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        sendButton.addTarget(self, action: #selector(sendTapped), for: .touchUpInside)
        bar.addSubview(sendButton)

        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),

            field.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 12),
            field.topAnchor.constraint(equalTo: bar.topAnchor, constant: 8),
            field.bottomAnchor.constraint(equalTo: bar.bottomAnchor, constant: -8),

            sendButton.leadingAnchor.constraint(equalTo: field.trailingAnchor, constant: 8),
            sendButton.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -12),
            sendButton.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            sendButton.widthAnchor.constraint(equalToConstant: 56)
        ])
    }

    private func buildTable() {
        table.translatesAutoresizingMaskIntoConstraints = false
        table.dataSource = self
        table.delegate = self
        table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 64
        table.separatorStyle = .none
        table.keyboardDismissMode = .interactive
        view.addSubview(table)

        NSLayoutConstraint.activate([
            table.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: bar.topAnchor)
        ])
    }

    private func observe() {
        chat.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.refresh() }
            }
            .store(in: &bag)
    }

    private func refresh() {
        table.reloadData()
        let rows = table.numberOfRows(inSection: 0)
        if rows > 0 {
            table.scrollToRow(at: IndexPath(row: rows - 1, section: 0), at: .bottom, animated: false)
        }
        if let banner = chat.banner, banner != lastBanner {
            lastBanner = banner
            chat.banner = nil
            presentAlert(title: "提示", message: banner)
        }
    }

    // MARK: - 表格

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        chat.messages.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        guard indexPath.row < chat.messages.count else { return cell }
        let message = chat.messages[indexPath.row]
        cell.selectionStyle = .none
        cell.textLabel?.numberOfLines = 0
        cell.textLabel?.font = UIFont.systemFont(ofSize: 16)
        cell.textLabel?.textAlignment = message.role == .user ? .right : .left
        cell.textLabel?.textColor = message.failed ? .systemRed : .label
        cell.textLabel?.text = message.text.isEmpty ? "…" : message.text
        return cell
    }

    // MARK: - 输入

    @objc private func sendTapped() {
        let text = field.text ?? ""
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        field.text = ""
        chat.input = text
        chat.send()
        refresh()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        sendTapped()
        return false
    }

    @objc private func closeTapped() {
        chat.stop()
        dismiss(animated: true)
    }

    // MARK: - 设置

    @objc private func settingsTapped() {
        let model = store.model.isEmpty ? "未选择" : store.model
        let sheet = UIAlertController(title: "设置",
                                      message: "引擎：\(store.provider.name)\n模型：\(model)",
                                      preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "更换引擎", style: .default) { _ in self.pickProvider() })
        sheet.addAction(UIAlertAction(title: "设置 API Key", style: .default) { _ in self.editKey() })
        sheet.addAction(UIAlertAction(title: "设置模型", style: .default) { _ in self.editModel() })
        sheet.addAction(UIAlertAction(title: "抓取模型列表", style: .default) { _ in self.fetchModels() })
        sheet.addAction(UIAlertAction(title: "清空对话", style: .destructive) { _ in
            self.chat.clear()
            self.refresh()
        })
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        anchor(sheet)
        present(sheet, animated: true)
    }

    private func pickProvider() {
        let sheet = UIAlertController(title: "选择引擎", message: nil, preferredStyle: .actionSheet)
        for provider in Provider.all {
            sheet.addAction(UIAlertAction(title: provider.name, style: .default) { _ in
                self.store.providerID = provider.id
                self.refresh()
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        anchor(sheet)
        present(sheet, animated: true)
    }

    private func editKey() {
        let alert = UIAlertController(title: "\(store.provider.name) API Key",
                                      message: store.provider.hint,
                                      preferredStyle: .alert)
        alert.addTextField { tf in
            tf.placeholder = "粘贴 API Key"
            tf.text = self.store.apiKey
            tf.autocapitalizationType = .none
            tf.autocorrectionType = .no
        }
        alert.addAction(UIAlertAction(title: "保存", style: .default) { _ in
            let text = alert.textFields?.first?.text ?? ""
            self.store.setKey(text.trimmingCharacters(in: .whitespacesAndNewlines))
        })
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(alert, animated: true)
    }

    private func editModel() {
        let alert = UIAlertController(title: "模型 ID",
                                      message: "填已开通的模型名，或接入点 ID（ep-…）",
                                      preferredStyle: .alert)
        alert.addTextField { tf in
            tf.placeholder = "例如 deepseek-chat"
            tf.text = self.store.models[self.store.providerID] ?? ""
            tf.autocapitalizationType = .none
            tf.autocorrectionType = .no
        }
        alert.addAction(UIAlertAction(title: "保存", style: .default) { _ in
            let text = alert.textFields?.first?.text ?? ""
            self.store.setModel(text.trimmingCharacters(in: .whitespacesAndNewlines))
        })
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(alert, animated: true)
    }

    private func fetchModels() {
        let provider = store.provider
        let base = store.baseURL
        let key = store.apiKey
        guard !key.isEmpty else {
            presentAlert(title: "提示", message: "先填 API Key")
            return
        }
        SHXLog("fetch models for \(provider.id)")

        Task {
            do {
                let list = try await AIClient.shared.fetchModels(provider: provider,
                                                                 baseURL: base,
                                                                 apiKey: key)
                await MainActor.run {
                    guard !list.isEmpty else {
                        self.presentAlert(title: "没有抓到模型",
                                          message: "检查 Key、网络，或该接口是否提供 /models")
                        return
                    }
                    let sheet = UIAlertController(title: "选择模型（共 \(list.count) 个）",
                                                  message: nil,
                                                  preferredStyle: .actionSheet)
                    for id in list.prefix(30) {
                        sheet.addAction(UIAlertAction(title: id, style: .default) { _ in
                            self.store.setModel(id)
                        })
                    }
                    sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
                    self.anchor(sheet)
                    self.present(sheet, animated: true)
                }
            } catch {
                let text = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                await MainActor.run {
                    self.presentAlert(title: "抓取失败", message: text)
                }
            }
        }
    }

    // MARK: - 工具

    private func anchor(_ controller: UIAlertController) {
        if let pop = controller.popoverPresentationController {
            pop.barButtonItem = navigationItem.rightBarButtonItem
        }
    }

    private func presentAlert(title: String, message: String) {
        guard presentedViewController == nil else { return }
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好", style: .default))
        present(alert, animated: true)
    }
}
