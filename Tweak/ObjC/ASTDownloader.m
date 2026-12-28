#import "ASTDownloader.h"
#import "ASTConfig.h"
#import "ASTLogger.h"
#import "ASTOverlay.h"
#import <Photos/Photos.h>
#import <objc/runtime.h>
#import <objc/message.h>

NSString *const ASTDownloadsChangedNotification = @"ASTDownloadsChangedNotification";

@interface ASTDownloadJob ()
@property (nonatomic, strong, nullable) NSURLSessionDownloadTask *task;
@end
@implementation ASTDownloadJob
@end

@interface ASTDownloadManager () <NSURLSessionDownloadDelegate>
@property (nonatomic, strong) NSMutableArray<ASTDownloadJob *> *items;
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, assign) NSTimeInterval lastNotify;
@end

static ASTPassThroughWindow *astHudWindow = nil;
static UILabel *astHudLabel = nil;
static NSInteger astHudGeneration = 0;

static void ASTHudEnsure(void) {
    if (astHudWindow) return;
    if (![NSThread isMainThread]) return;
    astHudWindow = (ASTPassThroughWindow *)ASTMakeOverlayWindow(UIWindowLevelAlert - 2);
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.82];
    label.textColor = [UIColor whiteColor];
    label.textAlignment = NSTextAlignmentCenter;
    label.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    label.layer.cornerRadius = 20;
    label.layer.masksToBounds = YES;
    label.numberOfLines = 1;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *host = astHudWindow.rootViewController.view;
    [host addSubview:label];
    [NSLayoutConstraint activateConstraints:@[
        [label.centerXAnchor constraintEqualToAnchor:host.centerXAnchor],
        [label.bottomAnchor constraintEqualToAnchor:host.bottomAnchor constant:-118],
        [label.heightAnchor constraintEqualToConstant:40],
        [label.leadingAnchor constraintGreaterThanOrEqualToAnchor:host.leadingAnchor constant:20],
        [label.widthAnchor constraintLessThanOrEqualToAnchor:host.widthAnchor constant:-40]
    ]];
    label.hidden = YES;
    astHudLabel = label;
}

void ASTHudMessage(NSString *text) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ ASTHudMessage(text); });
        return;
    }
    ASTHudEnsure();
    if (!astHudLabel) return;
    astHudLabel.text = [NSString stringWithFormat:@"  %@  ", text ?: @"Astolfotok"];
    astHudLabel.hidden = NO;
    astHudGeneration++;
    NSInteger token = astHudGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (token == astHudGeneration && astHudLabel) astHudLabel.hidden = YES;
    });
}

static NSString *ASTStateName(NSInteger state) {
    switch (state) {
        case 0: return @"в очереди";
        case 1: return @"загрузка";
        case 2: return @"пауза";
        case 3: return @"готово";
        case 4: return @"ошибка";
        case 5: return @"отменено";
        default: return @"—";
    }
}

static void ASTWriteJobMetadata(ASTDownloadJob *job) {
    if (!job.metadata) return;
    NSString *name = job.filename.stringByDeletingPathExtension;
    if (name.length == 0) name = @"post";
    NSString *path = [ASTDownloadsDir() stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"json"]];
    NSMutableDictionary *meta = [job.metadata mutableCopy];
    meta[@"file"] = job.filename;
    meta[@"source"] = @"Astolfotok";
    meta[@"kind"] = job.kind;
    NSData *data = nil;
    @try {
        data = [NSJSONSerialization dataWithJSONObject:meta options:(NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys) error:nil];
    } @catch (__unused NSException *e) { data = nil; }
    if (!data) {
        @try { data = [NSJSONSerialization dataWithJSONObject:meta options:0 error:nil]; } @catch (__unused NSException *e) { data = nil; }
    }
    if (data) [data writeToFile:path atomically:YES];
}

static void ASTApplyStamp(NSString *path, NSString *kind) {
    if (!ASTLogoStamp()) return;
    if (!([kind isEqualToString:@"photo"] || [kind isEqualToString:@"cover"])) return; // images only; video stamp requires re-encode
    UIImage *image = [UIImage imageWithContentsOfFile:path];
    if (!image) return;
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = 1;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:image.size format:format];
    UIImage *stamped = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [image drawInRect:CGRectMake(0, 0, image.size.width, image.size.height)];
        NSDictionary *attrs = @{NSFontAttributeName: [UIFont systemFontOfSize:MAX(14.0, image.size.width / 26.0) weight:UIFontWeightBold],
                                NSForegroundColorAttributeName: [UIColor colorWithWhite:1.0 alpha:0.82]};
        NSString *mark = @"@Astolfotok";
        CGSize size = [mark sizeWithAttributes:attrs];
        [mark drawAtPoint:CGPointMake(image.size.width - size.width - 18, image.size.height - size.height - 18) withAttributes:attrs];
    }];
    NSData *jpeg = UIImageJPEGRepresentation(stamped, 0.94);
    if (jpeg) [jpeg writeToFile:path atomically:YES];
}

