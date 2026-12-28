#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "ASTEntry.h"
#import "ASTBridge.h"
#import "ASTConfig.h"
#import "ASTLogger.h"
#import "ASTHookRegistry.h"
#import "ASTRegionHook.h"
#import "ASTDownloader.h"
#import "ASTDownloadHook.h"
#import "ASTSettingsEntry.h"
#import "ASTFloatingButton.h"
#import "ASTTickerOverlay.h"
#import "ASTOverlay.h"

void ASTOpenMenu(void) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ ASTOpenMenu(); });
        return;
    }
    [ASTMenuBridge presentFromTikTok:ASTTopViewController()];
}

void ASTOpenQuick(void) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ ASTOpenQuick(); });
        return;
    }
    [ASTMenuBridge presentQuickFrom:ASTTopViewController()];
}

static void ASTRunHookGroup(NSString *name, NSString *failureKey, dispatch_block_t block) {
    @try {
        block();
    } @catch (NSException *exception) {
        ASTHookRecord(failureKey ?: name, ASTHookStateFailed, exception.reason ?: exception.name);
        ASTLog(@"engine: %@ failed: %@", name, exception.reason ?: exception.name);
    }
}

static void ASTBootstrap(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        @autoreleasepool {
            NSString *bundle = NSBundle.mainBundle.bundleIdentifier;
            if (!ASTBundleAllowed(bundle)) return;
            ASTEnsureDirs();
            NSUserDefaults *defaults = ASTDefaults();

            // Crash guard: two starts without a clean session turn safe mode on.
            NSInteger starts = [defaults integerForKey:@"ast.starts"] + 1;
            [defaults setInteger:starts forKey:@"ast.starts"];
            if (starts >= 2) {
                [defaults setBool:YES forKey:@"ast.safeModeForced"];
                ASTLog(@"engine: crash guard triggered after %ld starts", (long)starts);
            }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [defaults setInteger:0 forKey:@"ast.starts"];
                ASTLog(@"engine: clean session mark");
            });

            BOOL safe = ASTSafeMode();
            ASTLog(@"engine: bootstrap in %@ · v1.0.0 · start #%ld · %@ · region=%@",
                   bundle, (long)starts, safe ? @"SAFE MODE" : @"active", ASTRegionCode());
            ASTHookRecord(@"Core.Engine", ASTHookStateInstalled,
                          [NSString stringWithFormat:@"v1.0.0 · %@ · %@", bundle, safe ? @"safe mode" : @"active"]);

            if (!safe) {
                ASTRunHookGroup(@"Region", @"Region.NSLocale", ^{ ASTRegionInit(); });
                ASTRunHookGroup(@"Downloads", @"Download.Gates", ^{ ASTDownloadInit(); });
            } else {
                ASTHookRecord(@"Region.NSLocale", ASTHookStateDisabled, @"safe mode: region hooks skipped");
                ASTHookRecord(@"Region.NSTimeZone", ASTHookStateDisabled, @"safe mode");
                ASTHookRecord(@"Region.CTCarrier", ASTHookStateDisabled, @"safe mode");
                ASTHookRecord(@"Region.NSUserDefaults", ASTHookStateDisabled, @"safe mode");
                ASTHookRecord(@"Region.PNSRegionSDK", ASTHookStateDisabled, @"safe mode");
                ASTHookRecord(@"Region.BDRegion", ASTHookStateDisabled, @"safe mode");
                ASTHookRecord(@"Region.NetworkParams", ASTHookStateDisabled, @"safe mode");
                ASTHookRecord(@"Region.Models", ASTHookStateDisabled, @"safe mode");
                ASTHookRecord(@"Region.GeoGates", ASTHookStateDisabled, @"safe mode");
                ASTHookRecord(@"Download.ShareSheet", ASTHookStateDisabled, @"safe mode");
                ASTHookRecord(@"Download.Gates", ASTHookStateDisabled, @"safe mode");
            }
            ASTRunHookGroup(@"SettingsEntry", @"Entry.SettingsRow", ^{ ASTSettingsEntryInit(); });
            ASTRunHookGroup(@"FloatingButton", @"Entry.FloatingButton", ^{ ASTFloatingButtonInit(); });
            ASTRunHookGroup(@"TickerOverlay", @"TickerOverlay", ^{ ASTTickerOverlayInit(); });

            [[NSNotificationCenter defaultCenter] addObserverForName:ASTDefaultsNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
                ASTTickerOverlayRefresh();
                ASTSettingsBannerRefresh();
            }];
            ASTLog(@"engine: bootstrap done, hooks=%lu", (unsigned long)ASTHookList().count);
        }
    });
}

__attribute__((constructor)) static void ASTTweakConstructor(void) {
    @autoreleasepool {
        ASTRegisterDefaults();
        NSString *bundle = NSBundle.mainBundle.bundleIdentifier;
        if (!ASTBundleAllowed(bundle)) return;
        if ([NSBundle.mainBundle.bundlePath hasSuffix:@".appex"]) return;
        // Wait for the app to finish launching so every TikTok class is registered.
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
            ASTBootstrap();
        }];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            ASTBootstrap();
        });
    }
}
