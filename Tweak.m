#import <UIKit/UIKit.h>
#import <objc/runtime.h>

@interface OneCfg : NSObject
+ (instancetype)shared;
- (NSString *)get:(NSString *)k def:(NSString *)d;
- (void)set:(NSString *)k v:(NSString *)v;
- (BOOL)getBool:(NSString *)k;
- (void)setBool:(NSString *)k v:(BOOL)v;
@end

@interface SynoClient : NSObject
+ (void)loginAndUpload:(NSString *)file base:(NSString *)base user:(NSString *)user
                  pass:(NSString *)pass dir:(NSString *)dir
            completion:(void (^)(BOOL ok, NSString *msg))done;
@end

@interface OneRec : NSObject
+ (NSMutableArray *)all;
+ (void)add:(NSString *)path title:(NSString *)title size:(long long)size thumb:(NSString *)thumb;
+ (BOOL)isUploaded:(NSString *)path;
+ (NSString *)decryptB64:(NSString *)b64;
+ (BOOL)titleUploaded:(NSString *)title;
@end

// ===================== 面板 =====================

@interface OnePanel : UIViewController <UITableViewDelegate, UITableViewDataSource>
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *files;
@property (nonatomic, strong) UITableView *table;
@property (nonatomic, strong) UILabel *status;
@property (nonatomic, strong) UIActivityIndicatorView *spin;
@property (nonatomic, assign) BOOL uploading;
@property (nonatomic, strong) NSMutableSet<NSString *> *sel;
@end

@implementation OnePanel

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"ONE 上传";
    self.view.backgroundColor = [UIColor systemBackgroundColor];

    self.status = [[UILabel alloc] initWithFrame:CGRectZero];
    self.status.font = [UIFont systemFontOfSize:12];
    self.status.numberOfLines = 3;
    self.status.textColor = [UIColor secondaryLabelColor];
    self.status.text = @"设置好群晖地址/账号/密码，点右上角「上传」。";

    self.spin = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    [self.spin stopAnimating];

    self.table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.table.delegate = self;
    self.table.dataSource = self;

    for (UIView *v in @[self.status, self.spin, self.table]) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:v];
    }
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.status.topAnchor constraintEqualToAnchor:g.topAnchor constant:8],
        [self.status.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [self.status.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],

        [self.spin.topAnchor constraintEqualToAnchor:self.status.bottomAnchor constant:6],
        [self.spin.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],

        [self.table.topAnchor constraintEqualToAnchor:self.spin.bottomAnchor constant:6],
        [self.table.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [self.table.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],
        [self.table.bottomAnchor constraintEqualToAnchor:g.bottomAnchor],
    ]];

    self.sel = [NSMutableSet set];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"上传选中" style:UIBarButtonItemStyleDone
                                        target:self action:@selector(uploadSelected)];
    UIBarButtonItem *rec = [[UIBarButtonItem alloc] initWithTitle:@"记录"
                                                            style:UIBarButtonItemStylePlain
                                                           target:self action:@selector(showRecords)];
    UIBarButtonItem *all = [[UIBarButtonItem alloc] initWithTitle:@"全选"
                                                            style:UIBarButtonItemStylePlain
                                                           target:self action:@selector(toggleAll)];
    self.navigationItem.rightBarButtonItems = @[self.navigationItem.rightBarButtonItem, rec, all];
    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"关闭" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(close)];
    [self scan];
}

- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)scan {
    self.files = [NSMutableArray array];
    NSArray *dirs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSMutableArray *found = [NSMutableArray array];
    for (NSString *root in dirs) {
        NSDirectoryEnumerator *e = [[NSFileManager defaultManager] enumeratorAtPath:root];
        for (NSString *rel in e) {
            NSString *ext = rel.pathExtension.lowercaseString;
            if ([@[@"mp4", @"mov", @"m4v"] containsObject:ext]) {
                NSString *full = [root stringByAppendingPathComponent:rel];
                NSDictionary *attr = [[NSFileManager defaultManager] attributesOfItemAtPath:full error:nil];
                [found addObject:@{@"path": full, @"name": rel.lastPathComponent,
                                   @"size": attr[NSFileSize] ?: @0}];
            }
        }
    }
    self.files = found;
    [self.table reloadData];
    [self refreshStatus];
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return self.files.count; }

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    NSDictionary *d = self.files[ip.row];
    c.textLabel.text = d[@"name"];
    c.textLabel.font = [UIFont systemFontOfSize:14];
    long long sz = [d[@"size"] longLongValue];
    c.detailTextLabel.text = [NSString stringWithFormat:@"%.1f MB", sz / 1048576.0];
    c.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    BOOL up = [OneRec isUploaded:d[@"path"]];
    BOOL sel = [self.sel containsObject:d[@"path"]];
    c.accessoryType = up ? UITableViewCellAccessoryCheckmark : (sel ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone);
    c.accessoryView = up ? [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 44, 20)] : nil;
    if (up) {
        UILabel *l = (UILabel *)c.accessoryView;
        l.text = @"已上传";
        l.font = [UIFont boldSystemFontOfSize:11];
        l.textColor = [UIColor systemBlueColor];
        l.textAlignment = NSTextAlignmentRight;
    }
    c.textLabel.textColor = up ? [UIColor secondaryLabelColor] : [UIColor labelColor];
    return c;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    NSString *path = self.files[ip.row][@"path"];
    if ([self.sel containsObject:path]) [self.sel removeObject:path];
    else [self.sel addObject:path];
    [t reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone];
    [self refreshStatus];
}

