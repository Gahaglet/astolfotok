#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const ASTDownloadsChangedNotification;

@interface ASTDownloadJob : NSObject
@property (nonatomic, copy) NSString *jobID;
@property (nonatomic, copy) NSString *url;
@property (nonatomic, copy) NSString *filename;
@property (nonatomic, copy) NSString *kind;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) NSInteger state; // 0 queued, 1 downloading, 2 paused, 3 done, 4 failed, 5 cancelled
@property (nonatomic, assign) long long bytes;
@property (nonatomic, assign) long long total;
@property (nonatomic, assign) double speed;
@property (nonatomic, assign) double started;
@property (nonatomic, copy, nullable) NSString *filePath;
@property (nonatomic, copy, nullable) NSString *errorText;
@property (nonatomic, copy, nullable) NSDictionary *metadata;
@end

@interface ASTDownloadManager : NSObject
+ (instancetype)shared;
- (nullable ASTDownloadJob *)enqueueURL:(NSString *)url
                               filename:(NSString *)filename
                                   kind:(NSString *)kind
                               subtitle:(nullable NSString *)subtitle
                               metadata:(nullable NSDictionary *)metadata
                                  title:(nullable NSString *)title;
- (void)pauseJob:(NSString *)jobID;
- (void)resumeJob:(NSString *)jobID;
- (void)cancelJob:(NSString *)jobID;
- (void)retryJob:(NSString *)jobID;
- (void)clearFinished;
- (NSArray<ASTDownloadJob *> *)jobs;
@end

NSArray<NSDictionary<NSString *, id> *> *ASTDownloadsSnapshot(void);
void ASTDownloadPause(NSString *jobID);
void ASTDownloadResume(NSString *jobID);
void ASTDownloadCancel(NSString *jobID);
void ASTDownloadRetry(NSString *jobID);
void ASTDownloadInit(void);
void ASTHudMessage(NSString *text);

NS_ASSUME_NONNULL_END
