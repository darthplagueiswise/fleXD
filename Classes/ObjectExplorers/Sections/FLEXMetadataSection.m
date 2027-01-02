//
//  FLEXMetadataSection.m
//
//  Copyright (c) Flipboard (2014-2016); FLEX Team (2020-2026).
//  All rights reserved.
//
//  Redistribution and use in source and binary forms, with or without modification,
//  are permitted provided that the following conditions are met:
//
//  * Redistributions of source code must retain the above copyright notice, this
//    list of conditions and the following disclaimer.
//
//  * Redistributions in binary form must reproduce the above copyright notice, this
//    list of conditions and the following disclaimer in the documentation and/or
//    other materials provided with the distribution.
//
//  * Neither the name of Flipboard nor the names of its
//    contributors may be used to endorse or promote products derived from
//    this software without specific prior written permission.
//
//  * You must NOT include this project in an application to be submitted
//    to the App Store™, as this project uses too many private APIs.
//
//  THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
//  ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
//  WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
//  DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR
//  ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
//  (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
//  LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON
//  ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
//  (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
//  SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

#import "FLEXMetadataSection.h"
#import "FLEXTableView.h"
#import "FLEXTableViewCell.h"
#import "FLEXObjectExplorerFactory.h"
#import "FLEXFieldEditorViewController.h"
#import "FLEXMethodCallingViewController.h"
#import "FLEXPersistentBoolOverrides.h"
#import "FLEXMethod.h"
#import "FLEXProperty.h"
#import "FLEXPropertyAttributes.h"
#import "FLEXIvar.h"
#import "NSArray+FLEX.h"
#import "FLEXRuntime+UIKitHelpers.h"
#import "FLEXColor.h"
#import "NSUserDefaults+FLEX.h"

@protocol FLEXMetadataReloading <NSObject>
- (void)fullyReloadData;
@end

@interface FLEXMetadataSection ()
@property (nonatomic, readonly) FLEXObjectExplorer *explorer;
/// Filtered
@property (nonatomic, copy) NSArray<id<FLEXRuntimeMetadata>> *metadata;
/// Unfiltered
@property (nonatomic, copy) NSArray<id<FLEXRuntimeMetadata>> *allMetadata;
/// Keep the unsearched and searched lists separate for both kinds of rows.
@property (nonatomic, copy) NSArray<id<FLEXRuntimeMetadata>> *allHiddenMetadata;
@property (nonatomic, copy) NSArray<id<FLEXRuntimeMetadata>> *hiddenMetadata;
@end

@implementation FLEXMetadataSection

#pragma mark - Initialization

+ (instancetype)explorer:(FLEXObjectExplorer *)explorer kind:(FLEXMetadataKind)metadataKind {
    return [[self alloc] initWithExplorer:explorer kind:metadataKind];
}

- (id)initWithExplorer:(FLEXObjectExplorer *)explorer kind:(FLEXMetadataKind)metadataKind {
    self = [super init];
    if (self) {
        _explorer = explorer;
        _metadataKind = metadataKind;

        [self reloadData];
    }

    return self;
}

#pragma mark - Private

// Both lists are snapshots of the current scope. A text search should not
// turn ordinary matches into hidden rows.
- (NSString *)kindKey {
    switch (self.metadataKind) {
        case FLEXMetadataKindProperties: return @"properties";
        case FLEXMetadataKindClassProperties: return @"classProperties";
        case FLEXMetadataKindIvars: return @"ivars";
        case FLEXMetadataKindMethods: return @"methods";
        case FLEXMetadataKindClassMethods: return @"classMethods";
        default: return nil;
    }
}

