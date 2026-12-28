import SwiftUI
import UIKit
import ObjectiveC

private var astMenuAssociationKey: UInt8 = 0
private var astOverlayHooked = false

struct ASTMenuView: View {
    @ObservedObject var s: Studio
    var body: some View {
        Root()
            .environmentObject(s)
            .preferredColorScheme(s.scheme)
            .onChange(of: s.conf) { value in
                let key = Files.forceSafeKey
                let forced = UserDefaults.standard.bool(forKey: key)
                if forced != value[.safeMode] { UserDefaults.standard.set(value[.safeMode], forKey: key) }
            }
    }
}

struct ASTQuickView: View {
    @ObservedObject var s: Studio
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        QuickSheet()
            .environmentObject(s)
            .onAppear { if !s.menu { s.menu = true } }
            .onChange(of: s.menu) { open in
                if !open { dismiss() }
            }
    }
}

struct ASTTickerSurface: View {
    @ObservedObject var s: Studio
    @AppStorage(TweakConfig.master) private var master = true
    @AppStorage(TweakConfig.tickersOverlay) private var overlayEnabled = true
    @AppStorage(TweakConfig.tickerPlacement) private var placement = 0
    @AppStorage(TweakConfig.lowPowerPause) private var lowPowerPause = true
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var keyboard = false

    private func allowed(feed: Bool) -> Bool {
        if !master || !overlayEnabled || s.conf[.safeMode] { return false }
        if s.conf.ticks.count <= 0 { return false }
        if placement == 3 { return false }
        if placement == 1 && !feed { return false }
        if placement == 2 && feed { return false }
        if lowPower && lowPowerPause { return false }
        if keyboard && !s.conf[.showKeyboard] { return false }
        return true
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 2)) { _ in
            let feed = ASTMenuBridge.isFeedVisible()
            ZStack(alignment: .bottom) {
                Color.clear
                    .allowsHitTesting(false)
                    .ignoresSafeArea()
                if allowed(feed: feed) {
                    Track()
                        .environmentObject(s)
                        .frame(height: CGFloat(s.conf.ticks.size) * 1.4)
                        .padding(.bottom, 26)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .ignoresSafeArea(edges: .bottom)
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("NSProcessInfoPowerStateDidChange"))) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboard = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboard = false
        }
    }
}

@objc(ASTMenuBridge)
final class ASTMenuBridge: NSObject {
    private static var shared: Studio?
    private static var overlayWindow: UIWindow?
    private static var overlayHost: UIHostingController<ASTTickerSurface>?

    static func studio() -> Studio {
        if let shared = shared { return shared }
        let s = Studio()
        if s.conf.onboarding { s.conf.onboarding = false }
        shared = s
        return s
    }

    static func isFeedVisible() -> Bool {
        guard let vc = ASTTopViewController() else { return false }
        let name = String(describing: type(of: vc)).lowercased()
        if name.contains("feed") || name.contains("aweme") || name.contains("videodetail") { return true }
        return false
    }

    private static func topPresented(from host: UIViewController) -> UIViewController {
        var top = host
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        return top
    }

    @objc static func presentFromTikTok(_ vc: UIViewController?) {
        if !Thread.isMainThread {
            DispatchQueue.main.async { presentFromTikTok(vc) }
            return
        }
        guard let host = vc ?? ASTTopViewController() else { return }
        if objc_getAssociatedObject(topPresented(from: host), &astMenuAssociationKey) != nil { return }
        let s = studio()
        let controller = UIHostingController(rootView: ASTMenuView(s: s))
        objc_setAssociatedObject(controller, &astMenuAssociationKey, NSNumber(value: true), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        controller.modalPresentationStyle = .pageSheet
        if let sheet = controller.sheetPresentationController {
            sheet.detents = [.large()]
            sheet.prefersGrabberVisible = true
            sheet.preferredCornerRadius = 28
        }
        host.present(controller, animated: true)
        ASTLogMessage("menu: presented from \(NSStringFromClass(type(of: host)))")
    }

    @objc static func presentQuickFrom(_ vc: UIViewController?) {
        if !Thread.isMainThread {
            DispatchQueue.main.async { presentQuickFrom(vc) }
            return
        }
        let defaults = UserDefaults.standard
        let quickOn = defaults.object(forKey: TweakConfig.fquick) as? Bool ?? (TweakConfig.defaults[TweakConfig.fquick] as? Bool ?? true)
        if !quickOn {
            presentFromTikTok(vc)
            return
        }
        guard let host = vc ?? ASTTopViewController() else { return }
        if objc_getAssociatedObject(topPresented(from: host), &astMenuAssociationKey) != nil { return }
        let s = studio()
        let controller = UIHostingController(rootView: ASTQuickView(s: s))
        controller.view.backgroundColor = .clear
        controller.view.isOpaque = false
        controller.modalPresentationStyle = .overFullScreen
        controller.modalTransitionStyle = .crossDissolve
        objc_setAssociatedObject(controller, &astMenuAssociationKey, NSNumber(value: true), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        host.present(controller, animated: true) { s.menu = true }
        ASTLogMessage("menu: quick sheet presented from \(NSStringFromClass(type(of: host)))")
    }

    @objc static func refreshOverlay() {
        if !Thread.isMainThread {
            DispatchQueue.main.async { refreshOverlay() }
            return
        }
        let s = studio()
        if let host = overlayHost {
            host.rootView = ASTTickerSurface(s: s)
            if let window = overlayWindow { window.isHidden = false }
            return
        }
        let window = ASTMakeOverlayWindow(UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue + 3))
        window.backgroundColor = .clear
        window.isOpaque = false
        let host = UIHostingController(rootView: ASTTickerSurface(s: s))
        host.view.backgroundColor = .clear
        host.view.isOpaque = false
        window.rootViewController = host
        window.isHidden = false
        overlayWindow = window
        overlayHost = host
        if !astOverlayHooked {
            astOverlayHooked = true
            ASTHookOK("TickerOverlay", "pass-through window level +3, SwiftUI Track")
        }
    }
}

func ASTTickerRefresh() {
    ASTMenuBridge.refreshOverlay()
}
