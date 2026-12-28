#import "ASTOverlay.h"

static const NSInteger kASTInteractiveTag = 0xA57;

@implementation ASTPassThroughWindow

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (!hit || hit == self || hit == self.rootViewController.view) return nil;
    UIView *cursor = hit;
    while (cursor) {
        if (cursor.tag == kASTInteractiveTag) return hit;
        // Mascot sprites only return YES from point(inside:) on the sprite itself,
        // so allowing SpriteView keeps petting working without blocking TikTok.
        NSString *cls = NSStringFromClass([cursor class]);
        if ([cls containsString:@"SpriteView"]) return hit;
        if (cursor == self) break;
        cursor = cursor.superview;
    }
    return nil;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return YES;
}

@end

UIWindowScene *ASTActiveWindowScene(void) {
    UIWindowScene *fallback = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        if (windowScene.activationState == UISceneActivationStateForegroundActive) return windowScene;
        if (!fallback) fallback = windowScene;
    }
    return fallback;
}

UIWindow *ASTMakeOverlayWindow(UIWindowLevel level) {
    UIWindowScene *scene = ASTActiveWindowScene();
    ASTPassThroughWindow *window = nil;
    if (scene) {
        window = [[ASTPassThroughWindow alloc] initWithWindowScene:scene];
    } else {
        window = [[ASTPassThroughWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    }
    window.windowLevel = level;
    window.backgroundColor = [UIColor clearColor];
    window.opaque = NO;
    UIViewController *root = [[UIViewController alloc] init];
    root.view.backgroundColor = [UIColor clearColor];
    window.rootViewController = root;
    window.hidden = NO;
    return window;
}

UIViewController *ASTTopViewController(void) {
    UIWindow *window = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        UIWindowScene *ws = (UIWindowScene *)scene;
        for (UIWindow *w in ws.windows) {
            if (w.hidden || w.windowLevel < UIWindowLevelNormal) continue;
            if ([w isKindOfClass:ASTPassThroughWindow.class]) continue;
            if (w.isKeyWindow) { window = w; break; }
            if (!window || w.windowLevel < window.windowLevel) window = w;
        }
        if (window.isKeyWindow) break;
    }
    UIViewController *vc = window.rootViewController;
    if (!vc) {
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) continue;
            UIWindowScene *ws = (UIWindowScene *)scene;
            for (UIWindow *w in ws.windows) {
                if ([w isKindOfClass:ASTPassThroughWindow.class] || w.hidden) continue;
                if (w.rootViewController && w.windowLevel >= UIWindowLevelNormal) { vc = w.rootViewController; break; }
            }
            if (vc) break;
        }
    }
    while (vc.presentedViewController && !vc.presentedViewController.isBeingDismissed) vc = vc.presentedViewController;
    if ([vc isKindOfClass:UINavigationController.class]) {
        UINavigationController *nav = (UINavigationController *)vc;
        if (nav.visibleViewController) vc = nav.visibleViewController;
    }
    if ([vc isKindOfClass:UITabBarController.class]) {
        UITabBarController *tab = (UITabBarController *)vc;
        if (tab.selectedViewController) vc = tab.selectedViewController;
    }
    return vc;
}
