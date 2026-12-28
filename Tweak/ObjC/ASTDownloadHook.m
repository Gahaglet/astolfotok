#import "ASTDownloadHook.h"
#import "ASTDownloader.h"
#import "ASTConfig.h"
#import "ASTLogger.h"
#import "ASTHookRegistry.h"
#import "ASTOverlay.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <UIKit/UIKit.h>
#import <Photos/Photos.h>

// MARK: - Safe extraction helpers

static id ASTKV(id obj, NSString *key) {
    if (!obj || !key.length) return nil;
    @try {
        id value = [obj valueForKey:key];
        if (value == [NSNull null]) return nil;
        return value;
    } @catch (__unused NSException *e) {
        return nil;
    }
}

static NSString *ASTURLString(id model) {
    if ([model isKindOfClass:NSString.class]) {
        NSString *s = (NSString *)model;
        return [s hasPrefix:@"http"] ? s : nil;
    }
    if ([model isKindOfClass:NSArray.class]) {
        for (id item in (NSArray *)model) {
            NSString *s = ASTURLString(item);
            if (s) return s;
        }
        return nil;
    }
    if (!model) return nil;
    for (NSString *key in @[@"URLList", @"urlList", @"originURLList", @"url", @"originURL", @"downloadURL", @"uri"]) {
        id v = ASTKV(model, key);
        NSString *s = ASTURLString(v);
        if (s) return s;
    }
    return nil;
}

static NSString *ASTURLForKeys(id model, NSArray<NSString *> *keys) {
    if (!model) return nil;
    for (NSString *key in keys) {
        NSString *s = ASTURLString(ASTKV(model, key));
        if (s) return s;
    }
    return nil;
}

static BOOL ASTIsWatermarkedURL(NSString *url) {
    if (![url isKindOfClass:NSString.class]) return NO;
    NSString *lower = url.lowercaseString;
    NSRange q = [lower rangeOfString:@"?"];
    NSString *path = q.location == NSNotFound ? lower : [lower substringToIndex:q.location];
    if ([path containsString:@"watermark"] || [path containsString:@"water_mark"]) return YES;
    if (q.location == NSNotFound) return NO;
    NSString *query = [lower substringFromIndex:q.location + 1];
    for (NSString *pair in [query componentsSeparatedByString:@"&"]) {
        NSArray<NSString *> *kv = [pair componentsSeparatedByString:@"="];
        NSString *key = kv.firstObject ?: @"";
        NSString *value = kv.count > 1 ? kv[1] : @"1";
        BOOL off = [value isEqualToString:@"0"] || [value isEqualToString:@"false"] || [value isEqualToString:@"no"];
        if (([key isEqualToString:@"watermark"] || [key isEqualToString:@"water_mark"] || [key isEqualToString:@"with_watermark"] ||
             [key isEqualToString:@"has_watermark"] || [key isEqualToString:@"watermark_type"] || [key isEqualToString:@"is_watermark"] ||
             [key isEqualToString:@"wm"] || [key isEqualToString:@"logo"]) && !off) return YES;
    }
    return NO;
}

static NSString *ASTCleanURL(NSString *raw) {
    if (![raw isKindOfClass:NSString.class] || raw.length == 0) return nil;
    NSString *trimmed = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (![trimmed hasPrefix:@"http"]) return nil;
    if (!ASTNoWatermark()) {
        return ASTIsWatermarkedURL(trimmed) ? nil : trimmed;
    }
    NSURLComponents *components = [NSURLComponents componentsWithString:trimmed];
    if (!components) return nil;
    NSSet<NSString *> *noisy = [NSSet setWithArray:@[@"watermark", @"wm", @"logo", @"with_watermark", @"has_watermark", @"water_mark", @"watermark_type", @"is_watermark"]];
    if (components.queryItems.count) {
        NSMutableArray<NSURLQueryItem *> *kept = [NSMutableArray array];
        for (NSURLQueryItem *item in components.queryItems) {
            if (![noisy containsObject:item.name.lowercaseString]) [kept addObject:item];
        }
        components.queryItems = kept.count ? kept : nil;
    }
    NSString *clean = components.string;
    if (clean.length == 0 || ASTIsWatermarkedURL(clean)) return nil;
    return clean;
}

static NSString *ASTSafePart(NSString *raw, NSString *fallback, NSUInteger limit) {
    if (![raw isKindOfClass:NSString.class]) return fallback;
    NSMutableString *out = [NSMutableString string];
    for (NSUInteger i = 0; i < raw.length && out.length < limit; i++) {
        unichar c = [raw characterAtIndex:i];
        if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '.' || c == '_' || c == '-') {
            [out appendFormat:@"%C", c];
        }
    }
    return out.length ? out : fallback;
}

