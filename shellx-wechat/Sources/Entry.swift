import UIKit
import SwiftUI

// 注入微信后，由 Entry.m 的 constructor 调用
@_cdecl("ShellXWeChatStart")
public func ShellXWeChatStart() {
    // 用独立 suite，避免把 Key 写进微信自己的偏好设置
    SettingsStore.defaultsProvider = {
        UserDefaults(suiteName: "com.shellx.wechat.ai") ?? UserDefaults.standard
    }
    DispatchQueue.main.async {
        FloatingAssistant.install()
    }
}

// MARK: - 悬浮球 + 面板

final class FloatingAssistant {
    private static var window: UIWindow?
    private static var host: FloatingHostController?

    static func install() {
        if window != nil { return }

        guard let scene = activeScene() else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { install() }
            return
        }

        let win = UIWindow(windowScene: scene)
        win.windowLevel = .alert + 1
        win.backgroundColor = .clear
        win.rootViewController = FloatingHostController()
        win.isHidden = false
        window = win
    }

    private static func activeScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes
        for scene in scenes {
            if scene.activationState == .foregroundActive,
               let ws = scene as? UIWindowScene {
                return ws
            }
        }
        return scenes.first as? UIWindowScene
    }
}

final class FloatingHostController: UIViewController {
    private let ball = UIButton(type: .custom)
    private var hasOpened = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        let size: CGFloat = 54
        ball.frame = CGRect(x: 16, y: 140, width: size, height: size)
        ball.layer.cornerRadius = size / 2
        ball.layer.masksToBounds = true
        ball.backgroundColor = UIColor(red: 0.20, green: 0.45, blue: 1.0, alpha: 0.92)
        ball.setTitle("AI", for: .normal)
        ball.setTitleColor(.white, for: .normal)
        ball.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .bold)
        ball.layer.shadowColor = UIColor.black.cgColor
        ball.layer.shadowOpacity = 0.25
        ball.layer.shadowRadius = 6
        ball.layer.shadowOffset = CGSize(width: 0, height: 2)
        ball.addTarget(self, action: #selector(openPanel), for: .touchUpInside)
        ball.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(drag(_:))))
        view.addSubview(ball)
    }

    @objc private func drag(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: view)
        var center = CGPoint(x: ball.center.x + translation.x,
                             y: ball.center.y + translation.y)
        let safe = view.bounds
        center.x = min(max(center.x, ball.bounds.width / 2 + 8), safe.width - ball.bounds.width / 2 - 8)
        center.y = min(max(center.y, ball.bounds.height / 2 + 60), safe.height - ball.bounds.height / 2 - 60)
        ball.center = center
        gesture.setTranslation(.zero, in: view)
    }

    @objc private func openPanel() {
        guard presentedViewController == nil else { return }

        let chat = ChatViewModel()
        let store = SettingsStore.shared
        let root = NavigationView {
            ChatView()
        }
        .navigationViewStyle(.stack)
        .environmentObject(chat)
        .environmentObject(store)

        let host = UIHostingController(rootView: root)
        host.modalPresentationStyle = .pageSheet
        present(host, animated: true)
    }
}
