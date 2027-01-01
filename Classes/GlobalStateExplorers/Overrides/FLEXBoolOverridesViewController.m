//
//  FLEXBoolOverridesViewController.m
//  fleXD
//

#import "FLEXBoolOverridesViewController.h"
#import "FLEXPersistentBoolOverrides.h"
#import "FLEXTableViewCell.h"
#import "UIBarButtonItem+FLEX.h"

@implementation FLEXBoolOverridesViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"BOOL Overrides";
    self.showsSearchBar = YES;
    [self addToolbarItems:@[
        [UIBarButtonItem flex_itemWithTitle:@"Clear All" target:self action:@selector(clearAll)]
    ]];
    [self.tableView registerClass:[FLEXTableViewCell class] forCellReuseIdentifier:@"Cell"];
}

- (void)clearAll {
    [FLEXPersistentBoolOverrides clearAll];
    [self.tableView reloadData];
}

#pragma mark - Table

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [FLEXPersistentBoolOverrides allOverrideKeys].count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    FLEXTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"Cell" forIndexPath:indexPath];
    NSString *key = [FLEXPersistentBoolOverrides allOverrideKeys][indexPath.row];
    cell.titleLabel.text = key;
    cell.subtitleLabel.text = @"Force YES • override";
    cell.accessoryType = UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        NSString *key = [FLEXPersistentBoolOverrides allOverrideKeys][indexPath.row];
        // Parse and clear
        NSRange range = [key rangeOfString:@"-" options:NSBackwardsSearch];
        if (range.location == NSNotFound) range = [key rangeOfString:@"+" options:NSBackwardsSearch];
        if (range.location != NSNotFound) {
            NSString *className = [key substringToIndex:range.location];
            BOOL isInstance = [key characterAtIndex:range.location] == '-';
            NSString *selName = [key substringFromIndex:range.location + 1];
            Class cls = NSClassFromString(className);
            SEL sel = NSSelectorFromString(selName);
            if (cls && sel) {
                [FLEXPersistentBoolOverrides setForceYES:NO forClass:cls selector:sel isInstanceMethod:isInstance error:nil];
            }
        }
        [tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
    }
}

@end