@implementation ASTDownloadManager

+ (instancetype)shared {
    static ASTDownloadManager *manager = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        manager = [[ASTDownloadManager alloc] init];
    });
    return manager;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _items = [NSMutableArray array];
        NSOperationQueue *queue = [[NSOperationQueue alloc] init];
        queue.maxConcurrentOperationCount = 1;
        queue.name = @"AstolfotokDownloads";
        NSURLSessionConfiguration *config = [NSURLSessionConfiguration defaultSessionConfiguration];
        config.timeoutIntervalForRequest = 30;
        config.timeoutIntervalForResource = 3600;
        config.HTTPMaximumConnectionsPerHost = 4;
        _session = [NSURLSession sessionWithConfiguration:config delegate:self delegateQueue:queue];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(prefsChanged) name:ASTDefaultsNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(prefsChanged) name:UIApplicationDidBecomeActiveNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)prefsChanged {
    dispatch_async(dispatch_get_main_queue(), ^{ [self pump]; });
}

- (NSArray<ASTDownloadJob *> *)jobs {
    @synchronized (self.items) { return [self.items copy]; }
}

- (ASTDownloadJob *)jobForTask:(NSURLSessionTask *)task {
    if (!task) return nil;
    @synchronized (self.items) {
        for (ASTDownloadJob *job in self.items) if (job.task == task) return job;
    }
    return nil;
}
- (ASTDownloadJob *)jobWithID:(NSString *)jobID {
    if (!jobID.length) return nil;
    @synchronized (self.items) {
        for (ASTDownloadJob *job in self.items) if ([job.jobID isEqualToString:jobID]) return job;
    }
    return nil;
}

- (ASTDownloadJob *)enqueueURL:(NSString *)url filename:(NSString *)filename kind:(NSString *)kind subtitle:(NSString *)subtitle metadata:(NSDictionary *)metadata title:(NSString *)title {
    if (![url isKindOfClass:NSString.class] || url.length == 0 || ![filename isKindOfClass:NSString.class] || filename.length == 0) return nil;
    ASTEnsureDirs();
    ASTDownloadJob *job = [[ASTDownloadJob alloc] init];
    job.jobID = [[NSUUID UUID] UUIDString];
    job.url = url;
    job.filename = [filename lastPathComponent];
    job.kind = kind ?: @"file";
    job.subtitle = subtitle ?: @"";
    job.title = title ?: job.filename;
    job.state = 0;
    job.metadata = metadata;
    @synchronized (self.items) { [self.items addObject:job]; }
    ASTLog(@"download: queued [%@] %@ (%lld B expected)", job.kind, job.filename, (long long)(metadata[@"size"] ? [metadata[@"size"] longLongValue] : 0));
    dispatch_async(dispatch_get_main_queue(), ^{
        [self pump];
        [self notifyChanged];
    });
    return job;
}

- (void)pump {
    NSInteger active = 0;
    NSMutableArray<ASTDownloadJob *> *queued = [NSMutableArray array];
    NSArray<ASTDownloadJob *> *snapshot = nil;
    @synchronized (self.items) { snapshot = [self.items copy]; }
    for (ASTDownloadJob *job in snapshot) {
        if (job.state == 1) active++;
        else if (job.state == 0) [queued addObject:job];
    }
    NSInteger limit = ASTConcurrent();
    for (ASTDownloadJob *job in queued) {
        if (active >= limit) break;
        NSURL *u = [NSURL URLWithString:job.url];
        if (!u || u.scheme.length == 0) {
            job.state = 4; job.errorText = @"Некорректная ссылка";
            continue;
        }
        NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:u];
        request.timeoutInterval = 30;
        request.HTTPMethod = @"GET";
        [request setValue:@"Astolfotok/1.0 (iPhone; iOS)" forHTTPHeaderField:@"User-Agent"];
        job.task = [self.session downloadTaskWithRequest:request];
        job.state = 1;
        job.bytes = 0; job.total = 0; job.speed = 0; job.errorText = nil;
        job.started = CFAbsoluteTimeGetCurrent();
        [job.task resume];
        active++;
        ASTLog(@"download: start %@ -> %@", job.kind, job.filename);
    }
    [self updateHud];
}

