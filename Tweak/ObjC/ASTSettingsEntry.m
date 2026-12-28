#import "ASTSettingsEntry.h"
#import "ASTBridge.h"
#import "ASTConfig.h"
#import "ASTLogger.h"
#import "ASTHookRegistry.h"
#import "ASTOverlay.h"
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <math.h>

// MARK: - Settings row banner

static char kASTSettingsBannerKey;

static BOOL ASTSystemRussian(void) {
    NSString *lang = [NSLocale preferredLanguages].firstObject ?: @"ru";
    return [lang.lowercaseString hasPrefix:@"ru"];
}

@interface ASTSettingsBanner : UIControl
@property (nonatomic, strong) UIVisualEffectView *blur;
@property (nonatomic, strong) UIView *iconBox;
@property (nonatomic, strong) CAGradientLayer *iconGradient;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UIImageView *chevron;
@property (nonatomic, assign) BOOL insetApplied;
@end

@implementation ASTSettingsBanner

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.translatesAutoresizingMaskIntoConstraints = NO;
    self.layer.cornerRadius = 17;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.masksToBounds = YES;
    self.accessibilityIdentifier = @"ru.astolfotok.entry";
    self.accessibilityLabel = @"Astolfotok";

    _blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
    _blur.translatesAutoresizingMaskIntoConstraints = NO;
    _blur.userInteractionEnabled = NO;
    [self addSubview:_blur];
    [NSLayoutConstraint activateConstraints:@[
        [_blur.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [_blur.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [_blur.topAnchor constraintEqualToAnchor:self.topAnchor],
        [_blur.bottomAnchor constraintEqualToAnchor:self.bottomAnchor]
    ]];

    _iconBox = [[UIView alloc] initWithFrame:CGRectZero];
    _iconBox.translatesAutoresizingMaskIntoConstraints = NO;
    _iconBox.layer.cornerRadius = 11;
    _iconBox.layer.cornerCurve = kCACornerCurveContinuous;
    _iconBox.layer.masksToBounds = YES;
    _iconGradient = [CAGradientLayer layer];
    _iconGradient.colors = @[(id)[UIColor colorWithRed:0.95 green:0.42 blue:0.66 alpha:1].CGColor,
                             (id)[UIColor colorWithRed:0.58 green:0.40 blue:0.93 alpha:1].CGColor];
    _iconGradient.startPoint = CGPointMake(0, 0);
    _iconGradient.endPoint = CGPointMake(1, 1);
    [_iconBox.layer addSublayer:_iconGradient];
    _iconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"music.note"]];
    _iconView.translatesAutoresizingMaskIntoConstraints = NO;
    _iconView.tintColor = UIColor.whiteColor;
    _iconView.contentMode = UIViewContentModeScaleAspectFit;
    _iconView.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightBold];
    [_iconBox addSubview:_iconView];
    [self addSubview:_iconBox];

    _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _titleLabel.text = @"Astolfotok";
    _titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    _titleLabel.textColor = UIColor.labelColor;
    [self addSubview:_titleLabel];

    _subtitleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _subtitleLabel.text = ASTSystemRussian() ? @"ТТ-мод, скачивание, темы" : @"TT mod, downloads, themes";
    _subtitleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
    _subtitleLabel.textColor = UIColor.secondaryLabelColor;
    [self addSubview:_subtitleLabel];

    _chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    _chevron.translatesAutoresizingMaskIntoConstraints = NO;
    _chevron.tintColor = UIColor.tertiaryLabelColor;
    _chevron.contentMode = UIViewContentModeScaleAspectFit;
    _chevron.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold];
    [self addSubview:_chevron];

    [NSLayoutConstraint activateConstraints:@[
        [_iconBox.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:12],
        [_iconBox.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [_iconBox.widthAnchor constraintEqualToConstant:36],
        [_iconBox.heightAnchor constraintEqualToConstant:36],
        [_iconView.centerXAnchor constraintEqualToAnchor:_iconBox.centerXAnchor],
        [_iconView.centerYAnchor constraintEqualToAnchor:_iconBox.centerYAnchor],
        [_titleLabel.leadingAnchor constraintEqualToAnchor:_iconBox.trailingAnchor constant:11],
        [_titleLabel.topAnchor constraintEqualToAnchor:self.topAnchor constant:9],
        [_subtitleLabel.leadingAnchor constraintEqualToAnchor:_titleLabel.leadingAnchor],
        [_subtitleLabel.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:1],
        [_subtitleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_chevron.leadingAnchor constant:-8],
        [_chevron.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
        [_chevron.centerYAnchor constraintEqualToAnchor:self.centerYAnchor]
    ]];

    self.highlighted = NO;
    [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _iconGradient.frame = _iconBox.bounds;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [UIView animateWithDuration:0.12 animations:^{
        self.alpha = highlighted ? 0.72 : 1.0;
    }];
}

- (void)tapped {
    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [haptic impactOccurred];
    ASTLog(@"entry: settings row tapped");
    [ASTMenuBridge presentFromTikTok:ASTTopViewController()];
}

@end

static UIScrollView *ASTFirstScrollView(UIView *root, NSInteger depth) {
    if (depth > 4) return nil;
    for (UIView *sub in root.subviews) {
        if ([sub isKindOfClass:UIScrollView.class]) return (UIScrollView *)sub;
        UIScrollView *found = ASTFirstScrollView(sub, depth + 1);
        if (found) return found;
    }
    return nil;
}

static void ASTEnsureSettingsBanner(UIViewController *vc) {
    if (![vc isKindOfClass:UIViewController.class] || !vc.isViewLoaded) return;
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ ASTEnsureSettingsBanner(vc); });
        return;
    }
    UIView *view = vc.view;
    ASTSettingsBanner *banner = objc_getAssociatedObject(vc, &kASTSettingsBannerKey);
    if (!ASTMasterEnabled()) {
        if (banner && banner.superview) [banner removeFromSuperview];
        return;
    }
    if (banner && banner.superview == view) {
        if (!banner.insetApplied) {
            UIScrollView *scroll = ASTFirstScrollView(view, 0);
            if (scroll) {
                UIEdgeInsets inset = scroll.contentInset;
                inset.top += 66;
                scroll.contentInset = inset;
                banner.insetApplied = YES;
            }
        }
        return;
    }
    if (!banner) {
        banner = [[ASTSettingsBanner alloc] initWithFrame:CGRectZero];
        objc_setAssociatedObject(vc, &kASTSettingsBannerKey, banner, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [view addSubview:banner];
    [view bringSubviewToFront:banner];
    [NSLayoutConstraint activateConstraints:@[
        [banner.leadingAnchor constraintEqualToAnchor:view.safeAreaLayoutGuide.leadingAnchor constant:16],
        [banner.trailingAnchor constraintEqualToAnchor:view.safeAreaLayoutGuide.trailingAnchor constant:-16],
        [banner.topAnchor constraintEqualToAnchor:view.safeAreaLayoutGuide.topAnchor constant:8],
        [banner.heightAnchor constraintEqualToConstant:58]
    ]];
    if (!banner.insetApplied) {
        UIScrollView *scroll = ASTFirstScrollView(view, 0);
        if (scroll) {
            UIEdgeInsets inset = scroll.contentInset;
            inset.top += 66;
            scroll.contentInset = inset;
            banner.insetApplied = YES;
        }
    }
    ASTLog(@"entry: banner attached to %@", NSStringFromClass([vc class]));
}

void ASTSettingsBannerRefresh(void) {
    UIViewController *top = ASTTopViewController();
    if (!top) return;
    NSString *name = NSStringFromClass([top class]);
    if ([name containsString:@"Settings"]) ASTEnsureSettingsBanner(top);
}

// MARK: - Settings controller hooks

static NSMutableDictionary *astSettingsLayoutOrig = nil;
static NSMutableDictionary *astSettingsAppearOrig = nil;

static void ast_repl_settingsLayout(id self, SEL _cmd) {
    IMP orig = ASTLoadOrig(astSettingsLayoutOrig, self, _cmd, NO);
    if (orig) ((void (*)(id, SEL))orig)(self, _cmd);
    if ([self isKindOfClass:UIViewController.class]) ASTEnsureSettingsBanner((UIViewController *)self);
}

static void ast_repl_settingsAppear(id self, SEL _cmd, BOOL animated) {
    IMP orig = ASTLoadOrig(astSettingsAppearOrig, self, _cmd, NO);
    if (orig) ((void (*)(id, SEL, BOOL))orig)(self, _cmd, animated);
    if ([self isKindOfClass:UIViewController.class]) ASTEnsureSettingsBanner((UIViewController *)self);
}

// MARK: - Avatar long press

@interface ASTAvatarPressRecognizer : UILongPressGestureRecognizer
@end
@implementation ASTAvatarPressRecognizer
@end

@interface ASTAvatarTarget : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)handle:(UILongPressGestureRecognizer *)g;
@end

