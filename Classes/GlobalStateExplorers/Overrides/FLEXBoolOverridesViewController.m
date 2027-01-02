//
//  FLEXBoolOverridesViewController.m
//  fleXD
//

#import "FLEXBoolOverridesViewController.h"
#import "FLEXPersistentBoolOverrides.h"
#import "FLEXTableViewCell.h"
#import "UIBarButtonItem+FLEX.h"

@interface FLEXBoolOverridesViewController () <FLEXSearchResultsUpdating>
@property (nonatomic, copy) NSArray<NSString *> *displayedKeys;
@end

@implementation FLEXBoolOverridesViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"BOOL Overrides";
    self.showsSearchBar = YES;
    [self addToolbarItems:@[
        [UIBarButtonItem flex_itemWithTitle:@"Clear Saved" target:self action:@selector(clearAll)]
    ]];
    [self.tableView registerClass:[FLEXTableViewCell class] forCellReuseIdentifier:@"Cell"];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self updateSearchResults:self.searchText];
}

- (void)updateSearchResults:(NSString *)newText {
    NSArray<NSString *> *keys = [FLEXPersistentBoolOverrides allOverrideKeys];
    if (newText.length) {
        keys = [keys filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSString *key, NSDictionary *bindings) {
            return [key localizedCaseInsensitiveContainsString:newText];
        }]];
    }

    self.displayedKeys = keys;
    [self.tableView reloadData];
}

- (void)clearAll {
    if (![FLEXPersistentBoolOverrides allOverrideKeys].count) {
        return;
    }

    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"Clear saved overrides?"
        message:@"Changes in the current session expire when the app restarts."
        preferredStyle:UIAlertControllerStyleAlert
    ];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Clear Saved" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [FLEXPersistentBoolOverrides clearAll];
        [weakSelf updateSearchResults:weakSelf.searchText];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - Table

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.displayedKeys.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"Removing a saved override takes effect on the next launch.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    FLEXTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"Cell" forIndexPath:indexPath];
    cell.titleLabel.text = self.displayedKeys[indexPath.row];
    cell.subtitleLabel.text = @"Force YES • Saved";
    cell.accessoryType = UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete && indexPath.row < (NSInteger)self.displayedKeys.count) {
        [FLEXPersistentBoolOverrides removeSavedOverrideForKey:self.displayedKeys[indexPath.row]];
        [self updateSearchResults:self.searchText];
    }
}

@end
