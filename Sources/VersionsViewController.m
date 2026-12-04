#import "VersionsViewController.h"

@interface VersionsViewController ()
@property (nonatomic, strong) NSDictionary *app;
@property (nonatomic, strong) NSArray<NSDictionary *> *versions;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@end

@implementation VersionsViewController

- (instancetype)initWithApp:(NSDictionary *)app {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _app = app;
        _versions = @[];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.app[@"trackName"];
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.semanticContentAttribute = UISemanticContentAttributeForceRightToLeft;

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spinner.hidesWhenStopped = YES;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:self.spinner];

    [self loadVersions];
}

#pragma mark - Loading

- (void)loadVersions {
    id trackId = self.app[@"trackId"];
    if (!trackId) {
        [self showMessage:@"معرّف التطبيق غير موجود"];
        return;
    }

    NSString *urlString = [NSString stringWithFormat:@"https://api.timbrd.com/apple/app-version/index.php?id=%@", trackId];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlString]];
    request.timeoutInterval = 20;

    [self.spinner startAnimating];

    __weak typeof(self) weakSelf = self;
    [[[NSURLSession sharedSession] dataTaskWithRequest:request
                                     completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? [(NSHTTPURLResponse *)response statusCode] : 0;

        if (error || !data || status != 200) {
            NSString *reason = error ? error.localizedDescription : [NSString stringWithFormat:@"HTTP %ld", (long)status];
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf.spinner stopAnimating];
                [weakSelf showMessage:[NSString stringWithFormat:@"تعذر جلب قائمة الإصدارات\n%@", reason]];
            });
            return;
        }

        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSArray *items = nil;
        if ([json isKindOfClass:[NSArray class]]) {
            items = json;
        } else if ([json isKindOfClass:[NSDictionary class]]) {
            id inner = json[@"data"];
            if ([inner isKindOfClass:[NSArray class]]) items = inner;
        }

        NSMutableArray *list = [NSMutableArray array];
        for (id obj in items) {
            if (![obj isKindOfClass:[NSDictionary class]]) continue;
            id v = obj[@"bundle_version"] ?: obj[@"version"];
            id e = obj[@"external_identifier"] ?: obj[@"external_id"];
            if (!v || !e) continue;
            id c = obj[@"created_at"];
            NSString *date = [c isKindOfClass:[NSString class]] ? c : @"";
            [list addObject:@{
                @"version": [NSString stringWithFormat:@"%@", v],
                @"evid": [NSString stringWithFormat:@"%@", e],
                @"date": date
            }];
        }

        [list sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            long long x = [a[@"evid"] longLongValue];
            long long y = [b[@"evid"] longLongValue];
            if (x == y) return NSOrderedSame;
            return x > y ? NSOrderedAscending : NSOrderedDescending;
        }];

        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf.spinner stopAnimating];
            weakSelf.versions = list;
            [weakSelf.tableView reloadData];
            if (list.count == 0) {
                [weakSelf showMessage:@"لم أجد إصدارات سابقة لهذا التطبيق"];
            }
        });
    }] resume];
}

- (void)showMessage:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"الإصدارات القديمة"
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"حسناً" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - Table

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    NSString *current = self.app[@"version"] ?: @"؟";
    return [NSString stringWithFormat:@"الإصدار الحالي في المتجر: %@", current];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.versions.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"versionCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"versionCell"];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }

    NSDictionary *item = self.versions[indexPath.row];
    cell.textLabel.text = [NSString stringWithFormat:@"الإصدار %@", item[@"version"]];

    NSString *date = item[@"date"];
    if (date.length > 10) date = [date substringToIndex:10];
    cell.detailTextLabel.text = date.length > 0
        ? [NSString stringWithFormat:@"المعرّف: %@  •  %@", item[@"evid"], date]
        : [NSString stringWithFormat:@"المعرّف: %@", item[@"evid"]];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *item = self.versions[indexPath.row];

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"الإصدار %@", item[@"version"]]
                                                                   message:[NSString stringWithFormat:@"معرّف الإصدار الخارجي:\n%@", item[@"evid"]]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"نسخ المعرّف" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [UIPasteboard generalPasteboard].string = item[@"evid"];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"إغلاق" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