static NSString *ASTExtFromURL(NSString *url, NSString *fallback) {
    NSString *ext = [NSURL URLWithString:url].path.pathExtension.lowercaseString;
    static NSSet<NSString *> *known = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        known = [NSSet setWithArray:@[@"mp4", @"m4v", @"mov", @"webm", @"jpg", @"jpeg", @"png", @"webp", @"gif", @"heic"]];
    });
    if (ext.length && [known containsObject:ext]) return ext;
    return fallback;
}

static NSInteger ASTGearHeight(NSString *gear) {
    if (![gear isKindOfClass:NSString.class]) return 0;
    NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
    NSArray<NSString *> *chunks = [gear.lowercaseString componentsSeparatedByCharactersInSet:[digits invertedSet]];
    NSSet<NSNumber *> *known = [NSSet setWithArray:@[@240, @360, @480, @540, @576, @720, @1080, @1440, @2160]];
    for (NSString *chunk in chunks) {
        if (chunk.length == 0) continue;
        NSInteger value = chunk.integerValue;
        if ([known containsObject:@(value)]) return value;
    }
    return 0;
}

// MARK: - Model parsing

static NSInteger ASTAwemeHeightForRung(id model, id video) {
    id h = ASTKV(model, @"height");
    if ([h isKindOfClass:NSNumber.class] && [h integerValue] > 0) return [h integerValue];
    NSString *gear = ASTKV(model, @"gearName");
    NSInteger fromGear = ASTGearHeight(gear);
    if (fromGear > 0) return fromGear;
    id vh = ASTKV(video, @"height");
    if ([vh isKindOfClass:NSNumber.class] && [vh integerValue] > 0) return [vh integerValue];
    return 0;
}

static NSArray<NSDictionary *> *ASTVideoRungs(id aweme) {
    NSMutableArray<NSDictionary *> *rungs = [NSMutableArray array];
    id video = ASTKV(aweme, @"video");
    if (!video) return rungs;
    id models = ASTKV(video, @"bitrateModels");
    if ([models isKindOfClass:NSArray.class]) {
        for (id m in (NSArray *)models) {
            NSString *url = ASTURLForKeys(m, @[@"playAddr", @"playAddrList", @"playApi", @"playAddrH264", @"url"]);
            if (!url) url = ASTURLString(ASTKV(m, @"playAddr"));
            if (!url) continue;
            NSInteger height = ASTAwemeHeightForRung(m, video);
            id bitrateValue = ASTKV(m, @"bitrate");
            NSInteger bitrate = [bitrateValue isKindOfClass:NSNumber.class] ? [bitrateValue integerValue] : 0;
            NSString *codec = @"h264";
            id isH265 = ASTKV(m, @"isH265");
            if ([isH265 isKindOfClass:NSNumber.class] && [isH265 boolValue]) codec = @"h265";
            id codecType = ASTKV(m, @"codecType") ?: ASTKV(m, @"codec");
            if ([codecType isKindOfClass:NSNumber.class] && [codecType integerValue] == 2) codec = @"h265";
            if ([codecType isKindOfClass:NSString.class]) {
                NSString *codecText = [(NSString *)codecType lowercaseString];
                if ([codecText containsString:@"265"] || [codecText containsString:@"hevc"]) codec = @"h265";
            }
            [rungs addObject:@{@"url": url, @"height": @(height), @"bitrate": @(bitrate), @"codec": codec}];
        }
    }
    NSArray<NSString *> *fallbackKeys = @[@"downloadNoWatermarkURL", @"playAddr", @"playAddrH264", @"downloadAddr"];
    for (NSString *key in fallbackKeys) {
        NSString *url = ASTURLForKeys(video, @[key]);
        if (url) {
            NSInteger height = ASTAwemeHeightForRung(@{}, video);
            [rungs addObject:@{@"url": url, @"height": @(height > 0 ? height : 1080), @"bitrate": @0, @"codec": @"h264", @"fallback": @YES}];
        }
        url = ASTURLForKeys(aweme, @[key]);
        if (url) [rungs addObject:@{@"url": url, @"height": @1080, @"bitrate": @0, @"codec": @"h264", @"fallback": @YES}];
    }
    return rungs;
}

