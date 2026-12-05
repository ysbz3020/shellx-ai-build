import UIKit

private var shxWindow: UIWindow?

// ObjC 侧的安全执行（捕获 NSException）
@_silgen_name("SHXSafeRun")
func SHXSafeRun(_ block: @convention(block) () -> Void)

@_cdecl("ShellXWeChatStart")
public func ShellXWeChatStart() {
    // 独立存储域，避免写进微信自己的偏好设置
    SettingsStore.defaultsProvider = {
        UserDefaults(suiteName: "com.shellx.wechat.ai") ?? UserDefaults.standard
    }
    SHXLog("start called")

    DispatchQueue.main.async {
        SHXSafeRun {
            installBall()
        }
    }
}

private func installBall() {
    guard shxWindow == nil else { return }

    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else {
        SHXLog("no window scene yet, retry in 2s")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            SHXSafeRun { installBall() }
        }
        return
    }

    let win = UIWindow(windowScene: scene)
    win.windowLevel = .alert + 1
    win.backgroundColor = .clear
    win.rootViewController = BallController()
    win.isHidden = false
    shxWindow = win
    SHXLog("ball installed")
}

// MARK: - 悬浮球

final class BallController: UIViewController {
    private let ball = UIButton(type: .custom)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        let size: CGFloat = 54
        ball.frame = CGRect(x: 16, y: 150, width: size, height: size)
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
        let bounds = view.bounds
        center.x = min(max(center.x, ball.bounds.width / 2 + 8), bounds.width - ball.bounds.width / 2 - 8)
        center.y = min(max(center.y, ball.bounds.height / 2 + 60), bounds.height - ball.bounds.height / 2 - 60)
        ball.center = center
        gesture.setTranslation(.zero, in: view)
    }

    @objc private func openPanel() {
        SHXLog("ball tapped")
        SHXSafeRun {
            guard self.presentedViewController == nil else {
                SHXLog("already presenting, skip")
                return
            }
            let panel = WeChatAIPanelController()
            let nav = UINavigationController(rootViewController: panel)
            nav.modalPresentationStyle = .fullScreen
            self.present(nav, animated: true) {
                SHXLog("panel presented")
            }
        }
    }
}