@implementation ASTAvatarTarget
+ (instancetype)shared {
    static ASTAvatarTarget *target = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ target = [[ASTAvatarTarget alloc] init]; });
    return target;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    return YES;
}
- (void)handle:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    if (!ASTMasterEnabled() || ASTSafeMode() || !ASTFlag(@"ast.entryAvatar")) return;
    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [haptic impactOccurred];
    ASTLog(@"entry: avatar long press → menu");
    [ASTMenuBridge presentFromTikTok:ASTTopViewController()];
}
@end

static void ASTAttachAvatarGesture(UIView *view) {
    if (![view isKindOfClass:UIView.class]) return;
    for (UIGestureRecognizer *existing in view.gestureRecognizers) {
        if ([existing isKindOfClass:ASTAvatarPressRecognizer.class]) return;
    }
    ASTAvatarPressRecognizer *press = [[ASTAvatarPressRecognizer alloc] initWithTarget:ASTAvatarTarget.shared action:@selector(handle:)];
    press.minimumPressDuration = 0.55;
    press.allowableMovement = 14;
    press.cancelsTouchesInView = NO;
    press.delegate = ASTAvatarTarget.shared;
    view.userInteractionEnabled = YES;
    [view addGestureRecognizer:press];
}

static NSMutableDictionary *astAvatarMoveOrig = nil;
static NSMutableDictionary *astAvatarLayoutOrig = nil;

