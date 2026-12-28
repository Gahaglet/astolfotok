#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

void ASTLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
void ASTLogMessage(NSString *message);
NSArray<NSString *> *ASTLogLines(void);
void ASTLogClear(void);

NS_ASSUME_NONNULL_END