- (void)toggleAll {
    if (self.sel.count == self.files.count) [self.sel removeAllObjects];
    else for (NSDictionary *d in self.files) [self.sel addObject:d[@"path"]];
    [self.table reloadData];
    [self refreshStatus];
}

- (void)refreshStatus {
    self.status.text = [NSString stringWithFormat:@"%lu 个文件，已选 %lu 个",
                        (unsigned long)self.files.count, (unsigned long)self.sel.count];
}

- (void)showRecords {
    NSMutableString *m = [NSMutableString string];
    NSArray *recs = [OneRec all];
    if (!recs.count) [m appendString:@"还没有上传记录"];
    for (NSDictionary *d in recs) {
        [m appendFormat:@"✓ %@\n%.1f MB · %@\n\n", d[@"title"],
            [d[@"size"] longLongValue] / 1048576.0, d[@"time"]];
    }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"上传记录"
                                                               message:m
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)uploadSelected {
    NSMutableArray *todo = [NSMutableArray array];
    for (NSDictionary *d in self.files)
        if ([self.sel containsObject:d[@"path"]] && ![OneRec isUploaded:d[@"path"]]) [todo addObject:d];
    if (!todo.count) {
        self.status.text = self.sel.count ? @"选中的都已上传过" : @"先勾选要上传的视频";
        return;
    }
    [self runQueue:todo done:0];
}

- (void)uploadAll {
    NSMutableArray *todo = [NSMutableArray array];
    for (NSDictionary *d in self.files) if (![OneRec isUploaded:d[@"path"]]) [todo addObject:d];
    if (!todo.count) { self.status.text = @"没有待上传的文件。"; return; }
    [self runQueue:todo done:0];
}

- (void)upload:(NSDictionary *)d { [self runQueue:@[d] done:0]; }

- (void)runQueue:(NSArray *)q done:(NSInteger)n {
    if (self.uploading) return;
    if (n >= q.count) { self.uploading = NO; [self.spin stopAnimating]; [self scan]; return; }
    self.uploading = YES;
    [self.spin startAnimating];
    NSDictionary *d = q[n];
    OneCfg *cfg = [OneCfg shared];
    self.status.text = [NSString stringWithFormat:@"上传 %ld/%lu：%@", (long)n + 1, (unsigned long)q.count, d[@"name"]];
    [SynoClient loginAndUpload:d[@"path"]
                         base:[cfg get:@"nas_base" def:@""]
                         user:[cfg get:@"nas_user" def:@""]
                         pass:[cfg get:@"nas_pass" def:@""]
                          dir:[cfg get:@"nas_dir" def:@"/home/Photos/PhotoLibrary"]
                   completion:^(BOOL ok, NSString *msg) {
        if (ok) {
            [OneRec add:d[@"path"] title:d[@"name"] size:[d[@"size"] longLongValue] thumb:@""];
            [[NSFileManager defaultManager] removeItemAtPath:d[@"path"] error:nil];
        }
        self.status.text = msg;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            self.uploading = NO;
            [self runQueue:q done:n + 1];
        });
    }];
}

@end

// ===================== 悬浮入口 =====================

static void ShowPanel(void);

@interface OneBridge : NSObject
- (void)tap;
@end

@implementation OneBridge
- (void)tap { ShowPanel(); }
@end

static UIWindow *gOneWin;
static OneBridge *gBridge;

static void ShowPanel(void) {
    UIViewController *root = UIApplication.sharedApplication.keyWindow.rootViewController;
    while (root.presentedViewController) root = root.presentedViewController;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:[OnePanel new]];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    [root presentViewController:nav animated:YES completion:nil];
}

