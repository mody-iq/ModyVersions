#import "SearchViewController.h"
#import "VersionsViewController.h"

@interface SearchViewController ()
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, strong) NSArray<NSDictionary *> *results;
@property (nonatomic, strong) NSCache *imageCache;
@property (nonatomic, strong) NSURLSessionDataTask *currentTask;
@property (nonatomic, strong) UIImage *placeholder;
@end

@implementation SearchViewController

- (instancetype)init {
    return [super initWithStyle:UITableViewStylePlain];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"الإصدارات القديمة";
    self.results = @[];
    self.imageCache = [[NSCache alloc] init];

    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(60, 60)];
    self.placeholder = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [[UIColor systemGray5Color] setFill];
        [ctx fillRect:CGRectMake(0, 0, 60, 60)];
    }];

    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = @"ابحث عن تطبيق";
    self.searchController.searchBar.delegate = self;
    self.searchController.searchBar.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.searchController.searchBar.semanticContentAttribute = UISemanticContentAttributeForceRightToLeft;
    self.navigationItem.searchController = self.searchController;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;
    self.tableView.semanticContentAttribute = UISemanticContentAttributeForceRightToLeft;
}

#pragma mark - Search

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
    [self performSearch:searchBar.text];
}

- (void)searchBarCancelButtonClicked:(UISearchBar *)searchBar {
    [self.currentTask cancel];
    self.results = @[];
    [self.tableView reloadData];
}

- (void)performSearch:(NSString *)term {
    NSString *trimmed = [term stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return;

    [self.currentTask cancel];

    NSString *country = [[NSLocale currentLocale] objectForKey:NSLocaleCountryCode];
    if (country.length == 0) country = @"US";

    NSURLComponents *components = [NSURLComponents componentsWithString:@"https://itunes.apple.com/search"];
    components.queryItems = @[
        [NSURLQueryItem queryItemWithName:@"term" value:trimmed],
        [NSURLQueryItem queryItemWithName:@"entity" value:@"software"],
        [NSURLQueryItem queryItemWithName:@"limit" value:@"25"],
        [NSURLQueryItem queryItemWithName:@"country" value:country]
    ];

    __weak typeof(self) weakSelf = self;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithURL:components.URL
                                                             completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (error) {
            if (error.code == NSURLErrorCancelled) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf showError:error.localizedDescription];
            });
            return;
        }

        NSDictionary *json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        NSArray *items = [json isKindOfClass:[NSDictionary class]] ? json[@"results"] : nil;
        if (![items isKindOfClass:[NSArray class]]) items = @[];

        dispatch_async(dispatch_get_main_queue(), ^{
            weakSelf.results = items;
            [weakSelf.tableView reloadData];
            if (items.count == 0) {
                [weakSelf showError:@"لا توجد نتائج"];
            }
        });
    }];
    self.currentTask = task;
    [task resume];
}

- (void)showError:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"الإصدارات القديمة"
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"حسناً" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - Table

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.results.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"appCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"appCell"];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.imageView.layer.cornerRadius = 12;
        cell.imageView.layer.masksToBounds = YES;
    }

    NSDictionary *item = self.results[indexPath.row];
    cell.textLabel.text = item[@"trackName"];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@  •  الإصدار %@",
                                 item[@"bundleId"] ?: @"",
                                 item[@"version"] ?: @"؟"];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];

    NSString *urlString = item[@"artworkUrl60"];
    UIImage *cached = urlString ? [self.imageCache objectForKey:urlString] : nil;
    cell.imageView.image = cached ?: self.placeholder;

    if (!cached && urlString) {
        NSNumber *trackId = item[@"trackId"];
        __weak typeof(self) weakSelf = self;
        [[[NSURLSession sharedSession] dataTaskWithURL:[NSURL URLWithString:urlString]
                                     completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            UIImage *image = data ? [UIImage imageWithData:data] : nil;
            if (!image) return;
            [weakSelf.imageCache setObject:image forKey:urlString];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (indexPath.row >= (NSInteger)weakSelf.results.count) return;
                NSDictionary *current = weakSelf.results[indexPath.row];
                if (![current[@"trackId"] isEqual:trackId]) return;
                UITableViewCell *visible = [weakSelf.tableView cellForRowAtIndexPath:indexPath];
                visible.imageView.image = image;
                [visible setNeedsLayout];
            });
        }] resume];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *item = self.results[indexPath.row];
    VersionsViewController *vc = [[VersionsViewController alloc] initWithApp:item];
    [self.navigationController pushViewController:vc animated:YES];
}

@end