- (void)notifyChanged {
    [[NSNotificationCenter defaultCenter] postNotificationName:ASTDownloadsChangedNotification object:nil];
}

- (void)updateHud {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self updateHud]; });
        return;
    }
    NSArray<ASTDownloadJob *> *snapshot = nil;
    @synchronized (self.items) { snapshot = [self.items copy]; }
    ASTDownloadJob *active = nil;
    NSInteger waiting = 0, done = 0;
    for (ASTDownloadJob *job in snapshot) {
        if (job.state == 1 && !active) active = job;
        else if (job.state == 0) waiting++;
        if (job.state == 3) done++;
    }
    if (!active) {
        if (done > 0) {
            static NSInteger lastDone = 0;
            if (lastDone != done) {
                lastDone = done;
                ASTDownloadJob *latest = nil;
                for (ASTDownloadJob *job in snapshot) if (job.state == 3) latest = job;
                ASTHudMessage([NSString stringWithFormat:@"Astolfotok · сохранено: %@", latest.filename ?: @"файл"]);
            }
        }
        return;
    }
    double percent = active.total > 0 ? (double)active.bytes / (double)active.total * 100.0 : 0;
    double mbps = active.speed / 1048576.0;
    NSInteger eta = (active.total > active.bytes && active.speed > 1024) ? (NSInteger)((active.total - active.bytes) / active.speed) : -1;
    NSString *etaText = eta >= 0 ? [NSString stringWithFormat:@" · %ldс", (long)eta] : @"";
    ASTHudMessage([NSString stringWithFormat:@"Astolfotok · %.0f%% · %.1f МБ/с%@%@", percent, mbps, etaText, waiting > 0 ? [NSString stringWithFormat:@" · +%ld", (long)waiting] : @""]);
}

- (void)pauseJob:(NSString *)jobID {
    ASTDownloadJob *job = [self jobWithID:jobID];
    if (job && job.state == 1) {
        [job.task suspend];
        job.state = 2;
        dispatch_async(dispatch_get_main_queue(), ^{ [self pump]; [self notifyChanged]; });
    }
}
- (void)resumeJob:(NSString *)jobID {
    ASTDownloadJob *job = [self jobWithID:jobID];
    if (job && job.state == 2 && job.task) {
        job.started = CFAbsoluteTimeGetCurrent();
        [job.task resume];
        job.state = 1;
        dispatch_async(dispatch_get_main_queue(), ^{ [self pump]; [self notifyChanged]; });
    }
}
- (void)cancelJob:(NSString *)jobID {
    ASTDownloadJob *job = [self jobWithID:jobID];
    if (job && (job.state == 0 || job.state == 1 || job.state == 2)) {
        job.state = 5;
        [job.task cancel];
        job.task = nil;
        dispatch_async(dispatch_get_main_queue(), ^{ [self pump]; [self notifyChanged]; });
    }
}
- (void)retryJob:(NSString *)jobID {
    ASTDownloadJob *job = [self jobWithID:jobID];
    if (job && (job.state == 4 || job.state == 5)) {
        job.state = 0; job.bytes = 0; job.total = 0; job.speed = 0; job.errorText = nil; job.task = nil;
        dispatch_async(dispatch_get_main_queue(), ^{ [self pump]; [self notifyChanged]; });
    }
}
- (void)clearFinished {
    @synchronized (self.items) {
        NSIndexSet *indexes = [self.items indexesOfObjectsPassingTest:^BOOL(ASTDownloadJob *job, NSUInteger idx, BOOL *stop) {
            return job.state == 3 || job.state == 4 || job.state == 5;
        }];
        [self.items removeObjectsAtIndexes:indexes];
    }
    dispatch_async(dispatch_get_main_queue(), ^{ [self notifyChanged]; });
}

