import Flutter
import UIKit

/// 场景生命周期：负责后台敏感预览遮挡。
///
/// 能力边界（必须如实说明）：
/// - iOS **没有**禁止截图的公开 API，无法阻止用户主动截图；
/// - 这里做的是「进入后台/切换任务时用不透明遮罩盖住界面」，
///   避免系统任务切换器与录屏预览暴露验证码；
/// - 不涉及任何 Keychain 配置变更（密钥存储配置未经迁移验证不得修改）。
class SceneDelegate: FlutterSceneDelegate {

  private var privacyOverlay: UIView?

  override func sceneWillResignActive(_ scene: UIScene) {
    super.sceneWillResignActive(scene)
    showPrivacyOverlay(in: scene)
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    hidePrivacyOverlay()
  }

  override func sceneDidEnterBackground(_ scene: UIScene) {
    super.sceneDidEnterBackground(scene)
    showPrivacyOverlay(in: scene)
  }

  private func showPrivacyOverlay(in scene: UIScene) {
    guard privacyOverlay == nil,
          let window = (scene as? UIWindowScene)?.windows.first(where: { $0.isKeyWindow })
              ?? (scene as? UIWindowScene)?.windows.first
    else { return }

    let overlay = UIView(frame: window.bounds)
    overlay.backgroundColor = .systemBackground
    overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]

    let label = UILabel()
    label.text = "工具匣"
    label.font = .systemFont(ofSize: 20, weight: .semibold)
    label.textColor = .secondaryLabel
    label.translatesAutoresizingMaskIntoConstraints = false
    overlay.addSubview(label)
    NSLayoutConstraint.activate([
      label.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
      label.centerYAnchor.constraint(equalTo: overlay.centerYAnchor)
    ])

    window.addSubview(overlay)
    privacyOverlay = overlay
  }

  private func hidePrivacyOverlay() {
    privacyOverlay?.removeFromSuperview()
    privacyOverlay = nil
  }
}