static NSArray<NSDictionary *> *ASTUsableRungs(id aweme) {
    NSMutableArray<NSDictionary *> *out = [NSMutableArray array];
    for (NSDictionary *rung in ASTVideoRungs(aweme)) {
        NSString *url = ASTCleanURL(rung[@"url"]);
        if (!url) continue;
        if ([rung[@"height"] integerValue] <= 0) continue;
        NSMutableDictionary *copy = [rung mutableCopy];
        copy[@"url"] = url;
        [out addObject:copy];
    }
    return out;
}

static NSArray<NSNumber *> *ASTHeights(NSArray<NSDictionary *> *rungs) {
    NSMutableSet<NSNumber *> *heights = [NSMutableSet set];
    for (NSDictionary *r in rungs) {
        NSInteger h = [r[@"height"] integerValue];
        if (h > 0) [heights addObject:@(h)];
    }
    return [[heights allObjects] sortedArrayUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
        return [b compare:a];
    }];
}

static NSDictionary *ASTPickRung(NSArray<NSDictionary *> *rungs, NSInteger quality) {
    if (rungs.count == 0) return nil;
    NSMutableArray<NSDictionary *> *h264 = [NSMutableArray array];
    for (NSDictionary *r in rungs) if (![r[@"codec"] isEqualToString:@"h265"]) [h264 addObject:r];
    NSArray<NSDictionary *> *pool = h264.count ? h264 : rungs;
    NSInteger cap = quality == 0 ? NSIntegerMax : quality;
    NSDictionary *best = nil;
    for (NSDictionary *r in pool) {
        NSInteger height = [r[@"height"] integerValue];
        if (height > cap) continue;
        NSInteger bitrate = [r[@"bitrate"] integerValue];
        if (!best) { best = r; continue; }
        NSInteger bestBitrate = [best[@"bitrate"] integerValue];
        NSInteger bestHeight = [best[@"height"] integerValue];
        if (bitrate > bestBitrate || (bitrate == bestBitrate && height > bestHeight)) best = r;
    }
    if (best) return best;
    for (NSDictionary *r in pool) {
        if (!best) { best = r; continue; }
        NSInteger height = [r[@"height"] integerValue], bestHeight = [best[@"height"] integerValue];
        NSInteger bitrate = [r[@"bitrate"] integerValue], bestBitrate = [best[@"bitrate"] integerValue];
        if (height < bestHeight || (height == bestHeight && bitrate < bestBitrate)) best = r;
    }
    return best;
}

static NSString *ASTImageURL(id image) {
    if (!image) return nil;
    for (NSString *key in @[@"originURLList", @"downloadURLList", @"URLList", @"urlList", @"originURL", @"downloadURL", @"url", @"uri"]) {
        NSString *s = ASTURLString(ASTKV(image, key));
        if (s) return s;
    }
    return ASTURLString(image);
}

static id ASTMusic(id aweme) {
    id music = ASTKV(aweme, @"music");
    if (!music) music = ASTKV(aweme, @"musicInfo");
    return music;
}

static NSString *ASTMusicID(id aweme) {
    id music = ASTMusic(aweme);
    for (NSString *key in @[@"idStr", @"id_str", @"musicId", @"mid", @"id"]) {
        id v = ASTKV(music, key);
        if ([v isKindOfClass:NSString.class] && [(NSString *)v length]) return v;
        if ([v isKindOfClass:NSNumber.class]) return [(NSNumber *)v stringValue];
    }
    return @"0";
}

static NSArray<NSDictionary *> *ASTSoundStreams(id aweme) {
    NSMutableArray<NSDictionary *> *out = [NSMutableArray array];
    id video = ASTKV(aweme, @"video");
    id models = ASTKV(video, @"audioBitrateModels");
    if ([models isKindOfClass:NSArray.class]) {
        for (id m in (NSArray *)models) {
            id meta = ASTKV(m, @"audioMeta");
            id bitrateValue = ASTKV(meta, @"bitrate") ?: ASTKV(m, @"bitrate");
            double bitrate = [bitrateValue isKindOfClass:NSNumber.class] ? [bitrateValue doubleValue] : 0;
            NSString *url = nil;
            id map = ASTKV(meta, @"urlMap") ?: ASTKV(m, @"urlMap");
            if ([map isKindOfClass:NSDictionary.class]) {
                for (NSString *key in @[@"main_url", @"mainUrl", @"backup_url", @"backupUrl", @"fallback_url"]) {
                    id u = map[key];
                    if ([u isKindOfClass:NSString.class] && [(NSString *)u hasPrefix:@"http"]) { url = u; break; }
                }
            }
            if (!url) url = ASTURLString(m);
            if (url) [out addObject:@{@"bitrate": @(bitrate), @"url": url}];
        }
    }
    [out sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"bitrate"] compare:a[@"bitrate"]];
    }];
    return out;
}

