#import "ASTLogger.h"
#import "ASTConfig.h"

static NSMutableArray<NSString *> *astRing = nil;
static const NSUInteger kASTRingLimit = 300;
static const unsigned long long kASTLogLimit = 1048576ULL; // 1 MB

static NSString *ASTLogPath(void) {
    return [ASTLogDir() stringByAppendingPathComponent:@"astolfotok.log"];
}

static void ASTRotateIfNeeded(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *path = ASTLogPath();
    NSDictionary *attrs = [fm attributesOfItemAtPath:path error:nil];
    unsigned long long size = [attrs[NSFileSize] unsignedLongLongValue];
    if (size < kASTLogLimit) return;
    NSString *one = [path stringByAppendingString:@".1"];
    NSString *two = [path stringByAppendingString:@".2"];
    [fm removeItemAtPath:two error:nil];
    if ([fm fileExistsAtPath:one]) [fm moveItemAtPath:one toPath:two error:nil];
    [fm moveItemAtPath:path toPath:one error:nil];
}

void ASTLog(NSString *format, ...) {
    @autoreleasepool {
        va_list args;
        va_start(args, format);
        NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
        va_end(args);
        if (!message) return;
        static NSDateFormatter *fmt = nil;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            fmt = [[NSDateFormatter alloc] init];
            fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
            fmt.dateFormat = @"yyyy-MM-dd HH:mm:ss.SSS";
        });
        NSString *line = [NSString stringWithFormat:@"%@  %@\n", [fmt stringFromDate:[NSDate date]], message];
        NSLog(@"[Astolfotok] %@", message);
        @synchronized (astRing) {
            if (!astRing) astRing = [NSMutableArray array];
            [astRing addObject:line];
            while (astRing.count > kASTRingLimit) [astRing removeObjectAtIndex:0];
        }
        @try {
            NSString *dir = ASTLogDir();
            NSFileManager *fm = [NSFileManager defaultManager];
            if (![fm fileExistsAtPath:dir]) [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
            ASTRotateIfNeeded();
            NSString *path = ASTLogPath();
            NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
            if (!data) return;
            if (![fm fileExistsAtPath:path]) {
                [data writeToFile:path atomically:YES];
            } else {
                NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:path];
                if (handle) {
                    @try {
                        [handle seekToEndOfFile];
                        [handle writeData:data];
                    } @catch (__unused NSException *e) {}
                    [handle closeFile];
                }
            }
        } @catch (__unused NSException *e) {}
    }
}

void ASTLogMessage(NSString *message) {
    ASTLog(@"%@", message ?: @"");
}

NSArray<NSString *> *ASTLogLines(void) {
    @synchronized (astRing) {
        return astRing ? [astRing copy] : @[];
    }
}

void ASTLogClear(void) {
    @synchronized (astRing) {
        [astRing removeAllObjects];
    }
}
