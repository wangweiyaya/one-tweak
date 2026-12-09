#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

// ===================== 配置存储 =====================

@interface OneCfg : NSObject
+ (instancetype)shared;
- (NSString *)get:(NSString *)k def:(NSString *)d;
- (void)set:(NSString *)k v:(NSString *)v;
- (BOOL)getBool:(NSString *)k;
- (void)setBool:(NSString *)k v:(BOOL)v;
@end

@implementation OneCfg {
    NSUserDefaults *_d;
}
+ (instancetype)shared {
    static OneCfg *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [OneCfg new]; });
    return s;
}
- (instancetype)init {
    if (self = [super init]) { _d = [NSUserDefaults standardUserDefaults]; }
    return self;
}
- (NSString *)get:(NSString *)k def:(NSString *)d {
    NSString *v = [_d stringForKey:k];
    return v.length ? v : d;
}
- (void)set:(NSString *)k v:(NSString *)v { [_d setObject:v forKey:k]; [_d synchronize]; }
- (BOOL)getBool:(NSString *)k { return [_d boolForKey:k]; }
- (void)setBool:(NSString *)k v:(BOOL)v { [_d setBool:v forKey:k]; [_d synchronize]; }
@end

// ===================== 群晖上传 =====================

@interface SynoClient : NSObject
+ (void)loginAndUpload:(NSString *)file
                  base:(NSString *)base
                  user:(NSString *)user
                  pass:(NSString *)pass
                 dir:(NSString *)dir
            completion:(void (^)(BOOL ok, NSString *msg))done;
@end

@implementation SynoClient

+ (NSString *)urlEnc:(NSString *)s {
    NSCharacterSet *allow = [NSCharacterSet characterSetWithCharactersInString:
        @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"];
    return [s stringByAddingPercentEncodingWithAllowedCharacters:allow] ?: @"";
}

+ (void)loginAndUpload:(NSString *)file
                  base:(NSString *)base
                  user:(NSString *)user
                  pass:(NSString *)pass
                 dir:(NSString *)dir
            completion:(void (^)(BOOL, NSString *))done {

    NSString *b = [base stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (![b hasPrefix:@"http"]) b = [@"http://" stringByAppendingString:b];
    while ([b hasSuffix:@"/"]) b = [b substringToIndex:b.length - 1];

    NSString *loginUrl = [NSString stringWithFormat:
        @"%@/webapi/entry.cgi?api=SYNO.API.Auth&version=7&method=login&account=%@&passwd=%@&session=webui&format=cookie&enable_syno_token=yes",
        b, [self urlEnc:user], [self urlEnc:pass]];

    NSMutableURLRequest *lr = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:loginUrl]];
    lr.timeoutInterval = 15;
    [[[NSURLSession sharedSession] dataTaskWithRequest:lr completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        if (err || !data) { done(NO, [NSString stringWithFormat:@"登录失败：%@", err.localizedDescription ?: @"无响应"]); return; }
        NSDictionary *j = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![j[@"success"] boolValue]) { done(NO, @"登录失败：账号或密码不对"); return; }
        NSString *sid = j[@"data"][@"sid"] ?: @"";
        NSString *tok = j[@"data"][@"synotoken"] ?: @"";
        if (!sid.length) { done(NO, @"登录失败：没有 sid"); return; }
        [self upload:file base:b sid:sid token:tok dir:dir completion:done];
    }] resume];
}