- (NSArray<id<FLEXRuntimeMetadata>> *)computeHiddenMetadata {
    NSString *kind = self.kindKey;
    if (!kind || !NSUserDefaults.standardUserDefaults.flex_explorerShowsHiddenMetadata) {
        return @[];
    }

    NSMutableSet<NSString *> *seen = [NSMutableSet setWithSet:self.excludedMetadata ?: [NSSet set]];
    for (id<FLEXRuntimeMetadata> entry in self.allMetadata) {
        if (entry.name.length) [seen addObject:entry.name];
    }

    NSMutableArray *rows = [NSMutableArray array];
    for (id<FLEXRuntimeMetadata> entry in [self.explorer rawMetadataForCurrentScopeKind:kind]) {
        NSString *name = entry.name;
        if (!name.length || [seen containsObject:name]) continue;
        [seen addObject:name];
        [rows addObject:entry];
    }
    return rows.copy;
}

- (BOOL)isHiddenRow:(NSInteger)row {
    if (row < 0 || (NSUInteger)row < self.metadata.count) return NO;
    return (NSUInteger)row - self.metadata.count < self.hiddenMetadata.count;
}

- (id<FLEXRuntimeMetadata>)metadataForRow:(NSInteger)row {
    if (row < 0) return nil;
    NSUInteger index = (NSUInteger)row;
    if (index < self.metadata.count) return self.metadata[index];
    index -= self.metadata.count;
    return index < self.hiddenMetadata.count ? self.hiddenMetadata[index] : nil;
}

- (NSString *)titleWithBaseName:(NSString *)baseName {
    unsigned long totalCount = self.allMetadata.count + self.allHiddenMetadata.count;
    unsigned long filteredCount = self.metadata.count + self.hiddenMetadata.count;

    if (totalCount == filteredCount) {
        return [baseName stringByAppendingFormat:@" (%lu)", totalCount];
    } else {
        return [baseName stringByAppendingFormat:@" (%lu of %lu)", filteredCount, totalCount];
    }
}

- (UITableViewCellAccessoryType)accessoryTypeForRow:(NSInteger)row {
    if ([self isHiddenRow:row]) return UITableViewCellAccessoryNone;
    return [[self metadataForRow:row] suggestedAccessoryTypeWithTarget:self.explorer.object];
}

#pragma mark - Public

- (void)setExcludedMetadata:(NSSet<NSString *> *)excludedMetadata {
    _excludedMetadata = excludedMetadata;
    [self reloadData];
}

#pragma mark - Overrides

- (NSString *)titleForRow:(NSInteger)row {
    if ([self isHiddenRow:row]) return [[self metadataForRow:row] name];
    return [[self metadataForRow:row] description];
}

- (NSString *)subtitleForRow:(NSInteger)row {
    if ([self isHiddenRow:row]) return @"hidden • tap to show";
    return [[self metadataForRow:row] previewWithTarget:self.explorer.object];
}

- (NSString *)title {
    switch (self.metadataKind) {
        case FLEXMetadataKindProperties:
            return [self titleWithBaseName:@"Properties"];
        case FLEXMetadataKindClassProperties:
            return [self titleWithBaseName:@"Class Properties"];
        case FLEXMetadataKindIvars:
            return [self titleWithBaseName:@"Ivars"];
        case FLEXMetadataKindMethods:
            return [self titleWithBaseName:@"Methods"];
        case FLEXMetadataKindClassMethods:
            return [self titleWithBaseName:@"Class Methods"];
        case FLEXMetadataKindClassHierarchy:
            return [self titleWithBaseName:@"Class Hierarchy"];
        case FLEXMetadataKindProtocols:
            return [self titleWithBaseName:@"Protocols"];
        case FLEXMetadataKindOther:
            return @"Miscellaneous";
    }
}

- (NSInteger)numberOfRows {
    return self.metadata.count + self.hiddenMetadata.count;
}

- (void)setFilterText:(NSString *)filterText {
    super.filterText = filterText;

    if (!self.filterText.length) {
        self.metadata = self.allMetadata;
        self.hiddenMetadata = self.allHiddenMetadata;
    } else {
        self.hiddenMetadata = [self.allHiddenMetadata flex_filtered:^BOOL(id<FLEXRuntimeMetadata> obj, NSUInteger idx) {
            return [obj.name localizedCaseInsensitiveContainsString:self.filterText];
        }];
        self.metadata = [self.allMetadata flex_filtered:^BOOL(id<FLEXRuntimeMetadata> obj, NSUInteger idx) {
            return [obj.description localizedCaseInsensitiveContainsString:self.filterText];
        }];
    }
}

