//
//  FLEXPersistentBoolOverrides.m
//  fleXD
//

#import "FLEXPersistentBoolOverrides.h"
#import <objc/runtime.h>

static NSString * const kOverridesKey = @"com.flipboard.FLEX.persistent_bool_overrides";

static BOOL FLEXAlwaysYES(id self, SEL _cmd) {
    return YES;
}

static NSString *FLEXOverrideKey(Class cls, SEL sel, BOOL isInstance) {
    if (!cls || !sel) return nil;
    return [NSString stringWithFormat:@"%@%@%@",
            NSStringFromClass(cls),
            isInstance ? @"-" : @"+",
            NSStringFromSelector(sel)];
}

@implementation FLEXPersistentBoolOverrides

+ (instancetype)shared {
    static FLEXPersistentBoolOverrides *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [self new];
    });
    return instance;
}

+ (NSMutableDictionary<NSString *, NSString *> *)storedOverrides {
    NSDictionary *dict = [NSUserDefaults.standardUserDefaults dictionaryForKey:kOverridesKey];
    return dict ? [dict mutableCopy] : [NSMutableDictionary dictionary];
}

+ (void)saveOverrides:(NSDictionary *)overrides {
    [NSUserDefaults.standardUserDefaults setObject:overrides forKey:kOverridesKey];
}

+ (void)reapplyAll {
    NSDictionary *overrides = [self storedOverrides];
    for (NSString *key in overrides) {
        // Format: ClassName-selector or ClassName+selector
        NSRange range = [key rangeOfString:@"-" options:NSBackwardsSearch];
        if (range.location == NSNotFound) {
            range = [key rangeOfString:@"+" options:NSBackwardsSearch];
        }
        if (range.location == NSNotFound) continue;

        NSString *className = [key substringToIndex:range.location];
        BOOL isInstance = [key characterAtIndex:range.location] == '-';
        NSString *selName = [key substringFromIndex:range.location + 1];

        Class cls = NSClassFromString(className);
        SEL sel = NSSelectorFromString(selName);
        if (!cls || !sel) continue;

        Method method = isInstance ? class_getInstanceMethod(cls, sel) : class_getClassMethod(cls, sel);
        if (!method) continue;

        method_setImplementation(method, (IMP)FLEXAlwaysYES);
    }
}

+ (BOOL)isOverriddenForClass:(Class)cls selector:(SEL)sel isInstanceMethod:(BOOL)isInstance {
    NSString *key = FLEXOverrideKey(cls, sel, isInstance);
    if (!key) return NO;
    return [self storedOverrides][key] != nil;
}

+ (BOOL)setForceYES:(BOOL)forceYES
           forClass:(Class)cls
           selector:(SEL)sel
   isInstanceMethod:(BOOL)isInstance
              error:(NSError **)error {
    if (!cls || !sel) {
        if (error) *error = [NSError errorWithDomain:@"FLEX" code:1 userInfo:@{NSLocalizedDescriptionKey: @"Invalid class or selector"}];
        return NO;
    }

    Method method = isInstance ? class_getInstanceMethod(cls, sel) : class_getClassMethod(cls, sel);
    if (!method) {
        if (error) *error = [NSError errorWithDomain:@"FLEX" code:2 userInfo:@{NSLocalizedDescriptionKey: @"Method not found"}];
        return NO;
    }

    // Only zero-arg methods (self, _cmd)
    unsigned int argCount = method_getNumberOfArguments(method);
    if (argCount != 2) {
        if (error) *error = [NSError errorWithDomain:@"FLEX" code:3 userInfo:@{NSLocalizedDescriptionKey: @"Only zero-argument methods can be forced"}];
        return NO;
    }

    const char *types = method_getTypeEncoding(method);
    if (!types || (types[0] != 'B' && types[0] != 'c' && types[0] != 'C')) {
        if (error) *error = [NSError errorWithDomain:@"FLEX" code:4 userInfo:@{NSLocalizedDescriptionKey: @"Method does not return BOOL"}];
        return NO;
    }

    NSString *key = FLEXOverrideKey(cls, sel, isInstance);
    NSMutableDictionary *overrides = [self storedOverrides];

    if (forceYES) {
        method_setImplementation(method, (IMP)FLEXAlwaysYES);
        overrides[key] = @"YES";
    } else {
        // We cannot easily restore the original IMP after process restart,
        // but for the current session we just remove the override so the
        // next launch will not re-apply it. In the current session the method
        // stays forced until relaunch (acceptable for a debug tool).
        [overrides removeObjectForKey:key];
    }

    [self saveOverrides:overrides];
    return YES;
}

+ (NSArray<NSString *> *)allOverrideKeys {
    return [[self storedOverrides].allKeys sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
}

+ (BOOL)removeSavedOverrideForKey:(NSString *)key {
    NSMutableDictionary *overrides = [self storedOverrides];
    if (overrides[key] == nil) {
        return NO;
    }

    [overrides removeObjectForKey:key];
    [self saveOverrides:overrides];
    return YES;
}

+ (void)clearAll {
    [self saveOverrides:@{}];
}

@end
