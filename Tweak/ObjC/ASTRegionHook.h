#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const ASTRegionDidChangeNotification;

void ASTRegionInit(void);
NSString * _Nullable ASTRegionActiveCode(void);
NSString *ASTRealCountry(void);
void ASTRegionApply(NSString * _Nullable code);
NSInteger ASTRegionResetCache(void);
NSDictionary<NSString *, id> *ASTRewriteParams(NSDictionary<NSString *, id> * _Nullable params);
NSArray<NSDictionary<NSString *, id> *> *ASTRegionRows(void);

NS_ASSUME_NONNULL_END
