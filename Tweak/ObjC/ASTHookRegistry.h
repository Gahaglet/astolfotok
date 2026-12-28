#import <Foundation/Foundation.h>
#import <objc/runtime.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, ASTHookState) {
    ASTHookStateInstalled = 0,
    ASTHookStateMissing = 1,
    ASTHookStateDisabled = 2,
    ASTHookStateFailed = 3
};

void ASTHookRecord(NSString *name, ASTHookState state, NSString * _Nullable detail);
void ASTHookOK(NSString *name, NSString * _Nullable detail);
void ASTHookMissing(NSString *name, NSString * _Nullable detail);
NSArray<NSDictionary<NSString *, id> *> *ASTHookList(void);

Class _Nullable ASTClass(NSString *name);

// Instance/class hook on a concrete class. Returns YES when the method was found and replaced.
BOOL ASTInstallHook(Class cls, SEL sel, IMP replacement, IMP _Nullable * _Nullable original);
BOOL ASTInstallClassHook(Class cls, SEL sel, IMP replacement, IMP _Nullable * _Nullable original);
BOOL ASTInstallHookNamed(NSString *clsName, SEL sel, IMP replacement, IMP _Nullable * _Nullable original);
BOOL ASTInstallClassHookNamed(NSString *clsName, SEL sel, IMP replacement, IMP _Nullable * _Nullable original);

// Dynamic hooks keep their own original-IMP table so one replacement can serve many classes.
void ASTStoreOrig(NSMutableDictionary *map, Class cls, SEL sel, IMP imp);
IMP _Nullable ASTLoadOrig(NSMutableDictionary *map, id receiver, SEL sel, BOOL classMethod);
BOOL ASTClassDefines(Class cls, SEL sel, BOOL classMethod);
BOOL ASTSwizzleDynamic(Class cls, SEL sel, IMP replacement, NSMutableDictionary *map, BOOL classMethod);
NSArray<NSString *> *ASTClassNamesContaining(NSString *needle);

NS_ASSUME_NONNULL_END
