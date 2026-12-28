#import "ASTTickerOverlay.h"
#import "ASTBridge.h"
#import "ASTConfig.h"
#import "ASTLogger.h"

void ASTTickerOverlayRefresh(void) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ ASTTickerOverlayRefresh(); });
        return;
    }
    if (!ASTMasterEnabled()) return;
    if ([ASTMenuBridge respondsToSelector:@selector(refreshOverlay)]) {
        [ASTMenuBridge refreshOverlay];
    }
}

void ASTTickerOverlayInit(void) {
    ASTTickerOverlayRefresh();
}
