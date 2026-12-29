#import "ASTConfig.h"

NSString *const ASTDefaultsNotification = @"ASTDefaultsNotification";

NSUserDefaults *ASTDefaults(void) {
    return [NSUserDefaults standardUserDefaults];
}

void ASTRegisterDefaults(void) {
    NSDictionary *defaults = @{
        @"ast.enabled": @YES, @"ast.regionEnabled": @YES, @"ast.regionCode": @"RU",
        @"ast.downloadsEnabled": @YES, @"ast.noWatermark": @YES, @"ast.askQuality": @NO,
        @"ast.quality": @0, @"ast.savePhotos": @YES, @"ast.saveFiles": @YES,
        @"ast.metadata": @NO, @"ast.logoStamp": @NO, @"ast.concurrent": @2,
        @"ast.fab": @YES, @"ast.entryAvatar": @YES, @"ast.gestures": @YES,
        @"ast.quickSheet": @YES, @"ast.fabEdge": @1, @"ast.fabY": @0.62,
        @"ast.tickersOverlay": @YES, @"ast.tickerPlacement": @0, @"ast.lowPowerPause": @YES,
        @"ast.safeModeForced": @NO, @"ast.starts": @0, @"ast.extraBundles": @[],
        @"ast.feedSpeed": @1.0, @"ast.hideAds": @NO, @"ast.cleanFeed": @NO,
        @"ast.invisible": @NO, @"ast.noTelemetry": @NO, @"ast.noUpdates": @NO,
        @"ast.avatarHQ": @YES
    };
    [ASTDefaults() registerDefaults:defaults];
}

void ASTEnsureDirs(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *root = ASTDocumentsDir();
    for (NSString *sub in @[@"", @"Downloads", @"Logs", @"Avatars", @"Stickers/My", @"Themes", @"Exports"]) {
        NSString *path = sub.length ? [root stringByAppendingPathComponent:sub] : root;
        [fm createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:nil];
    }
}

NSString *ASTDocumentsDir(void) {
    NSArray<NSString *> *dirs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *base = dirs.firstObject ?: NSTemporaryDirectory();
    return [base stringByAppendingPathComponent:@"Astolfotok"];
}
NSString *ASTDownloadsDir(void) { return [ASTDocumentsDir() stringByAppendingPathComponent:@"Downloads"]; }
NSString *ASTLogDir(void) { return [ASTDocumentsDir() stringByAppendingPathComponent:@"Logs"]; }

NSString *ASTDateStamp(void) {
    static NSDateFormatter *fmt = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        fmt = [[NSDateFormatter alloc] init];
        fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        fmt.dateFormat = @"yyyy-MM-dd";
    });
    return [fmt stringFromDate:[NSDate date]];
}

BOOL ASTMasterEnabled(void) { return [ASTDefaults() boolForKey:@"ast.enabled"]; }
BOOL ASTSafeMode(void) { return [ASTDefaults() boolForKey:@"ast.safeModeForced"]; }
BOOL ASTRegionEnabled(void) { return [ASTDefaults() boolForKey:@"ast.regionEnabled"]; }
NSString *ASTRegionCode(void) { return ASTString(@"ast.regionCode", @"RU"); }
BOOL ASTDownloadsEnabled(void) { return [ASTDefaults() boolForKey:@"ast.downloadsEnabled"]; }
BOOL ASTNoWatermark(void) { return [ASTDefaults() boolForKey:@"ast.noWatermark"]; }
BOOL ASTAskQuality(void) { return [ASTDefaults() boolForKey:@"ast.askQuality"]; }
NSInteger ASTQuality(void) { return ASTInteger(@"ast.quality", 0); }
BOOL ASTSavePhotos(void) { return [ASTDefaults() boolForKey:@"ast.savePhotos"]; }
BOOL ASTSaveFiles(void) { return [ASTDefaults() boolForKey:@"ast.saveFiles"]; }
BOOL ASTWriteMetadata(void) { return [ASTDefaults() boolForKey:@"ast.metadata"]; }
BOOL ASTLogoStamp(void) { return [ASTDefaults() boolForKey:@"ast.logoStamp"]; }
NSInteger ASTConcurrent(void) {
    NSInteger n = ASTInteger(@"ast.concurrent", 2);
    if (n < 1) n = 1;
    if (n > 3) n = 3;
    return n;
}

BOOL ASTFlag(NSString *key) { return key.length ? [ASTDefaults() boolForKey:key] : NO; }
double ASTDouble(NSString *key, double fallback) {
    id v = key.length ? [ASTDefaults() objectForKey:key] : nil;
    if ([v isKindOfClass:NSNumber.class]) return [(NSNumber *)v doubleValue];
    return fallback;
}
NSInteger ASTInteger(NSString *key, NSInteger fallback) {
    id v = key.length ? [ASTDefaults() objectForKey:key] : nil;
    if ([v isKindOfClass:NSNumber.class]) return [(NSNumber *)v integerValue];
    return fallback;
}
NSString *ASTString(NSString *key, NSString *fallback) {
    id v = key.length ? [ASTDefaults() objectForKey:key] : nil;
    if ([v isKindOfClass:NSString.class]) return (NSString *)v;
    return fallback;
}
void ASTSetObject(id value, NSString *key) {
    if (!key.length) return;
    if (value) [ASTDefaults() setObject:value forKey:key];
    else [ASTDefaults() removeObjectForKey:key];
    [[NSNotificationCenter defaultCenter] postNotificationName:ASTDefaultsNotification object:nil];
}

static BOOL ASTBundleMatches(NSString *bundleID, NSArray *allowed) {
    for (id item in allowed) {
        if (![item isKindOfClass:NSString.class]) continue;
        NSString *candidate = (NSString *)item;
        if (candidate.length == 0) continue;
        if ([bundleID isEqualToString:candidate]) return YES;
        // Sideloadly's automatic bundle ID appends ".<TeamID>" to the IPA bundle ID.
        if ([bundleID hasPrefix:[candidate stringByAppendingString:@"."]]) return YES;
    }
    return NO;
}

BOOL ASTBundleAllowed(NSString *bundleID) {
    if (![bundleID isKindOfClass:NSString.class] || bundleID.length == 0) return NO;
    NSArray<NSString *> *standard = @[@"com.zhiliaoapp.musically", @"com.ss.iphone.ugc.Ame", @"com.zhiliaoapp.musically.tiktok", @"com.astolfotok.tiktok"];
    if (ASTBundleMatches(bundleID, standard)) return YES;
    id extra = [ASTDefaults() objectForKey:@"ast.extraBundles"];
    if ([extra isKindOfClass:NSArray.class] && ASTBundleMatches(bundleID, (NSArray *)extra)) return YES;
    return NO;
}
