#import "ASTHookRegistry.h"
#import "ASTLogger.h"
#import <UIKit/UIKit.h>

static NSMutableDictionary<NSString *, NSMutableDictionary *> *astRegistry = nil;

static NSObject *ASTRegistryLock(void) {
    static NSObject *lock = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock = [NSObject new]; });
    return lock;
}

static NSString *ASTKey(Class cls, SEL sel) {
    return [NSString stringWithFormat:@"%@|%@", NSStringFromClass(cls), NSStringFromSelector(sel)];
}

void ASTHookRecord(NSString *name, ASTHookState state, NSString *detail) {
    if (!name.length) return;
    @synchronized (ASTRegistryLock()) {
        if (!astRegistry) astRegistry = [NSMutableDictionary dictionary];
        NSMutableDictionary *row = [NSMutableDictionary dictionary];
        row[@"name"] = name;
        row[@"ok"] = @(state == ASTHookStateInstalled);
        row[@"state"] = @(state);
        row[@"detail"] = detail ?: @"";
        astRegistry[name] = row;
    }
}
void ASTHookOK(NSString *name, NSString *detail) { ASTHookRecord(name, ASTHookStateInstalled, detail); }
void ASTHookMissing(NSString *name, NSString *detail) { ASTHookRecord(name, ASTHookStateMissing, detail); }

NSArray<NSDictionary<NSString *, id> *> *ASTHookList(void) {
    NSArray<NSDictionary *> *rows = nil;
    @synchronized (ASTRegistryLock()) {
        rows = [astRegistry.allValues copy] ?: @[];
    }
    return [rows sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [(NSString *)a[@"name"] compare:(NSString *)b[@"name"]];
    }];
}

Class ASTClass(NSString *name) {
    if (![name isKindOfClass:NSString.class] || name.length == 0) return Nil;
    return objc_getClass(name.UTF8String);
}

BOOL ASTInstallHook(Class cls, SEL sel, IMP replacement, IMP *original) {
    if (!cls || !sel || !replacement) return NO;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NO;
    IMP orig = method_getImplementation(m);
    const char *types = method_getTypeEncoding(m);
    if (!class_addMethod(cls, sel, replacement, types)) {
        method_setImplementation(m, replacement);
    }
    if (original) *original = orig;
    return YES;
}

BOOL ASTInstallClassHook(Class cls, SEL sel, IMP replacement, IMP *original) {
    if (!cls || !sel || !replacement) return NO;
    Class meta = object_getClass((id)cls);
    Method m = class_getClassMethod(cls, sel);
    if (!m) return NO;
    IMP orig = method_getImplementation(m);
    const char *types = method_getTypeEncoding(m);
    if (!class_addMethod(meta, sel, replacement, types)) {
        method_setImplementation(m, replacement);
    }
    if (original) *original = orig;
    return YES;
}

BOOL ASTInstallHookNamed(NSString *clsName, SEL sel, IMP replacement, IMP *original) {
    return ASTInstallHook(ASTClass(clsName), sel, replacement, original);
}
BOOL ASTInstallClassHookNamed(NSString *clsName, SEL sel, IMP replacement, IMP *original) {
    return ASTInstallClassHook(ASTClass(clsName), sel, replacement, original);
}

void ASTStoreOrig(NSMutableDictionary *map, Class cls, SEL sel, IMP imp) {
    if (!map || !cls || !sel || !imp) return;
    @synchronized (map) {
        map[ASTKey(cls, sel)] = [NSValue valueWithPointer:imp];
    }
}

IMP ASTLoadOrig(NSMutableDictionary *map, id receiver, SEL sel, BOOL classMethod) {
    if (!map || !receiver || !sel) return NULL;
    Class c = classMethod ? (Class)receiver : [receiver class];
    SEL probe = classMethod ? sel : sel;
    @synchronized (map) {
        while (c) {
            NSValue *v = map[ASTKey(c, probe)];
            if (v) return (IMP)v.pointerValue;
            c = class_getSuperclass(c);
        }
    }
    return NULL;
}

BOOL ASTClassDefines(Class cls, SEL sel, BOOL classMethod) {
    if (!cls || !sel) return NO;
    Class target = classMethod ? object_getClass((id)cls) : cls;
    unsigned int count = 0;
    Method *list = class_copyMethodList(target, &count);
    BOOL found = NO;
    if (list) {
        for (unsigned int i = 0; i < count; i++) {
            if (method_getName(list[i]) == sel) { found = YES; break; }
        }
        free(list);
    }
    return found;
}

BOOL ASTSwizzleDynamic(Class cls, SEL sel, IMP replacement, NSMutableDictionary *map, BOOL classMethod) {
    if (!cls || !sel || !replacement || !map) return NO;
    if (!ASTClassDefines(cls, sel, classMethod)) return NO;
    IMP orig = NULL;
    BOOL ok = classMethod ? ASTInstallClassHook(cls, sel, replacement, &orig) : ASTInstallHook(cls, sel, replacement, &orig);
    if (ok && orig) ASTStoreOrig(map, cls, sel, orig);
    return ok;
}

NSArray<NSString *> *ASTClassNamesContaining(NSString *needle) {
    if (needle.length == 0) return @[];
    int count = objc_getClassList(NULL, 0);
    if (count <= 0) return @[];
    Class *classes = (Class *)malloc(sizeof(Class) * (size_t)count);
    if (!classes) return @[];
    count = objc_getClassList(classes, count);
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (int i = 0; i < count; i++) {
        const char *raw = class_getName(classes[i]);
        if (!raw) continue;
        NSString *name = [NSString stringWithUTF8String:raw];
        if (name && [name containsString:needle]) [names addObject:name];
    }
    free(classes);
    return [[NSSet setWithArray:names].allObjects sortedArrayUsingSelector:@selector(compare:)];
}