// MARK: NSURLSessionDownloadDelegate

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)downloadTask didWriteData:(int64_t)bytesWritten totalBytesWritten:(int64_t)totalBytesWritten totalBytesExpectedToWrite:(int64_t)totalBytesExpectedToWrite {
    ASTDownloadJob *job = [self jobForTask:downloadTask];
    if (!job) return;
    job.bytes = totalBytesWritten;
    job.total = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : 0;
    double elapsed = CFAbsoluteTimeGetCurrent() - job.started;
    if (elapsed > 0.15) job.speed = (double)totalBytesWritten / elapsed;
    dispatch_async(dispatch_get_main_queue(), ^{ [self updateHud]; });
}

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)downloadTask didFinishDownloadingToURL:(NSURL *)location {
    ASTDownloadJob *job = [self jobForTask:downloadTask];
    if (!job) return;
    ASTEnsureDirs();
    NSString *dest = [ASTDownloadsDir() stringByAppendingPathComponent:job.filename];
    NSFileManager *fm = [NSFileManager defaultManager];
    if ([fm fileExistsAtPath:dest]) [fm removeItemAtPath:dest error:nil];
    NSError *error = nil;
    BOOL moved = [fm moveItemAtURL:location toURL:[NSURL fileURLWithPath:dest] error:&error];
    if (!moved) {
        moved = [fm copyItemAtURL:location toURL:[NSURL fileURLWithPath:dest] error:&error];
    }
    if (!moved) {
        job.state = 4;
        job.errorText = error.localizedDescription ?: @"Не удалось сохранить файл";
        job.task = nil;
        ASTLog(@"download: move failed %@: %@", job.filename, job.errorText);
        dispatch_async(dispatch_get_main_queue(), ^{ [self pump]; [self notifyChanged]; });
        return;
    }
    ASTApplyStamp(dest, job.kind);
    ASTWriteJobMetadata(job);
    job.filePath = dest;
    job.state = 3;
    job.task = nil;
    NSURL *fileURL = [NSURL fileURLWithPath:dest];
    ASTLog(@"download: finished %@ (%lld B)", job.filename, (long long)job.bytes);
    BOOL wantsVideo = [job.kind isEqualToString:@"video"];
    BOOL wantsImage = [job.kind isEqualToString:@"photo"] || [job.kind isEqualToString:@"cover"];
    if (ASTSavePhotos() && (wantsVideo || wantsImage)) {
        [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
            if (wantsVideo) [PHAssetCreationRequest creationRequestForAssetFromVideoAtFileURL:fileURL];
            else [PHAssetCreationRequest creationRequestForAssetFromImageAtFileURL:fileURL];
        } completionHandler:^(BOOL success, NSError *photoError) {
            ASTLog(@"download: photos save %@ %@", success ? @"ok" : @"failed", photoError.localizedDescription ?: @"");
            if (success && !ASTSaveFiles()) {
                [[NSFileManager defaultManager] removeItemAtURL:fileURL error:nil];
                job.filePath = nil;
            }
            dispatch_async(dispatch_get_main_queue(), ^{ [self notifyChanged]; });
        }];
    }
    dispatch_async(dispatch_get_main_queue(), ^{ [self pump]; [self notifyChanged]; });
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    ASTDownloadJob *job = [self jobForTask:task];
    if (!job) return;
    if (error && job.state != 3 && job.state != 5) {
        job.state = 4;
        job.errorText = error.localizedDescription ?: @"Сеть недоступна";
        job.task = nil;
        ASTLog(@"download: failed %@: %@", job.filename, job.errorText);
    }
    dispatch_async(dispatch_get_main_queue(), ^{ [self pump]; [self notifyChanged]; });
}

@end

NSArray<NSDictionary<NSString *, id> *> *ASTDownloadsSnapshot(void) {
    NSArray<ASTDownloadJob *> *jobs = [ASTDownloadManager.shared jobs];
    NSMutableArray<NSDictionary *> *rows = [NSMutableArray array];
    for (ASTDownloadJob *job in [jobs reverseObjectEnumerator]) {
        if (rows.count >= 12) break;
        double percent = job.total > 0 ? (double)job.bytes / (double)job.total * 100.0 : (job.state == 3 ? 100.0 : 0.0);
        NSString *percentText = [NSString stringWithFormat:@"%.0f%%", percent];
        [rows addObject:@{
            @"id": job.jobID, @"name": job.filename, @"kind": job.kind,
            @"state": ASTStateName(job.state), @"stateCode": @(job.state),
            @"percent": percentText, @"bytes": @(job.bytes), @"total": @(job.total),
            @"speed": @(job.speed), @"path": job.filePath ?: @"", @"error": job.errorText ?: @"",
            @"title": job.title ?: @"", @"subtitle": job.subtitle ?: @""
        }];
    }
    return rows;
}

void ASTDownloadPause(NSString *jobID) { [ASTDownloadManager.shared pauseJob:jobID]; }
void ASTDownloadResume(NSString *jobID) { [ASTDownloadManager.shared resumeJob:jobID]; }
void ASTDownloadCancel(NSString *jobID) { [ASTDownloadManager.shared cancelJob:jobID]; }
void ASTDownloadRetry(NSString *jobID) { [ASTDownloadManager.shared retryJob:jobID]; }
