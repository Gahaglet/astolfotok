#import "ASTFloatingButton.h"
#import "ASTBridge.h"
#import "ASTConfig.h"
#import "ASTLogger.h"
#import "ASTHookRegistry.h"
#import "ASTOverlay.h"
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

static const NSInteger kASTFabInteractiveTag = 0xA57;

@interface ASTFabRootViewController : UIViewController
@end

@interface ASTFloatingButton : UIButton
@property (nonatomic, strong) CAGradientLayer *gradient;
@end

@implementation ASTFloatingButton
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _gradient = [CAGradientLayer layer];
    _gradient.colors = @[(id)[UIColor colorWithRed:0.95 green:0.42 blue:0.66 alpha:1].CGColor,
                         (id)[UIColor colorWithRed:0.58 green:0.40 blue:0.93 alpha:1].CGColor];
    _gradient.startPoint = CGPointMake(0, 0);
    _gradient.endPoint = CGPointMake(1, 1);
    _gradient.cornerRadius = 24;
    [self.layer insertSublayer:_gradient atIndex:0];
    self.layer.cornerRadius = 24;
    self.layer.shadowColor = UIColor.blackColor.CGColor;
    self.layer.shadowOpacity = 0.28;
    self.layer.shadowRadius = 8;
    self.layer.shadowOffset = CGSizeMake(0, 3);
    self.clipsToBounds = NO;
    self.tag = kASTFabInteractiveTag;
    self.accessibilityLabel = @"Astolfotok";
    self.accessibilityIdentifier = @"ru.astolfotok.fab";
    [self setImage:[UIImage systemImageNamed:@"music.note"] forState:UIControlStateNormal];
    self.tintColor = UIColor.whiteColor;
    self.imageView.contentMode = UIViewContentModeScaleAspectFit;
    [self setPreferredSymbolConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightBold]
                         forImageInState:UIControlStateNormal];
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    self.gradient.frame = self.bounds;
    self.layer.shadowPath = [UIBezierPath bezierPathWithOvalInRect:self.bounds].CGPath;
}
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    // Keep the 48pt visual button easy to grab without a huge invisible area.
    return CGRectContainsPoint(CGRectInset(self.bounds, -6, -6), point);
}
@end

static ASTPassThroughWindow *astFabWindow = nil;
static ASTFloatingButton *astFabButton = nil;
static BOOL astFabReady = NO;

static void ASTPositionFab(BOOL animated) {
    if (!astFabButton || !astFabButton.superview) return;
    UIView *host = astFabButton.superview;
    CGFloat width = host.bounds.size.width, height = host.bounds.size.height;
    if (width <= 0 || height <= 0) return;
    CGFloat side = 48.0, margin = 10.0;
    CGFloat safeTop = host.safeAreaInsets.top, safeBottom = host.safeAreaInsets.bottom;
    CGFloat fraction = ASTDouble(@"ast.fabY", 0.62);
    if (!(fraction >= 0.1 && fraction <= 0.92)) fraction = 0.62;
    NSInteger edge = ASTInteger(@"ast.fabEdge", 1);
    CGFloat x = edge == 0 ? margin + side / 2 : width - margin - side / 2;
    CGFloat y = safeTop + (height - safeTop - safeBottom) * fraction;
    y = MAX(safeTop + side / 2 + 6, MIN(height - safeBottom - side / 2 - 6, y));
    void (^apply)(void) = ^{ astFabButton.center = CGPointMake(x, y); };
    if (animated) [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:apply completion:nil];
    else apply();
}

@implementation ASTFabRootViewController
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    ASTPositionFab(NO);
}
@end

@interface ASTFloatingController : NSObject
+ (instancetype)shared;
- (void)refresh;
- (void)tapped;
- (void)pressed;
- (void)released;
- (void)longPressed:(UILongPressGestureRecognizer *)g;
- (void)panned:(UIPanGestureRecognizer *)g;
@end

@implementation ASTFloatingController
+ (instancetype)shared {
    static ASTFloatingController *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [[ASTFloatingController alloc] init]; });
    return shared;
}