static NSString *ASTAudioURL(id aweme) {
    for (NSDictionary *stream in ASTSoundStreams(aweme)) {
        NSString *url = ASTCleanURL(stream[@"url"]);
        if (url) return url;
    }
    id music = ASTMusic(aweme);
    for (NSString *key in @[@"playURL", @"playUrl", @"url", @"audioURL"]) {
        NSString *url = ASTCleanURL(ASTURLString(ASTKV(music, key)));
        if (url) return url;
    }
    return nil;
}

static NSString *ASTCoverURL(id aweme) {
    id music = ASTMusic(aweme);
    for (NSString *key in @[@"coverLarge", @"coverMedium", @"coverThumb", @"coverOriginal", @"cover"]) {
        NSString *url = ASTCleanURL(ASTURLString(ASTKV(music, key)));
        if (url) return url;
    }
    return nil;
}

// MARK: - Public download entry

BOOL ASTDownloadAweme(id aweme, NSInteger quality, NSString *preferredKind) {
    if (!aweme) return NO;
    if (!ASTMasterEnabled() || !ASTDownloadsEnabled()) return NO;
    ASTEnsureDirs();
    NSString *nickRaw = ASTKV(ASTKV(aweme, @"author"), @"uniqueId");
    if (![nickRaw isKindOfClass:NSString.class] || nickRaw.length == 0) nickRaw = ASTKV(ASTKV(aweme, @"author"), @"shortId");
    if (![nickRaw isKindOfClass:NSString.class] || nickRaw.length == 0) nickRaw = @"tiktok";
    nickRaw = [nickRaw stringByReplacingOccurrencesOfString:@"@" withString:@""];
    NSString *nick = ASTSafePart(nickRaw, @"tiktok", 40);
    id rawID = ASTKV(aweme, @"awemeId") ?: ASTKV(aweme, @"aweme_id") ?: ASTKV(aweme, @"groupId");
    NSString *idRaw = [rawID isKindOfClass:NSString.class] ? rawID : ([rawID isKindOfClass:NSNumber.class] ? [rawID stringValue] : @"0");
    NSString *awemeID = ASTSafePart(idRaw, @"0", 48);
    NSString *date = ASTDateStamp();
    id descValue = ASTKV(aweme, @"desc");
    NSString *desc = [descValue isKindOfClass:NSString.class] ? descValue : @"";
    NSString *postURL = [NSString stringWithFormat:@"https://www.tiktok.com/@%@/video/%@", nick, awemeID];
    NSMutableDictionary *meta = [NSMutableDictionary dictionaryWithDictionary:@{
        @"id": awemeID, @"author": nick, @"caption": desc, @"date": date, @"url": postURL,
        @"noWatermark": @(ASTNoWatermark()), @"logoStamp": @(ASTLogoStamp())
    }];
    id images = ASTKV(aweme, @"images");
    BOOL hasImages = [images isKindOfClass:NSArray.class] && [(NSArray *)images count] > 0;
    quality = quality == 1080 || quality == 720 || quality == 480 ? quality : 0;
    NSString *kind = preferredKind;
    if (![kind isKindOfClass:NSString.class] || kind.length == 0) kind = hasImages ? @"photos" : @"video";

    if ([kind isEqualToString:@"photos"]) {
        if (!hasImages) { ASTHudMessage(@"Astolfotok · в этом посте нет фото"); return NO; }
        NSArray *list = (NSArray *)images;
        NSInteger count = (NSInteger)list.count, queued = 0;
        for (NSUInteger i = 0; i < list.count; i++) {
            NSString *url = ASTCleanURL(ASTImageURL(list[i]));
            if (!url) continue;
            NSString *ext = ASTExtFromURL(url, @"jpg");
            NSString *suffix = count > 1 ? [NSString stringWithFormat:@"_%lu", (unsigned long)(i + 1)] : @"";
            NSString *name = [NSString stringWithFormat:@"@%@_%@_%@%@.%@", nick, date, awemeID, suffix, ext];
            NSMutableDictionary *m = [meta mutableCopy];
            m[@"index"] = @(i + 1); m[@"count"] = @(count);
            [ASTDownloadManager.shared enqueueURL:url filename:name kind:@"photo" subtitle:[@"@" stringByAppendingString:nick] metadata:(ASTWriteMetadata() ? m : nil) title:desc];
            queued++;
        }
        ASTHudMessage(queued > 0 ? [NSString stringWithFormat:@"Astolfotok · фото: %ld", (long)queued] : @"Astolfotok · ссылки на фото не найдены");
        return queued > 0;
    }
    if ([kind isEqualToString:@"audio"]) {
        NSString *url = ASTAudioURL(aweme);
        if (!url) { ASTHudMessage(@"Astolfotok · звук не найден"); return NO; }
        NSString *mid = ASTSafePart(ASTMusicID(aweme), @"0", 48);
        NSString *name = [NSString stringWithFormat:@"@%@_звук_%@.m4a", nick, mid];
        NSMutableDictionary *m = [meta mutableCopy];
        m[@"musicId"] = mid; m[@"audioUrl"] = url;
        [ASTDownloadManager.shared enqueueURL:url filename:name kind:@"audio" subtitle:@"Звук" metadata:(ASTWriteMetadata() ? m : nil) title:desc];
        ASTHudMessage([NSString stringWithFormat:@"Astolfotok · звук: %@", name]);
        return YES;
    }
    if ([kind isEqualToString:@"cover"]) {
        NSString *url = ASTCoverURL(aweme);
        if (!url) { ASTHudMessage(@"Astolfotok · обложка не найдена"); return NO; }
        NSString *mid = ASTSafePart(ASTMusicID(aweme), @"0", 48);
        NSString *name = [NSString stringWithFormat:@"@%@_звук_%@.%@", nick, mid, ASTExtFromURL(url, @"jpg")];
        NSMutableDictionary *m = [meta mutableCopy];
        m[@"musicId"] = mid; m[@"coverUrl"] = url;
        [ASTDownloadManager.shared enqueueURL:url filename:name kind:@"cover" subtitle:@"Обложка звука" metadata:(ASTWriteMetadata() ? m : nil) title:desc];
        ASTHudMessage([NSString stringWithFormat:@"Astolfotok · обложка: %@", name]);
        return YES;
    }
    NSArray<NSDictionary *> *rungs = ASTUsableRungs(aweme);
    NSDictionary *pick = ASTPickRung(rungs, quality);
    if (!pick) { ASTHudMessage(@"Astolfotok · ссылка на видео не найдена"); return NO; }
    NSString *url = pick[@"url"];
    NSString *ext = ASTExtFromURL(url, @"mp4");
    NSString *name = [NSString stringWithFormat:@"@%@_%@_%@.%@", nick, date, awemeID, ext];
    NSMutableDictionary *m = [meta mutableCopy];
    m[@"quality"] = pick[@"height"]; m[@"bitrate"] = pick[@"bitrate"]; m[@"videoUrl"] = url;
    [ASTDownloadManager.shared enqueueURL:url filename:name kind:@"video" subtitle:[@"@" stringByAppendingString:nick] metadata:(ASTWriteMetadata() ? m : nil) title:desc];
    ASTHudMessage([NSString stringWithFormat:@"Astolfotok · видео %ldp", (long)[pick[@"height"] integerValue]]);
    return YES;
}