static void ast_repl_avatarMove(id self, SEL _cmd) {
    IMP orig = ASTLoadOrig(astAvatarMoveOrig, self, _cmd, NO);
    if (orig) ((void (*)(id, SEL))orig)(self, _cmd);
    if ([self isKindOfClass:UIView.class]) ASTAttachAvatarGesture((UIView *)self);
}

static void ast_repl_avatarLayout(id self, SEL _cmd) {
    IMP orig = ASTLoadOrig(astAvatarLayoutOrig, self, _cmd, NO);
    if (orig) ((void (*)(id, SEL))orig)(self, _cmd);
    if ([self isKindOfClass:UIView.class]) ASTAttachAvatarGesture((UIView *)self);
}

// MARK: - Two-finger gestures (UIWindow sendEvent:)

static void (*ast_orig_windowSendEvent)(id, SEL, UIEvent *);
static NSInteger astTouchPeak = 0;
static BOOL astTwoFinger = NO;
static CGPoint astTouchStart = {0, 0};
static CFTimeInterval astTouchStartTime = 0;
static BOOL astSwipeFired = NO;
static CFTimeInterval astDoubleTapUntil = 0;

static void ASTFireGesture(NSString *reason) {
    if (![NSThread isMainThread]) return;
    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [haptic impactOccurred];
    ASTLog(@"gesture: %@", reason);
    [ASTMenuBridge presentFromTikTok:ASTTopViewController()];
}

static void ASTProcessTouchEvent(UIWindow *window, UIEvent *event) {
    if (event.type != UIEventTypeTouches) return;
    if (!ASTMasterEnabled() || ASTSafeMode() || !ASTFlag(@"ast.gestures")) return;
    NSSet<UITouch *> *touches = event.allTouches;
    if (touches.count == 0) {
        astTouchPeak = 0;
        astTwoFinger = NO;
        astSwipeFired = NO;
        return;
    }
    NSInteger active = 0, began = 0, ended = 0;
    CGPoint sum = CGPointZero;
    for (UITouch *touch in touches) {
        CGPoint p = [touch locationInView:window];
        sum.x += p.x;
        sum.y += p.y;
        switch (touch.phase) {
            case UITouchPhaseBegan: began++; active++; break;
            case UITouchPhaseMoved:
            case UITouchPhaseStationary: active++; break;
            case UITouchPhaseEnded: ended++; break;
            default: break;
        }
    }
    if (touches.count > (NSUInteger)astTouchPeak) astTouchPeak = (NSInteger)touches.count;
    CGPoint avg = CGPointMake(sum.x / (CGFloat)touches.count, sum.y / (CGFloat)touches.count);
    CFTimeInterval now = CACurrentMediaTime();
    CGSize size = window.bounds.size;
    if (size.height <= 0 || size.width <= 0) return;

    if (began > 0 && !astTwoFinger && touches.count >= 2) {
        astTwoFinger = YES;
        astSwipeFired = NO;
        astTouchStart = avg;
        astTouchStartTime = now;
        return;
    }
    if (!astTwoFinger) return;
    BOOL topRegion = astTouchStart.y < size.height * 0.30;
    if (active >= 2 && topRegion && !astSwipeFired) {
        CGFloat dx = avg.x - astTouchStart.x;
        CGFloat dy = fabs(avg.y - astTouchStart.y);
        if (dx > 70 && dx > dy * 2.2 && now - astTouchStartTime < 0.7) {
            astSwipeFired = YES;
            astDoubleTapUntil = 0;
            ASTFireGesture(@"two-finger swipe left to right");
            return;
        }
    }
    if (active == 0 && ended > 0) {
        BOOL wasTwo = astTouchPeak >= 2;
        astTwoFinger = NO;
        astTouchPeak = 0;
        if (astSwipeFired) { astSwipeFired = NO; return; }
        if (!wasTwo || !topRegion) return;
        CFTimeInterval duration = now - astTouchStartTime;
        CGFloat moved = hypot(avg.x - astTouchStart.x, avg.y - astTouchStart.y);
        if (duration < 0.42 && moved < 38) {
            if (now <= astDoubleTapUntil) {
                astDoubleTapUntil = 0;
                ASTFireGesture(@"two-finger double tap at top");
            } else {
                astDoubleTapUntil = now + 0.42;
            }
        }
    }
}