- (void)refresh {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self refresh]; });
        return;
    }
    BOOL shouldShow = ASTMasterEnabled() && ASTFlag(@"ast.fab") && !ASTSafeMode();
    if (!shouldShow) {
        if (astFabWindow) astFabWindow.hidden = YES;
        return;
    }
    if (!astFabWindow) {
        astFabWindow = (ASTPassThroughWindow *)ASTMakeOverlayWindow(UIWindowLevelNormal + 2);
        astFabWindow.backgroundColor = [UIColor clearColor];
        ASTFabRootViewController *root = [[ASTFabRootViewController alloc] init];
        root.view.backgroundColor = [UIColor clearColor];
        astFabWindow.rootViewController = root;
        astFabButton = [[ASTFloatingButton alloc] initWithFrame:CGRectMake(0, 0, 48, 48)];
        [root.view addSubview:astFabButton];
        [astFabButton addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
        [astFabButton addTarget:self action:@selector(pressed) forControlEvents:UIControlEventTouchDown];
        [astFabButton addTarget:self action:@selector(released) forControlEvents:(UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit)];
        UILongPressGestureRecognizer *longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPressed:)];
        longPress.minimumPressDuration = 0.5;
        [astFabButton addGestureRecognizer:longPress];
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
        pan.maximumNumberOfTouches = 1;
        [astFabButton addGestureRecognizer:pan];
    }
    astFabWindow.hidden = NO;
    if (astFabButton.superview && astFabButton.superview.bounds.size.width > 0) ASTPositionFab(NO);
    if (!astFabReady) {
        astFabReady = YES;
        ASTHookOK(@"Entry.FloatingButton", @"48pt draggable FAB in pass-through window");
    }
}

- (void)pressed {
    [UIView animateWithDuration:0.1 animations:^{
        if (astFabButton) astFabButton.transform = CGAffineTransformMakeScale(0.9, 0.9);
    }];
}

- (void)released {
    [UIView animateWithDuration:0.14 animations:^{
        if (astFabButton) astFabButton.transform = CGAffineTransformIdentity;
    }];
}

- (void)tapped {
    [self refresh];
    ASTLog(@"entry: FAB tapped");
    [ASTMenuBridge presentFromTikTok:ASTTopViewController()];
}

- (void)longPressed:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [haptic impactOccurred];
    ASTLog(@"entry: FAB long press");
    if (ASTFlag(@"ast.quickSheet")) [ASTMenuBridge presentQuickFrom:ASTTopViewController()];
    else [ASTMenuBridge presentFromTikTok:ASTTopViewController()];
}

- (void)panned:(UIPanGestureRecognizer *)g {
    if (!astFabButton || !astFabButton.superview) return;
    UIView *host = astFabButton.superview;
    if (g.state == UIGestureRecognizerStateChanged) {
        CGPoint translation = [g translationInView:host];
        CGPoint center = astFabButton.center;
        center.x += translation.x;
        center.y += translation.y;
        CGFloat side = 48.0, half = side / 2, margin = 6.0;
        center.x = MAX(half + margin, MIN(host.bounds.size.width - half - margin, center.x));
        CGFloat top = host.safeAreaInsets.top + half + margin;
        CGFloat bottom = host.bounds.size.height - host.safeAreaInsets.bottom - half - margin;
        center.y = MAX(top, MIN(bottom, center.y));
        astFabButton.center = center;
        [g setTranslation:CGPointZero inView:host];
    } else if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        CGFloat width = host.bounds.size.width, height = MAX(host.bounds.size.height, 1);
        NSInteger edge = astFabButton.center.x > width / 2 ? 1 : 0;
        double fraction = astFabButton.center.y / height;
        fraction = MAX(0.1, MIN(0.92, fraction));
        ASTSetObject(@(edge), @"ast.fabEdge");
        ASTSetObject(@(fraction), @"ast.fabY");
        ASTPositionFab(YES);
        ASTLog(@"entry: FAB moved to %@ %.2f", edge == 0 ? @"left" : @"right", fraction);
    }
}
@end

void ASTFloatingButtonRefresh(void) {
    [[ASTFloatingController shared] refresh];
}

void ASTFloatingButtonInit(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [[NSNotificationCenter defaultCenter] addObserverForName:ASTDefaultsNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
            ASTFloatingButtonRefresh();
        }];
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
            ASTFloatingButtonRefresh();
        }];
        [[NSNotificationCenter defaultCenter] addObserverForName:UIWindowDidBecomeKeyNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
            ASTFloatingButtonRefresh();
        }];
        dispatch_async(dispatch_get_main_queue(), ^{ ASTFloatingButtonRefresh(); });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            ASTFloatingButtonRefresh();
        });
    });
}