- (void)reloadData {
    switch (self.metadataKind) {
        case FLEXMetadataKindProperties:
            self.allMetadata = self.explorer.properties;
            break;
        case FLEXMetadataKindClassProperties:
            self.allMetadata = self.explorer.classProperties;
            break;
        case FLEXMetadataKindIvars:
            self.allMetadata = self.explorer.ivars;
            break;
        case FLEXMetadataKindMethods:
            self.allMetadata = self.explorer.methods;
            break;
        case FLEXMetadataKindClassMethods:
            self.allMetadata = self.explorer.classMethods;
            break;
        case FLEXMetadataKindProtocols:
            self.allMetadata = self.explorer.conformedProtocols;
            break;
        case FLEXMetadataKindClassHierarchy:
            self.allMetadata = self.explorer.classHierarchy;
            break;
        case FLEXMetadataKindOther:
            self.allMetadata = @[self.explorer.instanceSize, self.explorer.imageName];
            break;
    }

    // Remove excluded metadata
    if (self.excludedMetadata.count) {
        id filterBlock = ^BOOL(id<FLEXRuntimeMetadata> obj, NSUInteger idx) {
            return ![self.excludedMetadata containsObject:obj.name];
        };

        // Filter exclusions and sort
        self.allMetadata = [[self.allMetadata flex_filtered:filterBlock]
            sortedArrayUsingSelector:@selector(compare:)
        ];
    }

    // Rows that exist on this class but are not in the visible list.
    // Informational only: shown greyed so the user can see what is hidden.
    self.allHiddenMetadata = [self computeHiddenMetadata];

    // Re-filter data
    self.filterText = self.filterText;
}

- (BOOL)canSelectRow:(NSInteger)row {
    if (![self metadataForRow:row]) return NO;
    if ([self isHiddenRow:row]) return YES;
    UITableViewCellAccessoryType accessory = [self accessoryTypeForRow:row];
    return accessory == UITableViewCellAccessoryDisclosureIndicator ||
        accessory == UITableViewCellAccessoryDetailDisclosureButton;
}

- (void (^)(__kindof UIViewController *))didSelectRowAction:(NSInteger)row {
    if (![self isHiddenRow:row]) return nil;

    id metadata = [self metadataForRow:row];
    NSString *name = [metadata respondsToSelector:@selector(name)] ? [metadata name] : nil;
    NSString *kind = [self kindKey];
    if (!name.length || !kind) return nil;

    if ((NSUInteger)self.explorer.classScope >= self.explorer.classHierarchyClasses.count) return nil;
    Class cls = self.explorer.classHierarchyClasses[self.explorer.classScope];
    NSString *key = [NSString stringWithFormat:@"%@|%@|%@", NSStringFromClass(cls), kind, name];
    NSMutableSet *set = [NSUserDefaults.standardUserDefaults.flex_promotedMetadata mutableCopy] ?: [NSMutableSet set];
    [set addObject:key];
    NSUserDefaults.standardUserDefaults.flex_promotedMetadata = set;

    // Promote only. The row becomes a normal row on reload; we do not push a VC here.
    return ^(UIViewController *host) {
        if ([host respondsToSelector:@selector(fullyReloadData)]) {
            [(id<FLEXMetadataReloading>)host fullyReloadData];
        }
    };
}

- (NSString *)reuseIdentifierForRow:(NSInteger)row {
    if ([self isHiddenRow:row]) return kFLEXCodeFontCell;
    return [[self metadataForRow:row] reuseIdentifierWithTarget:self.explorer.object] ?: kFLEXCodeFontCell;
}

- (UIViewController *)viewControllerToPushForRow:(NSInteger)row {
    if ([self isHiddenRow:row]) return nil;
    return [[self metadataForRow:row] viewerWithTarget:self.explorer.object];
}