// MARK: - UI helpers

NSString *ASTTopMostDescription(void) {
    UIViewController *vc = ASTTopViewController();
    return vc ? NSStringFromClass([vc class]) : @"—";
}

static void ASTPresentDownloadChooser(id aweme) {
    NSArray<NSDictionary *> *rungs = ASTUsableRungs(aweme);
    id images = ASTKV(aweme, @"images");
    BOOL hasImages = [images isKindOfClass:NSArray.class] && [(NSArray *)images count] > 0;
    if (!ASTAskQuality()) {
        ASTDownloadAweme(aweme, ASTQuality(), nil);
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *host = ASTTopViewController();
        if (!host) { ASTDownloadAweme(aweme, ASTQuality(), nil); return; }
        UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Astolfotok" message:@"Скачать без вотермарки" preferredStyle:UIAlertControllerStyleActionSheet];
        void (^add)(NSString *, NSInteger, NSString *) = ^(NSString *title, NSInteger quality, NSString *kind) {
            UIAlertAction *action = [UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
                ASTDownloadAweme(aweme, quality == -1 ? ASTQuality() : quality, kind);
            }];
            [sheet addAction:action];
        };
        if (hasImages) {
            add([NSString stringWithFormat:@"Все фото (%lu)", (unsigned long)[(NSArray *)images count]], 0, @"photos");
        } else {
            add(@"Оригинал (лучшее качество)", 0, @"video");
            for (NSNumber *height in ASTHeights(rungs)) {
                NSInteger h = height.integerValue;
                if (h == 0) continue;
                add([NSString stringWithFormat:@"%ldp", (long)h], h, @"video");
            }
        }
        add(@"Звук (m4a)", 0, @"audio");
        if (ASTCoverURL(aweme)) add(@"Обложка звука", 0, @"cover");
        [sheet addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
        if (sheet.popoverPresentationController) {
            sheet.popoverPresentationController.sourceView = host.view;
            sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(host.view.bounds), CGRectGetMidY(host.view.bounds), 1, 1);
            sheet.popoverPresentationController.permittedArrowDirections = 0;
        }
        [host presentViewController:sheet animated:YES completion:nil];
    });
}

