//
//  FLEXPersistentBoolOverrides.h
//  fleXD
//
//  Persistent overrides that force zero-argument BOOL methods to return YES.
//  Survives cold launches.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface FLEXPersistentBoolOverrides : NSObject

+ (instancetype)shared;

/// Re-applies every saved override. Call once early (e.g. from +load).
+ (void)reapplyAll;

/// Whether a force-YES override is currently active for this class/selector.
+ (BOOL)isOverriddenForClass:(Class)cls selector:(SEL)sel isInstanceMethod:(BOOL)isInstance;

/// Install or remove a force-YES override. The change is saved to NSUserDefaults
/// and takes effect immediately. Only zero-argument BOOL methods are supported.
+ (BOOL)setForceYES:(BOOL)forceYES
           forClass:(Class)cls
           selector:(SEL)sel
   isInstanceMethod:(BOOL)isInstance
              error:(NSError * _Nullable * _Nullable)error;

/// All currently saved override keys (format: ClassName-selector or ClassName+selector).
+ (NSArray<NSString *> *)allOverrideKeys;

/// Remove a saved record by key, even if the class is no longer loaded.
+ (BOOL)removeSavedOverrideForKey:(NSString *)key;

/// Clear the saved records. Live overrides expire at relaunch.
+ (void)clearAll;

@end

NS_ASSUME_NONNULL_END