+ (void)upload:(NSString *)file
          base:(NSString *)base
           sid:(NSString *)sid
         token:(NSString *)token
           dir:(NSString *)dir
    completion:(void (^)(BOOL, NSString *))done {

    NSData *fileData = [NSData dataWithContentsOfFile:file];
    if (!fileData) { done(NO, @"读不到本地文件"); return; }
    NSString *name = file.lastPathComponent;

    NSDateFormatter *f = [NSDateFormatter new];
    f.dateFormat = @"yyyy/MM";
    NSString *month = [f stringFromDate:[NSDate date]];
    NSString *path = [NSString stringWithFormat:@"%@/%@", dir.length ? dir : @"/home/Photos/PhotoLibrary", month];

    NSString *bnd = [NSString stringWithFormat:@"----OneBoundary%@", [[NSUUID UUID] UUIDString]];
    NSMutableData *body = [NSMutableData data];

    void (^addField)(NSString *, NSString *) = ^(NSString *k, NSString *v) {
        [body appendData:[[NSString stringWithFormat:
            @"--%@\r\nContent-Disposition: form-data; name=\"%@\"\r\n\r\n%@\r\n", bnd, k, v]
            dataUsingEncoding:NSUTF8StringEncoding]];
    };
    addField(@"overwrite", @"false");
    addField(@"path", path);
    addField(@"mtime", [NSString stringWithFormat:@"%.0f", [[NSDate date] timeIntervalSince1970] * 1000]);
    addField(@"size", [NSString stringWithFormat:@"%lu", (unsigned long)fileData.length]);
    [body appendData:[[NSString stringWithFormat:
        @"--%@\r\nContent-Disposition: form-data; name=\"file\"; filename=\"%@\"\r\nContent-Type: video/mp4\r\n\r\n",
        bnd, name] dataUsingEncoding:NSUTF8StringEncoding]];
    [body appendData:fileData];
    [body appendData:[[NSString stringWithFormat:@"\r\n--%@--\r\n", bnd] dataUsingEncoding:NSUTF8StringEncoding]];

    NSString *url = [NSString stringWithFormat:
        @"%@/webapi/entry.cgi?api=SYNO.FileStation.Upload&method=upload&version=2&SynoToken=%@&_sid=%@",
        base, [self urlEnc:token], [self urlEnc:sid]];

    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    r.HTTPMethod = @"POST";
    r.timeoutInterval = 600;
    [r setValue:[NSString stringWithFormat:@"multipart/form-data; boundary=%@", bnd] forHTTPHeaderField:@"Content-Type"];
    [r setValue:sid forHTTPHeaderField:@"Cookie"];
    [r setValue:token forHTTPHeaderField:@"X-SYNO-TOKEN"];

    [[[NSURLSession sharedSession] uploadTaskWithRequest:r fromData:body completionHandler:^(NSData *d, NSURLResponse *resp, NSError *err) {
        if (err) { done(NO, [NSString stringWithFormat:@"上传失败：%@", err.localizedDescription]); return; }
        NSDictionary *j = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
        if ([j[@"success"] boolValue]) done(YES, [NSString stringWithFormat:@"已上传到 %@", path]);
        else done(NO, [NSString stringWithFormat:@"上传失败：%@", [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding]]);
    }] resume];
}

@end

// ===================== 上传记录 =====================

@interface OneRec : NSObject
+ (NSMutableArray *)all;
+ (void)add:(NSString *)path title:(NSString *)title size:(long long)size thumb:(NSString *)thumb;
+ (BOOL)isUploaded:(NSString *)path;
@end

@implementation OneRec
+ (NSMutableArray *)all {
    NSArray *a = [[NSUserDefaults standardUserDefaults] arrayForKey:@"one_tweak_recs"];
    return a ? [a mutableCopy] : [NSMutableArray array];
}
+ (void)add:(NSString *)path title:(NSString *)title size:(long long)size thumb:(NSString *)thumb {
    NSMutableArray *a = [self all];
    [a insertObject:@{@"path": path ?: @"", @"title": title ?: @"", @"size": @(size),
                      @"thumb": thumb ?: @"", @"time": [NSDate date].description ?: @""} atIndex:0];
    if (a.count > 200) [a removeLastObject];
    [[NSUserDefaults standardUserDefaults] setObject:a forKey:@"one_tweak_recs"];
    [[NSUserDefaults standardUserDefaults] synchronize];
}
+ (BOOL)isUploaded:(NSString *)path {
    for (NSDictionary *d in [self all]) if ([d[@"path"] isEqualToString:path]) return YES;
    return NO;
}
@end

// ===================== 接口响应解密 / 匹配 =====================

#import <CommonCrypto/CommonCryptor.h>

@implementation OneRec (Hook)

/// 响应体是 base64(AES-128-CBC(JSON))，key/iv 与应用一致
+ (NSString *)decryptB64:(NSString *)b64 {
    NSData *in = [[NSData alloc] initWithBase64EncodedString:b64 options:0];
    if (!in || in.length < 16) return nil;
    unsigned char key[16], iv[16], out[in.length + 16];
    size_t moved = 0;
    const char *k = "l*bv%Ziq000Biaog";
    const char *v = "8597506002939249";
    memcpy(key, k, 16); memcpy(iv, v, 16);
    CCCryptorStatus st = CCCrypt(kCCDecrypt, kCCAlgorithmAES128, 0, key, 16, iv,
                                 in.bytes, in.length, out, sizeof(out), &moved);
    if (st != kCCSuccess) return nil;
    return [[NSString alloc] initWithBytes:out length:moved encoding:NSUTF8StringEncoding];
}

/// 标题匹配：文件名去掉扩展名后，与响应标题互相包含
+ (BOOL)titleUploaded:(NSString *)title {
    if (!title.length) return NO;
    NSString *t = [title stringByReplacingOccurrencesOfString:@" " withString:@""];
    for (NSDictionary *d in [self all]) {
        NSString *name = [d[@"title"] stringByDeletingPathExtension];
        name = [name stringByReplacingOccurrencesOfString:@" " withString:@""];
        if (!name.length) continue;
        if ([t containsString:name] || [name containsString:t]) return YES;
        NSString *head = name.length > 12 ? [name substringToIndex:12] : name;
        if ([t containsString:head]) return YES;
    }
    return NO;
}

@end