static id ASTAwemeFromChannel(id channel) {
    if (!channel) return nil;
    id target = ASTKV(ASTKV(channel, @"context"), @"target");
    if (target) return target;
    id options = ASTKV(ASTKV(channel, @"downloadOptions"), @"awemeModel");
    if (options) return options;
    id direct = ASTKV(channel, @"awemeModel");
    if (direct) return direct;
    return ASTKV(channel, @"aweme");
}

// MARK: - Share-sheet activity

@interface ASTDownloadActivity : UIActivity
@property (nonatomic, strong) NSArray *items;
@end
@implementation ASTDownloadActivity
- (NSString *)activityType { return @"ru.astolfotok.download"; }
- (NSString *)activityTitle { return @"Скачать без вотермарки (Astolfotok)"; }
- (UIImage *)activityImage { return [UIImage systemImageNamed:@"arrow.down.circle.fill"]; }
- (BOOL)canPerformWithActivityItems:(NSArray *)activityItems {
    if (!ASTMasterEnabled() || !ASTDownloadsEnabled()) return NO;
    for (id item in activityItems) if ([item isKindOfClass:NSURL.class]) return YES;
    return NO;
}
- (void)prepareWithActivityItems:(NSArray *)activityItems { self.items = activityItems; }
- (void)performActivity {
    NSURL *file = nil;
    for (id item in self.items) if ([item isKindOfClass:NSURL.class] && [(NSURL *)item isFileURL]) { file = item; break; }
    if (!file) {
        ASTHudMessage(@"Astolfotok · в меню «Поделиться» выберите видео из TikTok или нажмите «Скачать»");
        [self activityDidFinish:NO];
        return;
    }
    ASTEnsureDirs();
    NSString *ext = file.pathExtension.length ? file.pathExtension : @"mp4";
    NSString *shortID = [[[[NSUUID UUID] UUIDString] stringByReplacingOccurrencesOfString:@"-" withString:@""] substringToIndex:8];
    NSString *name = [NSString stringWithFormat:@"@tiktok_%@_%@.%@", ASTDateStamp(), shortID, ext];
    NSString *dest = [ASTDownloadsDir() stringByAppendingPathComponent:name];
    NSError *error = nil;
    NSFileManager *fm = [NSFileManager defaultManager];
    if ([fm fileExistsAtPath:dest]) [fm removeItemAtPath:dest error:nil];
    if (![fm copyItemAtPath:file.path toPath:dest error:&error]) {
        ASTHudMessage([NSString stringWithFormat:@"Astolfotok · ошибка: %@", error.localizedDescription ?: @"копирование"]);
        [self activityDidFinish:NO];
        return;
    }
    ASTLog(@"download: share sheet saved %@", name);
    ASTHudMessage([NSString stringWithFormat:@"Astolfotok · сохранено: %@", name]);
    if (ASTSavePhotos()) {
        NSString *k = file.pathExtension.lowercaseString;
        BOOL video = [@[@"mp4", @"mov", @"m4v"] containsObject:k];
        NSURL *destURL = [NSURL fileURLWithPath:dest];
        [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
            if (video) [PHAssetCreationRequest creationRequestForAssetFromVideoAtFileURL:destURL];
            else [PHAssetCreationRequest creationRequestForAssetFromImageAtFileURL:destURL];
        } completionHandler:^(BOOL success, __unused NSError *photoError) {
            ASTLog(@"download: share sheet photos %@", success ? @"ok" : @"failed");
        }];
    }
    [self activityDidFinish:YES];
}
@end

// MARK: - Hooks

