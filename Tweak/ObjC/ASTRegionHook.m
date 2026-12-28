#import "ASTRegionHook.h"
#import "ASTConfig.h"
#import "ASTLogger.h"
#import "ASTHookRegistry.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <UIKit/UIKit.h>
#import <string.h>
#import <CoreTelephony/CTCarrier.h>
#import <CoreTelephony/CTTelephonyNetworkInfo.h>

NSString *const ASTRegionDidChangeNotification = @"ASTRegionDidChangeNotification";

typedef struct {
    const char *code;
    const char *mcc;
    const char *mnc;
    const char *carrier;
    const char *tz;
    int offset;
} ASTRegionRow;

// Keep in sync with RegionTable in core/Sources/AstolfotokCore/Region.swift.
static const ASTRegionRow kASTRegions[] = {
    {"RU", "250", "01", "MTS", "Europe/Moscow", 180},
    {"KZ", "401", "01", "Beeline KZ", "Asia/Almaty", 300},
    {"BY", "257", "01", "A1", "Europe/Minsk", 180},
    {"UA", "255", "01", "Vodafone UA", "Europe/Kyiv", 120},
    {"US", "310", "260", "T-Mobile", "America/New_York", -300},
    {"TR", "286", "01", "Turkcell", "Europe/Istanbul", 180},
    {"DE", "262", "01", "Telekom", "Europe/Berlin", 60},
    {"PL", "260", "01", "Plus", "Europe/Warsaw", 60},
    {"AE", "424", "02", "Etisalat", "Asia/Dubai", 240},
    {"KR", "450", "05", "SK Telecom", "Asia/Seoul", 540},
    {"JP", "440", "10", "NTT Docomo", "Asia/Tokyo", 540},
    {"GB", "234", "15", "Vodafone UK", "Europe/London", 0},
    {"FR", "208", "01", "Orange", "Europe/Paris", 60},
    {"BR", "724", "02", "TIM", "America/Sao_Paulo", -180},
    {"CA", "302", "720", "Rogers", "America/Toronto", -300},
    {"IN", "404", "10", "Airtel", "Asia/Kolkata", 330},
};
static const int kASTRegionRowCount = (int)(sizeof(kASTRegions) / sizeof(kASTRegions[0]));

static NSString *astRealCountry = nil;
static NSString *astRealCarrier = nil;

static const ASTRegionRow *ASTRowForCode(NSString *code) {
    if (![code isKindOfClass:NSString.class] || code.length != 2) return NULL;
    const char *raw = code.uppercaseString.UTF8String;
    if (!raw) return NULL;
    for (int i = 0; i < kASTRegionRowCount; i++) {
        if (strcmp(kASTRegions[i].code, raw) == 0) return &kASTRegions[i];
    }
    return NULL;
}

static const ASTRegionRow *ASTActiveRow(void) {
    if (!ASTMasterEnabled() || !ASTRegionEnabled()) return NULL;
    return ASTRowForCode(ASTRegionCode());
}

static NSString *ASTSpoofCC(void) {
    const ASTRegionRow *row = ASTActiveRow();
    return row ? [NSString stringWithUTF8String:row->code] : nil;
}