static void SetupFloating(void) {
    if (gOneWin) return;
    UIWindowScene *scene = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if ([s isKindOfClass:UIWindowScene.class]) { scene = (UIWindowScene *)s; break; }
    }
    if (!scene) return;
    gOneWin = [[UIWindow alloc] initWithWindowScene:scene];
    gOneWin.frame = UIScreen.mainScreen.bounds;
    gOneWin.windowLevel = UIWindowLevelAlert + 100;
    gOneWin.backgroundColor = UIColor.clearColor;
    gOneWin.rootViewController = [UIViewController new];
    gOneWin.hidden = NO;

    gBridge = [OneBridge new];
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = CGRectMake(0, 0, 54, 54);
    b.layer.cornerRadius = 27;
    b.backgroundColor = [UIColor colorWithRed:0.0 green:0.48 blue:1.0 alpha:0.92];
    [b setTitle:@"\u2913" forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont boldSystemFontOfSize:24];
    b.center = CGPointMake(UIScreen.mainScreen.bounds.size.width - 46,
                           UIScreen.mainScreen.bounds.size.height * 0.62);
    [b addTarget:gBridge action:@selector(tap) forControlEvents:UIControlEventTouchUpInside];
    [gOneWin.rootViewController.view addSubview:b];
}


// ===================== 接口 hook：详情页提示已上传 =====================

static void ShowBanner(NSString *text) {
    if (!gOneWin) return;
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectZero];
    l.text = text;
    l.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    l.textColor = UIColor.whiteColor;
    l.backgroundColor = [UIColor colorWithRed:0.0 green:0.42 blue:0.85 alpha:0.94];
    l.textAlignment = NSTextAlignmentCenter;
    l.numberOfLines = 2;
    l.layer.cornerRadius = 10;
    l.clipsToBounds = YES;
    CGFloat w = UIScreen.mainScreen.bounds.size.width - 40;
    l.frame = CGRectMake(20, 54, w, 46);
    [gOneWin.rootViewController.view addSubview:l];
    l.alpha = 0;
    [UIView animateWithDuration:0.2 animations:^{ l.alpha = 1; } completion:^(BOOL _) {
        [UIView animateWithDuration:0.4 delay:3.2 options:0 animations:^{ l.alpha = 0; }
                         completion:^(BOOL _) { [l removeFromSuperview]; }];
    }];
}

static void OneHookInspect(NSString *url, NSData *data) {
    if (![url containsString:@"article/detail"] || !data.length) return;
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (!text.length) return;
    text = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *json = nil;
    if ([text hasPrefix:@"{"]) {
        json = text;
    } else {
        json = [OneRec decryptB64:text];
    }
    if (!json.length) return;
    NSDictionary *j = [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding]
                                                     options:0 error:nil];
    NSDictionary *d = j[@"data"];
    if (![d isKindOfClass:NSDictionary.class]) return;
    NSString *title = d[@"title"] ?: @"";
    if (![OneRec titleUploaded:title]) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        ShowBanner([NSString stringWithFormat:@"\u2601 已上传到 NAS，不用再下载\n%@",
                    title.length > 20 ? [[title substringToIndex:20] stringByAppendingString:@"…"] : title]);
    });
}

static IMP gOrigTask;
static id One_dataTask(id self, SEL _cmd, NSURLRequest *req, void (^handler)(NSData *, NSURLResponse *, NSError *)) {
    void (^wrapped)(NSData *, NSURLResponse *, NSError *) = ^(NSData *d, NSURLResponse *r, NSError *e) {
        @try { OneHookInspect(req.URL.absoluteString, d); } @catch (id ex) {}
        if (handler) handler(d, r, e);
    };
    typedef id (*Fn)(id, SEL, NSURLRequest *, void (^)(NSData *, NSURLResponse *, NSError *));
    return ((Fn)gOrigTask)(self, _cmd, req, wrapped);
}

static void InstallNetHook(void) {
    Method m = class_getInstanceMethod(NSURLSession.class,
                                      @selector(dataTaskWithRequest:completionHandler:));
    if (!m) return;
    gOrigTask = method_getImplementation(m);
    method_setImplementation(m, (IMP)One_dataTask);
}

__attribute__((constructor))
static void OneTweakInit(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SetupFloating();
        InstallNetHook();
        if ([[OneCfg shared] getBool:@"nas_auto"] &&
            [[OneCfg shared] get:@"nas_base" def:@""].length) {
            ShowPanel();
        }
    });
}