static void ast_repl_windowSendEvent(id self, SEL _cmd, UIEvent *event) {
    if (ast_orig_windowSendEvent) ast_orig_windowSendEvent(self, _cmd, event);
    @try {
        if ([self isKindOfClass:UIWindow.class] && ![self isKindOfClass:ASTPassThroughWindow.class]) {
            ASTProcessTouchEvent((UIWindow *)self, event);
        }
    } @catch (__unused NSException *e) {}
}

// MARK: - Init

void ASTSettingsEntryInit(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        astSettingsLayoutOrig = [NSMutableDictionary dictionary];
        astSettingsAppearOrig = [NSMutableDictionary dictionary];
        astAvatarMoveOrig = [NSMutableDictionary dictionary];
        astAvatarLayoutOrig = [NSMutableDictionary dictionary];

        // Settings row: every TTKSettings* controller that implements layout/appear.
        NSMutableOrderedSet<NSString *> *settingsNames = [NSMutableOrderedSet orderedSetWithArray:@[
            @"TTKSettingsViewController", @"TTKSettingsBaseViewController", @"TTKSettingViewController"
        ]];
        [settingsNames addObjectsFromArray:ASTClassNamesContaining(@"TTKSettings")];
        int settingsHooks = 0;
        for (NSString *name in settingsNames) {
            Class cls = ASTClass(name);
            if (!cls) continue;
            BOOL hooked = NO;
            if (ASTSwizzleDynamic(cls, NSSelectorFromString(@"viewDidLayoutSubviews"), (IMP)ast_repl_settingsLayout, astSettingsLayoutOrig, NO)) {
                settingsHooks++;
                hooked = YES;
            }
            if (ASTSwizzleDynamic(cls, NSSelectorFromString(@"viewDidAppear:"), (IMP)ast_repl_settingsAppear, astSettingsAppearOrig, NO)) {
                settingsHooks++;
                hooked = YES;
            }
            if (hooked) ASTLog(@"entry.settings: hooked %@", name);
        }
        if (settingsHooks > 0) ASTHookOK(@"Entry.SettingsRow", [NSString stringWithFormat:@"%d hooks: Astolfotok row in TikTok settings", settingsHooks]);
        else ASTHookMissing(@"Entry.SettingsRow", @"TTKSettingsViewController not found");

        // Avatar long press.
        NSMutableOrderedSet<NSString *> *avatarNames = [NSMutableOrderedSet orderedSetWithArray:@[
            @"TTKAvatarAvatarView", @"TTKCommentAvatarView", @"AWEPlayInteractionUserAvatarView"
        ]];
        [avatarNames addObjectsFromArray:ASTClassNamesContaining(@"TTKAvatar")];
        [avatarNames addObjectsFromArray:ASTClassNamesContaining(@"AWEPlayInteractionUserAvatar")];
        int avatarHooks = 0;
        for (NSString *name in avatarNames) {
            Class cls = ASTClass(name);
            if (!cls) continue;
            BOOL hooked = NO;
            if (ASTSwizzleDynamic(cls, NSSelectorFromString(@"didMoveToWindow"), (IMP)ast_repl_avatarMove, astAvatarMoveOrig, NO)) {
                avatarHooks++;
                hooked = YES;
            }
            if (ASTSwizzleDynamic(cls, NSSelectorFromString(@"layoutSubviews"), (IMP)ast_repl_avatarLayout, astAvatarLayoutOrig, NO)) {
                avatarHooks++;
                hooked = YES;
            }
            if (hooked) ASTLog(@"entry.avatar: hooked %@", name);
        }
        if (avatarHooks > 0) ASTHookOK(@"Entry.AvatarLongPress", [NSString stringWithFormat:@"%d hooks: long press on avatar opens Astolfotok", avatarHooks]);
        else ASTHookMissing(@"Entry.AvatarLongPress", @"TikTok avatar views not found");

        // Two-finger gestures.
        Class windowCls = ASTClass(@"UIWindow");
        if (windowCls && ASTInstallHook(windowCls, NSSelectorFromString(@"sendEvent:"), (IMP)ast_repl_windowSendEvent, (IMP *)&ast_orig_windowSendEvent)) {
            ASTHookOK(@"Entry.Gestures", @"two-finger double tap at top + two-finger swipe right");
        } else {
            ASTHookMissing(@"Entry.Gestures", @"-[UIWindow sendEvent:] not found");
        }
    });
}