static NSMutableDictionary *astShareOrig = nil;
static NSMutableDictionary *astActivityOrig = nil;
static NSMutableDictionary *astDlFalseOrig = nil;
static NSMutableDictionary *astDlTrueOrig = nil;
static NSMutableDictionary *astDlZeroOrig = nil;
static NSMutableDictionary *astDlNilOrig = nil;

static BOOL ASTDownloadsActive(void) {
    return ASTMasterEnabled() && ASTDownloadsEnabled();
}

static void ast_repl_shareChannel(id self, SEL _cmd, id completion) {
    id aweme = nil;
    @try { aweme = ASTAwemeFromChannel(self); } @catch (__unused NSException *e) { aweme = nil; }
    if (aweme && ASTDownloadsActive()) {
        ASTLog(@"download: intercepted -[%@ shareWithCompletion:]", NSStringFromClass([self class]));
        ASTPresentDownloadChooser(aweme);
        if (completion) {
            @try { void (^done)(BOOL) = (void (^)(BOOL))completion; done(YES); } @catch (__unused NSException *e) {}
        }
        return;
    }
    IMP orig = ASTLoadOrig(astShareOrig, self, _cmd, NO);
    if (orig) ((void (*)(id, SEL, id))orig)(self, _cmd, completion);
}

static UIActivityViewController *(*ast_orig_activityInit)(id, SEL, NSArray *, NSArray *);

__attribute__((ns_returns_retained))
static id ast_repl_activityInit(id self, SEL _cmd, NSArray *items, NSArray *activities) {
    if (!ast_orig_activityInit) return nil;
    if (ASTDownloadsActive()) {
        NSMutableArray *list = [NSMutableArray arrayWithArray:activities ?: @[]];
        BOOL already = NO;
        for (id a in list) if ([a isKindOfClass:ASTDownloadActivity.class]) already = YES;
        if (!already) [list addObject:[[ASTDownloadActivity alloc] init]];
        id created = ast_orig_activityInit(self, _cmd, items, list);
        return created;
    }
    return ast_orig_activityInit(self, _cmd, items, activities);
}

static BOOL ast_repl_dlFalse(id self, SEL _cmd) {
    if (ASTDownloadsActive()) return NO;
    IMP orig = ASTLoadOrig(astDlFalseOrig, self, _cmd, NO);
    return orig ? ((BOOL (*)(id, SEL))orig)(self, _cmd) : NO;
}
static BOOL ast_repl_dlTrue(id self, SEL _cmd) {
    if (ASTDownloadsActive()) return YES;
    IMP orig = ASTLoadOrig(astDlTrueOrig, self, _cmd, NO);
    return orig ? ((BOOL (*)(id, SEL))orig)(self, _cmd) : NO;
}
static NSInteger ast_repl_dlZero(id self, SEL _cmd) {
    if (ASTDownloadsActive()) return 0;
    IMP orig = ASTLoadOrig(astDlZeroOrig, self, _cmd, NO);
    return orig ? ((NSInteger (*)(id, SEL))orig)(self, _cmd) : 0;
}
static id ast_repl_dlNil(id self, SEL _cmd) {
    if (ASTDownloadsActive()) return nil;
    IMP orig = ASTLoadOrig(astDlNilOrig, self, _cmd, NO);
    return orig ? ((id (*)(id, SEL))orig)(self, _cmd) : nil;
}

static int ASTDlSwizzle(NSArray<NSString *> *classes, NSArray<NSString *> *selectors, IMP repl, NSMutableDictionary *map, NSString *tag) {
    int count = 0;
    for (NSString *clsName in classes) {
        Class cls = ASTClass(clsName);
        if (!cls) continue;
        for (NSString *selName in selectors) {
            SEL sel = NSSelectorFromString(selName);
            if (ASTClassDefines(cls, sel, NO)) {
                if (ASTSwizzleDynamic(cls, sel, repl, map, NO)) { count++; ASTLog(@"%@: hooked -[%@ %@]", tag, clsName, selName); }
            } else if (!ASTLoadOrig(map, (id)cls, sel, NO) && class_getInstanceMethod(cls, sel) != NULL) {
                IMP original = NULL;
                if (ASTInstallHook(cls, sel, repl, &original) && original) {
                    ASTStoreOrig(map, cls, sel, original);
                    count++;
                    ASTLog(@"%@: hooked -[%@ %@]", tag, clsName, selName);
                }
            }
        }
    }
    return count;
}

