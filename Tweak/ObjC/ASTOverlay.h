#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Window that lets touches through to TikTok unless the hit view (or one of its
// ancestors) carries tag 0xA57 (interactive overlay controls such as the FAB)
// or is a SwiftUI SpriteView (mascot sprites in the ticker overlay).
@interface ASTPassThroughWindow : UIWindow
@end

UIWindowScene * _Nullable ASTActiveWindowScene(void);
UIWindow *ASTMakeOverlayWindow(UIWindowLevel level);
UIViewController * _Nullable ASTTopViewController(void);

NS_ASSUME_NONNULL_END