- (void (^)(__kindof UIViewController *))didPressInfoButtonAction:(NSInteger)row {
    return ^(UIViewController *host) {
        [host.navigationController pushViewController:[self editorForRow:row] animated:YES];
    };
}

- (UIViewController *)editorForRow:(NSInteger)row {
    if ((NSUInteger)row >= self.metadata.count) return nil;
    return [self.metadata[row] editorWithTarget:self.explorer.object section:self];
}

- (void)configureCell:(__kindof FLEXTableViewCell *)cell forRow:(NSInteger)row {
    BOOL hidden = [self isHiddenRow:row];
    id metadata = [self metadataForRow:row];

    cell.titleLabel.text = hidden ? [metadata name] : [self titleForRow:row];
    cell.subtitleLabel.text = hidden ? @"hidden • tap to show" : [self subtitleForRow:row];
    cell.accessoryType = hidden ? UITableViewCellAccessoryNone : [self accessoryTypeForRow:row];
    cell.accessoryView = nil;

    if (hidden) {
        cell.titleLabel.textColor = FLEXColor.mutedTextColor;
        cell.subtitleLabel.textColor = FLEXColor.mutedTextColor;
        return;
    }
    cell.titleLabel.textColor = FLEXColor.primaryTextColor;
    cell.subtitleLabel.textColor = FLEXColor.deemphasizedTextColor;

    id target = self.explorer.object;
    Class cls = nil;
    SEL sel = nil;
    BOOL isInstance = YES;
    BOOL isBool = NO;

    if ([metadata isKindOfClass:[FLEXMethod class]]) {
        FLEXMethod *method = metadata;
        if (method.numberOfArguments == 2) {
            const char *ret = method.returnType;
            isBool = ret && (ret[0] == 'B' || ret[0] == 'c' || ret[0] == 'C');
            if (isBool) {
                cls = method.isInstanceMethod ? [target class] : (object_isClass(target) ? target : [target class]);
                sel = method.selector;
                isInstance = method.isInstanceMethod;
            }
        }
    } else if ([metadata isKindOfClass:[FLEXProperty class]]) {
        FLEXProperty *prop = metadata;
        const char *enc = prop.attributes.typeEncoding.UTF8String;
        isBool = enc && (enc[0] == 'B' || enc[0] == 'c' || enc[0] == 'C');
        if (isBool && prop.likelyGetterExists) {
            cls = prop.isClassProperty ? (object_isClass(target) ? target : [target class]) : [target class];
            sel = prop.likelyGetter;
            isInstance = !prop.isClassProperty;
        }
    }

    if (isBool && cls && sel) {
        BOOL overridden = [FLEXPersistentBoolOverrides isOverriddenForClass:cls selector:sel isInstanceMethod:isInstance];
        BOOL current = overridden;

        if (!overridden && [target respondsToSelector:sel]) {
            // Best-effort read of current value
            NSMethodSignature *sig = [target methodSignatureForSelector:sel];
            if (sig && sig.methodReturnLength <= sizeof(BOOL)) {
                NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
                inv.selector = sel;
                [inv invokeWithTarget:target];
                [inv getReturnValue:&current];
            }
        }

        UISwitch *sw = [[UISwitch alloc] init];
        sw.on = current;
        if (overridden) {
            sw.onTintColor = [UIColor systemOrangeColor];
            cell.subtitleLabel.text = [cell.subtitleLabel.text stringByAppendingString:@" • override"];
        }
        sw.tag = row;
        [sw addTarget:self action:@selector(boolSwitchChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        cell.accessoryType = UITableViewCellAccessoryNone;
    }
}

- (void)boolSwitchChanged:(UISwitch *)sw {
    NSInteger row = sw.tag;
    if (row < 0 || row >= (NSInteger)self.metadata.count) return;

    id metadata = self.metadata[row];
    id target = self.explorer.object;
    Class cls = nil;
    SEL sel = nil;
    BOOL isInstance = YES;

    if ([metadata isKindOfClass:[FLEXMethod class]]) {
        FLEXMethod *method = metadata;
        cls = method.isInstanceMethod ? [target class] : (object_isClass(target) ? target : [target class]);
        sel = method.selector;
        isInstance = method.isInstanceMethod;
    } else if ([metadata isKindOfClass:[FLEXProperty class]]) {
        FLEXProperty *prop = metadata;
        cls = prop.isClassProperty ? (object_isClass(target) ? target : [target class]) : [target class];
        sel = prop.likelyGetter;
        isInstance = !prop.isClassProperty;
    }

    if (!cls || !sel) return;

    NSError *err = nil;
    [FLEXPersistentBoolOverrides setForceYES:sw.on forClass:cls selector:sel isInstanceMethod:isInstance error:&err];
    [self reloadData:YES];
}

- (NSString *)menuSubtitleForRow:(NSInteger)row {
    if ([self isHiddenRow:row]) return @"";
    return [[self metadataForRow:row] contextualSubtitleWithTarget:self.explorer.object];
}

- (NSArray<UIMenuElement *> *)menuItemsForRow:(NSInteger)row sender:(UIViewController *)sender {
    if ((NSUInteger)row >= self.metadata.count) return @[];
    NSArray<UIMenuElement *> *existingItems = [super menuItemsForRow:row sender:sender];

    // These two metadata kinds don't any of the additional options below
    switch (self.metadataKind) {
        case FLEXMetadataKindClassHierarchy:
        case FLEXMetadataKindOther:
            return existingItems;

        default: break;
    }

    id<FLEXRuntimeMetadata> metadata = self.metadata[row];
    NSMutableArray<UIMenuElement *> *menuItems = [NSMutableArray new];

    [menuItems addObject:[UIAction
        actionWithTitle:@"Explore Metadata"
        image:nil
        identifier:nil
        handler:^(__kindof UIAction *action) {
            [sender.navigationController pushViewController:[FLEXObjectExplorerFactory
                explorerViewControllerForObject:metadata
            ] animated:YES];
        }
    ]];

    // Long-press: remove override if one is active
    Class cls = nil;
    SEL sel = nil;
    BOOL isInstance = YES;
    if ([metadata isKindOfClass:[FLEXMethod class]]) {
        FLEXMethod *method = metadata;
        cls = method.isInstanceMethod ? [self.explorer.object class] : (object_isClass(self.explorer.object) ? self.explorer.object : [self.explorer.object class]);
        sel = method.selector;
        isInstance = method.isInstanceMethod;
    } else if ([metadata isKindOfClass:[FLEXProperty class]]) {
        FLEXProperty *prop = metadata;
        cls = prop.isClassProperty ? (object_isClass(self.explorer.object) ? self.explorer.object : [self.explorer.object class]) : [self.explorer.object class];
        sel = prop.likelyGetter;
        isInstance = !prop.isClassProperty;
    }
    if (cls && sel && [FLEXPersistentBoolOverrides isOverriddenForClass:cls selector:sel isInstanceMethod:isInstance]) {
        [menuItems addObject:[UIAction
            actionWithTitle:@"Remove Override"
            image:nil
            identifier:nil
            handler:^(__kindof UIAction *action) {
                [FLEXPersistentBoolOverrides setForceYES:NO forClass:cls selector:sel isInstanceMethod:isInstance error:nil];
                [self reloadData:YES];
            }
        ]];
    }
    [menuItems addObjectsFromArray:[metadata
        additionalActionsWithTarget:self.explorer.object sender:sender
    ]];
    [menuItems addObjectsFromArray:existingItems];

    return menuItems.copy;
}

- (NSArray<NSString *> *)copyMenuItemsForRow:(NSInteger)row {
    if ((NSUInteger)row >= self.metadata.count) return @[];
    return [self.metadata[row] copiableMetadataWithTarget:self.explorer.object];
}

@end