void ASTDownloadInit(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (!astShareOrig) astShareOrig = [NSMutableDictionary dictionary];
        if (!astDlFalseOrig) astDlFalseOrig = [NSMutableDictionary dictionary];
        if (!astDlTrueOrig) astDlTrueOrig = [NSMutableDictionary dictionary];
        if (!astDlZeroOrig) astDlZeroOrig = [NSMutableDictionary dictionary];
        if (!astDlNilOrig) astDlNilOrig = [NSMutableDictionary dictionary];
        (void)[ASTDownloadManager shared];
        ASTEnsureDirs();
        SEL shareSel = NSSelectorFromString(@"shareWithCompletion:");
        for (NSString *clsName in @[@"AWEDownloadShareChannel", @"AWEDownloadPhotoAlbumShareChannel", @"TTKDownloadNowShareChannel"]) {
            Class cls = ASTClass(clsName);
            int done = 0;
            if (cls && class_getInstanceMethod(cls, shareSel) != NULL) {
                BOOL ancestorHooked = NO;
                for (Class c = class_getSuperclass(cls); c; c = class_getSuperclass(c)) {
                    if (ASTLoadOrig(astShareOrig, (id)c, shareSel, NO)) { ancestorHooked = YES; break; }
                }
                if (!ancestorHooked) {
                    IMP orig = NULL;
                    if (ASTInstallHook(cls, shareSel, (IMP)ast_repl_shareChannel, &orig) && orig) {
                        ASTStoreOrig(astShareOrig, cls, shareSel, orig);
                        done = 1;
                    }
                }
            }
            if (done) ASTHookOK([@"Download." stringByAppendingString:clsName], @"-shareWithCompletion: → Astolfotok downloader");
            else ASTHookMissing([@"Download." stringByAppendingString:clsName], @"share channel class/method not found");
        }

        Class activityCls = ASTClass(@"UIActivityViewController");
        SEL activitySel = NSSelectorFromString(@"initWithActivityItems:applicationActivities:");
        if (activityCls && ASTInstallHook(activityCls, activitySel, (IMP)ast_repl_activityInit, (IMP *)&ast_orig_activityInit)) {
            ASTHookOK(@"Download.ShareSheet", @"UIActivityViewController + «Скачать без вотермарки (Astolfotok)»");
        } else {
            ASTHookMissing(@"Download.ShareSheet", @"UIActivityViewController init not found");
        }

        int gateCount = 0;
        gateCount += ASTDlSwizzle(@[@"AWELongVideoControlModel"], @[@"allowDownload"], (IMP)ast_repl_dlTrue, astDlTrueOrig, @"download.gate");
        gateCount += ASTDlSwizzle(@[@"AWEAwemeStatusModel"], @[@"allowDownload", @"allowShare"], (IMP)ast_repl_dlTrue, astDlTrueOrig, @"download.gate");
        gateCount += ASTDlSwizzle(@[@"AWEAwemeStatusModel"], @[@"disableDownload", @"isContentClassified", @"isProhibited"], (IMP)ast_repl_dlFalse, astDlFalseOrig, @"download.gate");
        gateCount += ASTDlSwizzle(@[@"AWEUserModel"], @[@"preventDownload", @"disableDownload"], (IMP)ast_repl_dlFalse, astDlFalseOrig, @"download.gate");
        gateCount += ASTDlSwizzle(@[@"AWEAwemeModel"], @[@"preventDownload", @"disableDownload"], (IMP)ast_repl_dlFalse, astDlFalseOrig, @"download.gate");
        gateCount += ASTDlSwizzle(@[@"AWEAwemeModel"], @[@"preventDownloadType"], (IMP)ast_repl_dlZero, astDlZeroOrig, @"download.gate");
        gateCount += ASTDlSwizzle(@[@"AWEMediaDownloadConfigCommentImage"], @[@"needClientWaterMark", @"isForbidDownload"], (IMP)ast_repl_dlFalse, astDlFalseOrig, @"download.gate");
        gateCount += ASTDlSwizzle(@[@"AWEMediaDownloadConfigCommon"], @[@"serverWaterMarkURL"], (IMP)ast_repl_dlNil, astDlNilOrig, @"download.gate");
        if (gateCount > 0) ASTHookOK(@"Download.Gates", [NSString stringWithFormat:@"%d hooks: allowDownload, preventDownload, watermark config", gateCount]);
        else ASTHookMissing(@"Download.Gates", @"download permission methods not found");
        ASTLog(@"download: init done, %d gate hooks, share channels=%lu", gateCount, (unsigned long)astShareOrig.count);
    });
}