static BOOL ASTIsTwoLetters(NSString *value) {
    if (![value isKindOfClass:NSString.class] || value.length != 2) return NO;
    for (NSUInteger i = 0; i < 2; i++) {
        unichar c = [value characterAtIndex:i];
        if (!((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z'))) return NO;
    }
    return YES;
}

NSDictionary<NSString *, id> *ASTRewriteParams(NSDictionary<NSString *, id> *params) {
    if (![params isKindOfClass:NSDictionary.class]) return params ?: @{};
    const ASTRegionRow *row = ASTActiveRow();
    if (!row) return params;
    NSString *cc = [NSString stringWithUTF8String:row->code];
    NSMutableDictionary *out = [params mutableCopy];
    for (id rawKey in params) {
        if (![rawKey isKindOfClass:NSString.class]) continue;
        NSString *key = [(NSString *)rawKey lowercaseString];
        if ([key hasPrefix:@"ast."]) continue;
        if ([key containsString:@"account"] || [key containsString:@"passport"] || [key containsString:@"user_region"] ||
            [key containsString:@"home_region"] || [key containsString:@"device_region"] || [key containsString:@"register_region"]) continue;
        id value = params[rawKey];
        if ([key isEqualToString:@"mcc_mnc"] || [key isEqualToString:@"mccmnc"] || [key isEqualToString:@"mcc_mnc_code"] || [key isEqualToString:@"sim_mcc_mnc"]) {
            out[rawKey] = [NSString stringWithFormat:@"%s%s", row->mcc, row->mnc];
        } else if ([key isEqualToString:@"mcc"]) {
            out[rawKey] = [NSString stringWithUTF8String:row->mcc];
        } else if ([key isEqualToString:@"mnc"]) {
            out[rawKey] = [NSString stringWithUTF8String:row->mnc];
        } else if ([key isEqualToString:@"tz_name"] || [key isEqualToString:@"timezone"] || [key isEqualToString:@"time_zone"]) {
            out[rawKey] = [NSString stringWithUTF8String:row->tz];
        } else if ([key isEqualToString:@"tz_offset"] || [key isEqualToString:@"timezone_offset"]) {
            out[rawKey] = [NSString stringWithFormat:@"%d", row->offset];
        } else if ([key isEqualToString:@"carrier_region"] || [key isEqualToString:@"carrier_region1"] || [key isEqualToString:@"carrier_region2"] ||
                   [key containsString:@"region"] || [key isEqualToString:@"country"] || [key isEqualToString:@"country_code"] ||
                   [key isEqualToString:@"countrycode"] || [key isEqualToString:@"residence"]) {
            if ([value isKindOfClass:NSString.class]) {
                NSString *s = (NSString *)value;
                if (s.length == 0 || ASTIsTwoLetters(s)) out[rawKey] = cc;
            } else if (value == nil || value == [NSNull null]) {
                out[rawKey] = cc;
            }
        }
    }
    return out;
}

static id ASTMaybeRewrite(id value) {
    if ([value isKindOfClass:NSDictionary.class]) return ASTRewriteParams(value);
    if ([value isKindOfClass:NSArray.class]) {
        NSMutableArray *out = [NSMutableArray arrayWithCapacity:[(NSArray *)value count]];
        for (id item in (NSArray *)value) {
            [out addObject:([item isKindOfClass:NSDictionary.class] ? ASTRewriteParams(item) : item)];
        }
        return out;
    }
    return value;
}

static void ASTRewriteMutableDict(NSMutableDictionary *dict) {
    if (![dict isKindOfClass:NSMutableDictionary.class]) return;
    NSDictionary *rewritten = ASTRewriteParams(dict);
    [dict removeAllObjects];
    [dict addEntriesFromDictionary:rewritten];
}

// MARK: - NSLocale

static NSLocale *(*ast_orig_localeCurrent)(id, SEL);
static NSLocale *(*ast_orig_localeAuto)(id, SEL);
static NSString *(*ast_orig_localeCountry)(id, SEL);
static NSString *(*ast_orig_localeRegion)(id, SEL);
static NSString *(*ast_orig_localeIdentifier)(id, SEL);
static NSMutableDictionary *astLocaleObjectOrig = nil;

static NSString *ASTLocaleWithRegion(NSString *ident, NSString *cc) {
    if (![ident isKindOfClass:NSString.class] || !cc.length) return ident;
    NSMutableArray<NSString *> *parts = [[ident componentsSeparatedByString:@"_"] mutableCopy];
    if (parts.count >= 2 && parts.lastObject.length == 2) parts[parts.count - 1] = cc;
    else [parts addObject:cc];
    return [parts componentsJoinedByString:@"_"];
}

static NSLocale *ast_repl_localeCurrent(id self, SEL _cmd) {
    NSLocale *real = ast_orig_localeCurrent ? ast_orig_localeCurrent(self, _cmd) : nil;
    NSString *cc = ASTSpoofCC();
    if (!cc || !real) return real;
    NSString *lang = [real objectForKey:NSLocaleLanguageCode] ?: @"en";
    return [NSLocale localeWithLocaleIdentifier:[NSString stringWithFormat:@"%@_%@", lang, cc]] ?: real;
}
static NSLocale *ast_repl_localeAuto(id self, SEL _cmd) {
    NSLocale *real = ast_orig_localeAuto ? ast_orig_localeAuto(self, _cmd) : nil;
    NSString *cc = ASTSpoofCC();
    if (!cc) return real;
    NSString *lang = real ? ([real objectForKey:NSLocaleLanguageCode] ?: @"en") : @"en";
    return [NSLocale localeWithLocaleIdentifier:[NSString stringWithFormat:@"%@_%@", lang, cc]] ?: real;
}
static NSString *ast_repl_localeCountry(id self, SEL _cmd) {
    NSString *cc = ASTSpoofCC();
    if (cc) return cc;
    return ast_orig_localeCountry ? ast_orig_localeCountry(self, _cmd) : nil;
}
static NSString *ast_repl_localeRegion(id self, SEL _cmd) {
    NSString *cc = ASTSpoofCC();
    if (cc) return cc;
    return ast_orig_localeRegion ? ast_orig_localeRegion(self, _cmd) : nil;
}
static NSString *ast_repl_localeIdentifier(id self, SEL _cmd) {
    NSString *ident = ast_orig_localeIdentifier ? ast_orig_localeIdentifier(self, _cmd) : nil;
    NSString *cc = ASTSpoofCC();
    return cc ? ASTLocaleWithRegion(ident, cc) : ident;
}
static id ast_repl_localeObject(id self, SEL _cmd, id key) {
    IMP orig = ASTLoadOrig(astLocaleObjectOrig, self, _cmd, NO);
    id value = orig ? ((id (*)(id, SEL, id))orig)(self, _cmd, key) : nil;
    NSString *cc = ASTSpoofCC();
    if (!cc) return value;
    if ([key isEqual:NSLocaleCountryCode]) return cc;
    if ([key isEqual:NSLocaleIdentifier] && [value isKindOfClass:NSString.class]) return ASTLocaleWithRegion(value, cc);
    return value;
}

// MARK: - NSTimeZone

static NSTimeZone *(*ast_orig_tzSystem)(id, SEL);
static NSTimeZone *(*ast_orig_tzLocal)(id, SEL);
static NSTimeZone *(*ast_orig_tzDefault)(id, SEL);

static NSTimeZone *ASTSpoofZone(void) {
    const ASTRegionRow *row = ASTActiveRow();
    if (!row) return nil;
    NSTimeZone *zone = [NSTimeZone timeZoneWithName:[NSString stringWithUTF8String:row->tz]];
    return zone ?: [NSTimeZone timeZoneForSecondsFromGMT:row->offset];
}
static NSTimeZone *ast_repl_tzSystem(id self, SEL _cmd) {
    return ASTSpoofZone() ?: (ast_orig_tzSystem ? ast_orig_tzSystem(self, _cmd) : nil);
}
static NSTimeZone *ast_repl_tzLocal(id self, SEL _cmd) {
    return ASTSpoofZone() ?: (ast_orig_tzLocal ? ast_orig_tzLocal(self, _cmd) : nil);
}
static NSTimeZone *ast_repl_tzDefault(id self, SEL _cmd) {
    return ASTSpoofZone() ?: (ast_orig_tzDefault ? ast_orig_tzDefault(self, _cmd) : nil);
}

// MARK: - CTCarrier

static NSString *(*ast_orig_ctMcc)(id, SEL);
static NSString *(*ast_orig_ctMnc)(id, SEL);
static NSString *(*ast_orig_ctIso)(id, SEL);
static void (*ast_orig_ctSetIso)(id, SEL, NSString *);
static NSString *(*ast_orig_ctName)(id, SEL);

static NSString *ast_repl_ctMcc(id self, SEL _cmd) {
    const ASTRegionRow *row = ASTActiveRow();
    if (row) return [NSString stringWithUTF8String:row->mcc];
    return ast_orig_ctMcc ? ast_orig_ctMcc(self, _cmd) : nil;
}
static NSString *ast_repl_ctMnc(id self, SEL _cmd) {
    const ASTRegionRow *row = ASTActiveRow();
    if (row) return [NSString stringWithUTF8String:row->mnc];
    return ast_orig_ctMnc ? ast_orig_ctMnc(self, _cmd) : nil;
}
static NSString *ast_repl_ctIso(id self, SEL _cmd) {
    NSString *cc = ASTSpoofCC();
    if (cc) return cc;
    return ast_orig_ctIso ? ast_orig_ctIso(self, _cmd) : nil;
}
static void ast_repl_ctSetIso(id self, SEL _cmd, NSString *value) {
    NSString *cc = ASTSpoofCC();
    if (ast_orig_ctSetIso) ast_orig_ctSetIso(self, _cmd, cc ?: value);
}
static NSString *ast_repl_ctName(id self, SEL _cmd) {
    const ASTRegionRow *row = ASTActiveRow();
    if (row) return [NSString stringWithUTF8String:row->carrier];
    return ast_orig_ctName ? ast_orig_ctName(self, _cmd) : nil;
}

// MARK: - NSUserDefaults

static id (*ast_orig_udObject)(id, SEL, NSString *);
static void (*ast_orig_udSet)(id, SEL, id, NSString *);

static BOOL ASTDefaultsKeyCandidate(NSString *key) {
    if (![key isKindOfClass:NSString.class] || key.length == 0) return NO;
    NSString *lower = key.lowercaseString;
    if ([lower hasPrefix:@"ast."]) return NO;
    if ([lower containsString:@"account"] || [lower containsString:@"passport"] || [lower containsString:@"login"] ||
        [lower containsString:@"token"] || [lower containsString:@"session"]) return NO;
    if ([lower containsString:@"region"] || [lower containsString:@"country"] || [lower containsString:@"carrier"] ||
        [lower containsString:@"mcc"] || [lower containsString:@"residence"]) return YES;
    return NO;
}

static id ast_repl_udObject(id self, SEL _cmd, NSString *key) {
    id value = ast_orig_udObject ? ast_orig_udObject(self, _cmd, key) : nil;
    if (!value || ![value isKindOfClass:NSString.class] || !ASTDefaultsKeyCandidate(key)) return value;
    if (!ASTActiveRow()) return value;
    NSDictionary *rewritten = ASTRewriteParams(@{key: value});
    id out = rewritten[key];
    return out ?: value;
}
static void ast_repl_udSet(id self, SEL _cmd, id value, NSString *key) {
    id next = value;
    if ([value isKindOfClass:NSString.class] && ASTDefaultsKeyCandidate(key) && ASTActiveRow()) {
        NSDictionary *rewritten = ASTRewriteParams(@{key: value});
        if (rewritten[key]) next = rewritten[key];
    }
    if (ast_orig_udSet) ast_orig_udSet(self, _cmd, next, key);
}

// MARK: - Dynamic helpers (PNS, BDRegion, network common params, AWE models)

static NSMutableDictionary *astDictRewriteOrig = nil;
static NSMutableDictionary *astRegionStringOrig = nil;
static NSMutableDictionary *astFalse0Orig = nil;
static NSMutableDictionary *astFalse1Orig = nil;
static NSMutableDictionary *astCommon0Orig = nil;
static NSMutableDictionary *astCommon1Orig = nil;
static NSMutableDictionary *astCommon2Orig = nil;
static NSMutableDictionary *astCommonClassOrig = nil;

static id ast_repl_dictRewrite(id self, SEL _cmd) {
    IMP orig = ASTLoadOrig(astDictRewriteOrig, self, _cmd, NO);
    id result = orig ? ((id (*)(id, SEL))orig)(self, _cmd) : nil;
    return ASTMaybeRewrite(result);
}
static id ast_repl_pnsHeaders(id self, SEL _cmd) {
    IMP orig = ASTLoadOrig(astDictRewriteOrig, self, _cmd, NO);
    id result = orig ? ((id (*)(id, SEL))orig)(self, _cmd) : nil;
    return ASTMaybeRewrite(result);
}
static id ast_repl_pnsHeaderKey(id self, SEL _cmd, id key) {
    IMP orig = ASTLoadOrig(astDictRewriteOrig, self, _cmd, NO);
    id result = orig ? ((id (*)(id, SEL, id))orig)(self, _cmd, key) : nil;
    NSString *cc = ASTSpoofCC();
    if (!cc) return result;
    if ([key isKindOfClass:NSString.class] && [[(NSString *)key lowercaseString] containsString:@"region"]) return cc;
    if ([result isKindOfClass:NSString.class] && ASTIsTwoLetters(result) && [key isKindOfClass:NSString.class] && [[(NSString *)key lowercaseString] containsString:@"country"]) return cc;
    return result;
}
static id ast_repl_pnsHeaderKeys(id self, SEL _cmd, id keys) {
    IMP orig = ASTLoadOrig(astDictRewriteOrig, self, _cmd, NO);
    id result = orig ? ((id (*)(id, SEL, id))orig)(self, _cmd, keys) : nil;
    return ASTMaybeRewrite(result);
}
static id ast_repl_regionString(id self, SEL _cmd) {
    NSString *cc = ASTSpoofCC();
    if (cc) return cc;
    IMP orig = ASTLoadOrig(astRegionStringOrig, self, _cmd, NO);
    return orig ? ((id (*)(id, SEL))orig)(self, _cmd) : nil;
}
static BOOL ast_repl_false0(id self, SEL _cmd) {
    if (ASTActiveRow()) return NO;
    IMP orig = ASTLoadOrig(astFalse0Orig, self, _cmd, NO);
    return orig ? ((BOOL (*)(id, SEL))orig)(self, _cmd) : NO;
}
static BOOL ast_repl_false1(id self, SEL _cmd, id arg) {
    if (ASTActiveRow()) return NO;
    IMP orig = ASTLoadOrig(astFalse1Orig, self, _cmd, NO);
    return orig ? ((BOOL (*)(id, SEL, id))orig)(self, _cmd, arg) : NO;
}
static id ast_repl_common0(id self, SEL _cmd) {
    IMP orig = ASTLoadOrig(astCommon0Orig, self, _cmd, NO);
    id result = orig ? ((id (*)(id, SEL))orig)(self, _cmd) : nil;
    return ASTMaybeRewrite(result);
}
static id ast_repl_common1(id self, SEL _cmd, id arg) {
    IMP orig = ASTLoadOrig(astCommon1Orig, self, _cmd, NO);
    id result = orig ? ((id (*)(id, SEL, id))orig)(self, _cmd, arg) : nil;
    return ASTMaybeRewrite(result);
}
static id ast_repl_common2(id self, SEL _cmd, id arg, NSInteger level) {
    IMP orig = ASTLoadOrig(astCommon2Orig, self, _cmd, NO);
    id result = orig ? ((id (*)(id, SEL, id, NSInteger))orig)(self, _cmd, arg, level) : nil;
    return ASTMaybeRewrite(result);
}
static id ast_repl_commonClass0(id self, SEL _cmd) {
    IMP orig = ASTLoadOrig(astCommonClassOrig, self, _cmd, NO);
    id result = orig ? ((id (*)(id, SEL))orig)(self, _cmd) : nil;
    return ASTMaybeRewrite(result);
}

static int ASTSwizzleNamedList(NSArray<NSString *> *classes, NSArray<NSString *> *selectors, IMP replacement, NSMutableDictionary *map, BOOL classMethod, NSString *logTag) {
    int count = 0;
    for (NSString *clsName in classes) {
        Class cls = ASTClass(clsName);
        if (!cls) continue;
        for (NSString *selName in selectors) {
            SEL sel = NSSelectorFromString(selName);
            if (ASTSwizzleDynamic(cls, sel, replacement, map, classMethod)) {
                count++;
                ASTLog(@"%@: hooked %@ %@", logTag, classMethod ? @"+" : @"-", [NSString stringWithFormat:@"%@ %@", clsName, selName]);
            }
        }
    }
    return count;
}

// MARK: - Public API

NSArray<NSDictionary<NSString *, id> *> *ASTRegionRows(void) {
    NSMutableArray *rows = [NSMutableArray arrayWithCapacity:kASTRegionRowCount];
    for (int i = 0; i < kASTRegionRowCount; i++) {
        [rows addObject:@{
            @"code": [NSString stringWithUTF8String:kASTRegions[i].code],
            @"mcc": [NSString stringWithUTF8String:kASTRegions[i].mcc],
            @"mnc": [NSString stringWithUTF8String:kASTRegions[i].mnc],
            @"carrier": [NSString stringWithUTF8String:kASTRegions[i].carrier],
            @"tz": [NSString stringWithUTF8String:kASTRegions[i].tz],
            @"offset": @(kASTRegions[i].offset)
        }];
    }
    return rows;
}

NSString *ASTRegionActiveCode(void) {
    const ASTRegionRow *row = ASTActiveRow();
    return row ? [NSString stringWithUTF8String:row->code] : nil;
}

NSString *ASTRealCountry(void) {
    return astRealCountry ?: @"US";
}

void ASTRegionApply(NSString *code) {
    NSString *upper = [code isKindOfClass:NSString.class] ? code.uppercaseString : @"AUTO";
    if (![upper isEqualToString:@"AUTO"] && !ASTRowForCode(upper)) upper = @"AUTO";
    ASTSetObject(upper, @"ast.regionCode");
    if (![upper isEqualToString:@"AUTO"]) ASTSetObject(@YES, @"ast.regionEnabled");
    [[NSNotificationCenter defaultCenter] postNotificationName:ASTRegionDidChangeNotification object:nil];
    ASTLog(@"region: selected %@, active %@", upper, ASTRegionActiveCode() ?: @"off");
}

NSInteger ASTRegionResetCache(void) {
    NSInteger cleared = 0;
    NSUserDefaults *defaults = ASTDefaults();
    NSArray<NSString *> *explicitKeys = @[
        @"region_cache", @"cached_region", @"TTRegionCache", @"regionCache", @"current_region_cache",
        @"PNSRegionCache", @"BDRegionCache", @"server_region", @"region_info", @"regionInfo",
        @"geo_region", @"region_config", @"aweme_region_cache", @"content_region_cache",
        @"select_region", @"user_region_cache", @"region_decision", @"cached_country", @"geo_cache"
    ];
    NSDictionary *all = [defaults dictionaryRepresentation];
    for (id rawKey in all.allKeys) {
        if (![rawKey isKindOfClass:NSString.class]) continue;
        NSString *key = (NSString *)rawKey;
        NSString *lower = key.lowercaseString;
        if ([lower hasPrefix:@"ast."]) continue;
        if ([lower containsString:@"account"] || [lower containsString:@"passport"] || [lower containsString:@"login"] ||
            [lower containsString:@"token"] || [lower containsString:@"session"] || [lower containsString:@"uid"]) continue;
        BOOL match = NO;
        for (NSString *candidate in explicitKeys) {
            if ([candidate.lowercaseString isEqualToString:lower]) { match = YES; break; }
        }
        NSString *compact = [[lower stringByReplacingOccurrencesOfString:@"_" withString:@""] stringByReplacingOccurrencesOfString:@"-" withString:@""];
        if (!match && ([compact containsString:@"regioncache"] || [compact containsString:@"cachedregion"] ||
                       [compact isEqualToString:@"regioninfo"] || [compact isEqualToString:@"regionconfig"])) match = YES;
        if (match) {
            [defaults removeObjectForKey:key];
            cleared++;
        }
    }
    NSArray<NSString *> *cacheDirs = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES);
    NSString *cacheDir = cacheDirs.firstObject;
    if (cacheDir.length) {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSArray<NSString *> *files = [fm contentsOfDirectoryAtPath:cacheDir error:nil] ?: @[];
        for (NSString *name in files) {
            NSString *lower = name.lowercaseString;
            BOOL suffixOK = [lower hasSuffix:@".plist"] || [lower hasSuffix:@".json"] || [lower hasSuffix:@".db"] ||
                            [lower hasSuffix:@".cache"] || [lower hasSuffix:@".sqlite"];
            if (!suffixOK) continue;
            if (!([lower containsString:@"region"] || [lower containsString:@"geo"])) continue;
            if ([lower containsString:@"account"] || [lower containsString:@"passport"]) continue;
            if ([fm removeItemAtPath:[cacheDir stringByAppendingPathComponent:name] error:nil]) cleared++;
        }
    }
    [defaults synchronize];
    ASTLog(@"region: cache cleared, removed %ld", (long)cleared);
    [[NSNotificationCenter defaultCenter] postNotificationName:ASTRegionDidChangeNotification object:nil];
    return cleared;
}

void ASTRegionInit(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        ASTEnsureDirs();
        if (!astDictRewriteOrig) astDictRewriteOrig = [NSMutableDictionary dictionary];
        if (!astRegionStringOrig) astRegionStringOrig = [NSMutableDictionary dictionary];
        if (!astFalse0Orig) astFalse0Orig = [NSMutableDictionary dictionary];
        if (!astFalse1Orig) astFalse1Orig = [NSMutableDictionary dictionary];
        if (!astCommon0Orig) astCommon0Orig = [NSMutableDictionary dictionary];
        if (!astCommon1Orig) astCommon1Orig = [NSMutableDictionary dictionary];
        if (!astCommon2Orig) astCommon2Orig = [NSMutableDictionary dictionary];
        if (!astCommonClassOrig) astCommonClassOrig = [NSMutableDictionary dictionary];

        @try {
            NSString *real = [[[NSLocale currentLocale] countryCode] uppercaseString];
            astRealCountry = (real.length == 2 ? real : @"US");
            NSLocale *autoupdating = [NSLocale autoupdatingCurrentLocale];
            (void)autoupdating;
        } @catch (__unused NSException *e) { astRealCountry = @"US"; }
        ASTLog(@"region: init, real=%@ selected=%@ active=%@", astRealCountry, ASTRegionCode(), ASTRegionActiveCode() ?: @"off");

        // NSLocale
        int localeOK = 0, localeTotal = 6;
        if (ASTInstallClassHook(ASTClass(@"NSLocale"), NSSelectorFromString(@"currentLocale"), (IMP)ast_repl_localeCurrent, (IMP *)&ast_orig_localeCurrent)) localeOK++;
        if (ASTInstallClassHook(ASTClass(@"NSLocale"), NSSelectorFromString(@"autoupdatingCurrentLocale"), (IMP)ast_repl_localeAuto, (IMP *)&ast_orig_localeAuto)) localeOK++;
        if (ASTInstallHook(ASTClass(@"NSLocale"), NSSelectorFromString(@"countryCode"), (IMP)ast_repl_localeCountry, (IMP *)&ast_orig_localeCountry)) localeOK++;
        if (ASTInstallHook(ASTClass(@"NSLocale"), NSSelectorFromString(@"regionCode"), (IMP)ast_repl_localeRegion, (IMP *)&ast_orig_localeRegion)) localeOK++;
        if (ASTInstallHook(ASTClass(@"NSLocale"), NSSelectorFromString(@"localeIdentifier"), (IMP)ast_repl_localeIdentifier, (IMP *)&ast_orig_localeIdentifier)) localeOK++;
        if (!astLocaleObjectOrig) astLocaleObjectOrig = [NSMutableDictionary dictionary];
        int localeObjOK = 0;
        for (NSString *clsName in @[@"NSLocale", @"__NSCFLocale"]) {
            if (ASTSwizzleDynamic(ASTClass(clsName), NSSelectorFromString(@"objectForKey:"), (IMP)ast_repl_localeObject, astLocaleObjectOrig, NO)) localeObjOK++;
        }
        if (localeObjOK > 0) localeOK++;
        if (localeOK > 0) ASTHookRecord(@"Region.NSLocale", localeOK >= localeTotal ? ASTHookStateInstalled : ASTHookStateMissing, [NSString stringWithFormat:@"%d/%d: currentLocale, autoupdatingCurrentLocale, countryCode, regionCode, localeIdentifier, objectForKey:", localeOK, localeTotal]);
        else ASTHookMissing(@"Region.NSLocale", @"NSLocale methods not found");

        // NSTimeZone
        int tzOK = 0;
        if (ASTInstallClassHook(ASTClass(@"NSTimeZone"), NSSelectorFromString(@"systemTimeZone"), (IMP)ast_repl_tzSystem, (IMP *)&ast_orig_tzSystem)) tzOK++;
        if (ASTInstallClassHook(ASTClass(@"NSTimeZone"), NSSelectorFromString(@"localTimeZone"), (IMP)ast_repl_tzLocal, (IMP *)&ast_orig_tzLocal)) tzOK++;
        if (ASTInstallClassHook(ASTClass(@"NSTimeZone"), NSSelectorFromString(@"defaultTimeZone"), (IMP)ast_repl_tzDefault, (IMP *)&ast_orig_tzDefault)) tzOK++;
        if (tzOK > 0) ASTHookOK(@"Region.NSTimeZone", [NSString stringWithFormat:@"%d: systemTimeZone, localTimeZone, defaultTimeZone", tzOK]);
        else ASTHookMissing(@"Region.NSTimeZone", @"NSTimeZone methods not found");

        // CTCarrier
        int ctOK = 0, ctTotal = 5;
        Class carrierClass = ASTClass(@"CTCarrier");
        if (carrierClass) {
            if (ASTInstallHook(carrierClass, NSSelectorFromString(@"mobileCountryCode"), (IMP)ast_repl_ctMcc, (IMP *)&ast_orig_ctMcc)) ctOK++;
            if (ASTInstallHook(carrierClass, NSSelectorFromString(@"mobileNetworkCode"), (IMP)ast_repl_ctMnc, (IMP *)&ast_orig_ctMnc)) ctOK++;
            if (ASTInstallHook(carrierClass, NSSelectorFromString(@"isoCountryCode"), (IMP)ast_repl_ctIso, (IMP *)&ast_orig_ctIso)) ctOK++;
            if (ASTInstallHook(carrierClass, NSSelectorFromString(@"setIsoCountryCode:"), (IMP)ast_repl_ctSetIso, (IMP *)&ast_orig_ctSetIso)) ctOK++;
            if (ASTInstallHook(carrierClass, NSSelectorFromString(@"carrierName"), (IMP)ast_repl_ctName, (IMP *)&ast_orig_ctName)) ctOK++;
        }
        if (ctOK > 0) ASTHookOK(@"Region.CTCarrier", [NSString stringWithFormat:@"%d/%d: mobileCountryCode, mobileNetworkCode, isoCountryCode, setIsoCountryCode:, carrierName", ctOK, ctTotal]);
        else ASTHookMissing(@"Region.CTCarrier", @"CoreTelephony CTCarrier unavailable");

        // NSUserDefaults
        int udOK = 0;
        Class defaultsClass = ASTClass(@"NSUserDefaults");
        if (ASTInstallHook(defaultsClass, NSSelectorFromString(@"objectForKey:"), (IMP)ast_repl_udObject, (IMP *)&ast_orig_udObject)) udOK++;
        if (ASTInstallHook(defaultsClass, NSSelectorFromString(@"setObject:forKey:"), (IMP)ast_repl_udSet, (IMP *)&ast_orig_udSet)) udOK++;
        if (udOK > 0) ASTHookOK(@"Region.NSUserDefaults", [NSString stringWithFormat:@"%d: objectForKey:, setObject:forKey:", udOK]);
        else ASTHookMissing(@"Region.NSUserDefaults", @"NSUserDefaults methods not found");

        // PNS region SDK (Swift classes are looked up by mangled name fragments)
        NSMutableArray<NSString *> *pnsClasses = [NSMutableArray array];
        [pnsClasses addObjectsFromArray:ASTClassNamesContaining(@"PNSRegion")];
        [pnsClasses addObjectsFromArray:ASTClassNamesContaining(@"PNSPrivacyData")];
        int pnsOK = 0;
        pnsOK += ASTSwizzleNamedList(pnsClasses, @[@"getTTNetHeaders"], (IMP)ast_repl_pnsHeaders, astDictRewriteOrig, NO, @"region.pns");
        pnsOK += ASTSwizzleNamedList(pnsClasses, @[@"getHeaderWithKey:"], (IMP)ast_repl_pnsHeaderKey, astDictRewriteOrig, NO, @"region.pns");
        pnsOK += ASTSwizzleNamedList(pnsClasses, @[@"getHeadersWithKeys:"], (IMP)ast_repl_pnsHeaderKeys, astDictRewriteOrig, NO, @"region.pns");
        if (pnsOK > 0) ASTHookRecord(@"Region.PNSRegionSDK", ASTHookStateInstalled, [NSString stringWithFormat:@"%d hooks: getTTNetHeaders, getHeaderWithKey:, getHeadersWithKeys:", pnsOK]);
        else ASTHookMissing(@"Region.PNSRegionSDK", @"PNSRegionSDK classes not found");

        // BDRegion
        NSArray<NSString *> *bdClasses = ASTClassNamesContaining(@"BDRegion");
        int bdOK = 0;
        bdOK += ASTSwizzleNamedList(bdClasses, @[@"_deviceRegionParamsDict"], (IMP)ast_repl_dictRewrite, astDictRewriteOrig, NO, @"region.bd");
        bdOK += ASTSwizzleNamedList(bdClasses, @[@"countryCode", @"regionCode", @"country", @"region"], (IMP)ast_repl_regionString, astRegionStringOrig, NO, @"region.bd");
        if (bdOK > 0) ASTHookOK(@"Region.BDRegion", [NSString stringWithFormat:@"%d hooks across %lu classes", bdOK, (unsigned long)bdClasses.count]);
        else ASTHookMissing(@"Region.BDRegion", @"BDRegion classes not found");

        // Network common params across every class that implements them directly
        int commonOK = 0;
        @try {
            int classCount = objc_getClassList(NULL, 0);
            if (classCount > 0) {
                Class *classes = (Class *)malloc(sizeof(Class) * (size_t)classCount);
                if (classes) {
                    classCount = objc_getClassList(classes, classCount);
                    for (int i = 0; i < classCount; i++) {
                        Class cls = classes[i];
                        if (!cls) continue;
                        const char *rawName = class_getName(cls);
                        if (!rawName || rawName[0] == '_') continue;
                        NSString *name = [NSString stringWithUTF8String:rawName];
                        if (![name containsString:@"AWE"] && ![name containsString:@"TTNet"] && ![name containsString:@"Network"] && ![name containsString:@"CommonParam"] && ![name containsString:@"TTK"]) continue;
                        if (ASTSwizzleDynamic(cls, NSSelectorFromString(@"commonParams"), (IMP)ast_repl_common0, astCommon0Orig, NO)) { commonOK++; ASTLog(@"region.params: -[%@ commonParams]", name); }
                        if (ASTSwizzleDynamic(cls, NSSelectorFromString(@"pickCommonParams:"), (IMP)ast_repl_common1, astCommon1Orig, NO)) { commonOK++; ASTLog(@"region.params: -[%@ pickCommonParams:]", name); }
                        if (ASTSwizzleDynamic(cls, NSSelectorFromString(@"pickCommonParams:commonParamLevel:"), (IMP)ast_repl_common2, astCommon2Orig, NO)) { commonOK++; ASTLog(@"region.params: -[%@ pickCommonParams:commonParamLevel:]", name); }
                        if (ASTSwizzleDynamic(cls, NSSelectorFromString(@"p_customedParameter:"), (IMP)ast_repl_common1, astCommon1Orig, NO)) { commonOK++; ASTLog(@"region.params: -[%@ p_customedParameter:]", name); }
                        if (ASTSwizzleDynamic(cls, NSSelectorFromString(@"pickCommonParams"), (IMP)ast_repl_common0, astCommon0Orig, NO)) { commonOK++; ASTLog(@"region.params: -[%@ pickCommonParams]", name); }
                        if (ASTSwizzleDynamic(cls, NSSelectorFromString(@"commonParams"), (IMP)ast_repl_commonClass0, astCommonClassOrig, YES)) { commonOK++; ASTLog(@"region.params: +[%@ commonParams]", name); }
                    }
                    free(classes);
                }
            }
        } @catch (__unused NSException *e) {}
        if (commonOK > 0) ASTHookOK(@"Region.NetworkParams", [NSString stringWithFormat:@"%d hooks: commonParams, pickCommonParams*, p_customedParameter:", commonOK]);
        else ASTHookMissing(@"Region.NetworkParams", @"common parameter classes not found");

        // Aweme / user region fields
        int modelOK = 0;
        NSMutableArray<NSString *> *modelClasses = [NSMutableArray array];
        [modelClasses addObjectsFromArray:ASTClassNamesContaining(@"AWEAwemeModel")];
        [modelClasses addObjectsFromArray:ASTClassNamesContaining(@"AWEUserModel")];
        modelOK += ASTSwizzleNamedList(modelClasses, @[@"region"], (IMP)ast_repl_regionString, astRegionStringOrig, NO, @"region.model");
        if (modelOK > 0) ASTHookOK(@"Region.Models", [NSString stringWithFormat:@"%d: AWEAwemeModel.region, AWEUserModel.region", modelOK]);
        else ASTHookMissing(@"Region.Models", @"AWEAwemeModel/AWEUserModel region getters not found");

        // Geo gates
        int gateOK = 0;
        gateOK += ASTSwizzleNamedList(@[@"AWEAwemeStatusModel"], @[@"isProhibited"], (IMP)ast_repl_false0, astFalse0Orig, NO, @"region.gate");
        gateOK += ASTSwizzleNamedList(@[@"AWEUserModel"], @[@"isGeoBlockedProfile"], (IMP)ast_repl_false0, astFalse0Orig, NO, @"region.gate");
        gateOK += ASTSwizzleNamedList(@[@"AWEUserDetailHelper"], @[@"isGeoBlocked:"], (IMP)ast_repl_false1, astFalse1Orig, YES, @"region.gate");
        if (gateOK > 0) ASTHookOK(@"Region.GeoGates", [NSString stringWithFormat:@"%d: isProhibited, isGeoBlockedProfile, isGeoBlocked:", gateOK]);
        else ASTHookMissing(@"Region.GeoGates", @"geo gate methods not found");
    });
}
