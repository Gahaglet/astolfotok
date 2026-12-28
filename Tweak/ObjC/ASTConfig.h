#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const ASTDefaultsNotification;

NSUserDefaults *ASTDefaults(void);
void ASTRegisterDefaults(void);
void ASTEnsureDirs(void);
NSString *ASTDocumentsDir(void);
NSString *ASTDownloadsDir(void);
NSString *ASTLogDir(void);
NSString *ASTDateStamp(void);

BOOL ASTMasterEnabled(void);
BOOL ASTSafeMode(void);
BOOL ASTRegionEnabled(void);
NSString *ASTRegionCode(void);
BOOL ASTDownloadsEnabled(void);
BOOL ASTNoWatermark(void);
BOOL ASTAskQuality(void);
NSInteger ASTQuality(void);
BOOL ASTSavePhotos(void);
BOOL ASTSaveFiles(void);
BOOL ASTWriteMetadata(void);
BOOL ASTLogoStamp(void);
NSInteger ASTConcurrent(void);
BOOL ASTFlag(NSString *key);
double ASTDouble(NSString *key, double fallback);
NSInteger ASTInteger(NSString *key, NSInteger fallback);
NSString *ASTString(NSString *key, NSString *fallback);
void ASTSetObject(id _Nullable value, NSString *key);
BOOL ASTBundleAllowed(NSString * _Nullable bundleID);

NS_ASSUME_NONNULL_END
