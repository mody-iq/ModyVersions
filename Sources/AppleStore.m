#import "AppleStore.h"
#import <Security/Security.h>

static NSString *const kUserAgent = @"Configurator/2.17 (Macintosh; OS X 15.2; 24C5089c) AppleWebKit/0620.1.16.11.6";
static NSString *const kKeychainService = @"com.mody.versions.account";

@interface AppleStore () <NSURLSessionTaskDelegate>
@property (nonatomic, copy) NSString *guid;
@property (nonatomic, copy, readwrite) NSString *email;
@property (nonatomic, copy) NSString *dsid;
@property (nonatomic, copy) NSString *passwordToken;
@property (nonatomic, copy) NSString *pod;
@property (nonatomic, strong) NSURLSession *session;
@end

@implementation AppleStore

+ (instancetype)shared {
    static AppleStore *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [[AppleStore alloc] init]; });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSURLSessionConfiguration *config = [NSURLSessionConfiguration defaultSessionConfiguration];
        config.timeoutIntervalForRequest = 30;
        _session = [NSURLSession sessionWithConfiguration:config delegate:self delegateQueue:nil];
        [self loadState];
        if (_guid.length == 0) {
            NSString *raw = [[NSUUID UUID].UUIDString stringByReplacingOccurrencesOfString:@"-" withString:@""];
            _guid = [[raw substringToIndex:12] uppercaseString];
            [self saveState];
        }
    }
    return self;
}

- (BOOL)loggedIn {
    return self.dsid.length > 0 && self.passwordToken.length > 0;
}

#pragma mark - Keychain

- (NSDictionary *)keychainQuery {
    return @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kKeychainService,
        (__bridge id)kSecAttrAccount: @"state"
    };
}

- (void)saveState {
    NSDictionary *state = @{
        @"guid": self.guid ?: @"",
        @"email": self.email ?: @"",
        @"dsid": self.dsid ?: @"",
        @"token": self.passwordToken ?: @"",
        @"pod": self.pod ?: @""
    };
    NSData *data = [NSJSONSerialization dataWithJSONObject:state options:0 error:nil];
    if (!data) return;

    SecItemDelete((__bridge CFDictionaryRef)[self keychainQuery]);
    NSMutableDictionary *add = [[self keychainQuery] mutableCopy];
    add[(__bridge id)kSecValueData] = data;
    SecItemAdd((__bridge CFDictionaryRef)add, NULL);
}

- (void)loadState {
    NSMutableDictionary *query = [[self keychainQuery] mutableCopy];
    query[(__bridge id)kSecReturnData] = @YES;
    query[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;

    CFTypeRef result = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
    if (status != errSecSuccess || !result) return;

    NSData *data = (__bridge_transfer NSData *)result;
    NSDictionary *state = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![state isKindOfClass:[NSDictionary class]]) return;

    _guid = state[@"guid"];
    _email = state[@"email"];
    _dsid = state[@"dsid"];
    _passwordToken = state[@"token"];
    _pod = state[@"pod"];
}

- (void)logout {
    self.email = nil;
    self.dsid = nil;
    self.passwordToken = nil;
    self.pod = nil;
    [self saveState];
    NSHTTPCookieStorage *storage = [NSHTTPCookieStorage sharedHTTPCookieStorage];
    for (NSHTTPCookie *cookie in [storage.cookies copy]) {
        [storage deleteCookie:cookie];
    }
}

#pragma mark - Networking

- (void)URLSession:(NSURLSession *)session
              task:(NSURLSessionTask *)task
willPerformHTTPRedirection:(NSHTTPURLResponse *)response
        newRequest:(NSURLRequest *)request
 completionHandler:(void (^)(NSURLRequest *))completionHandler {
    completionHandler(nil);
}

- (NSString *)snippetFromData:(NSData *)data {
    if (data.length == 0) return @"(فارغ)";
    NSData *part = [data subdataWithRange:NSMakeRange(0, MIN((NSUInteger)300, data.length))];
    NSString *text = [[NSString alloc] initWithData:part encoding:NSUTF8StringEncoding];
    if (!text) text = [[NSString alloc] initWithData:part encoding:NSISOLatin1StringEncoding];
    return text.length > 0 ? text : @"(غير نصي)";
}

- (void)post:(NSString *)urlString
        body:(NSDictionary *)body
     headers:(NSDictionary *)headers
   redirects:(int)redirectsLeft
       trail:(NSString *)trail
  completion:(void (^)(NSDictionary *plist, NSHTTPURLResponse *response, NSString *error))completion {

    NSURL *url = [NSURL URLWithString:urlString];
    if (!url || url.host.length == 0) {
        NSString *message = [NSString stringWithFormat:@"رابط غير صالح\n%@", trail ?: @""];
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, nil, message); });
        return;
    }

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"POST";
    request.HTTPBody = [NSPropertyListSerialization dataWithPropertyList:body
                                                                  format:NSPropertyListXMLFormat_v1_0
                                                                 options:0
                                                                   error:nil];
    [request setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"];
    [request setValue:kUserAgent forHTTPHeaderField:@"User-Agent"];
    [headers enumerateKeysAndObjectsUsingBlock:^(id key, id value, BOOL *stop) {
        [request setValue:value forHTTPHeaderField:key];
    }];

    __weak typeof(self) weakSelf = self;
    [[self.session dataTaskWithRequest:request
                     completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSHTTPURLResponse *http = [response isKindOfClass:[NSHTTPURLResponse class]] ? (NSHTTPURLResponse *)response : nil;

        if (error) {
            NSString *message = [NSString stringWithFormat:@"%@\n%@", error.localizedDescription, trail ?: @""];
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, http, message); });
            return;
        }

        if (http && http.statusCode >= 300 && http.statusCode < 400) {
            NSString *location = [http valueForHTTPHeaderField:@"Location"];
            NSURL *next = location.length > 0 ? [[NSURL URLWithString:location relativeToURL:url] absoluteURL] : nil;
            NSString *target = next ? [NSString stringWithFormat:@"%@%@", next.host ?: @"", next.path ?: @""] : @"(بدون Location)";
            NSString *newTrail = [(trail ?: @"") stringByAppendingFormat:@"%ld ← %@\n", (long)http.statusCode, target];

            if (next && redirectsLeft > 0) {
                [weakSelf post:next.absoluteString
                          body:body
                       headers:headers
                     redirects:redirectsLeft - 1
                         trail:newTrail
                    completion:completion];
                return;
            }

            NSString *message = [NSString stringWithFormat:@"تعذر متابعة التحويل من Apple\n%@", newTrail];
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, http, message); });
            return;
        }

        id plist = data ? [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:nil] : nil;
        if (![plist isKindOfClass:[NSDictionary class]]) {
            NSString *contentType = [http valueForHTTPHeaderField:@"Content-Type"] ?: @"-";
            NSString *message = [NSString stringWithFormat:@"رد غير متوقع من Apple (HTTP %ld)\nالمضيف: %@\nالنوع: %@\n%@المحتوى: %@",
                                 (long)http.statusCode,
                                 url.host ?: @"-",
                                 contentType,
                                 trail ?: @"",
                                 [weakSelf snippetFromData:data]];
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, http, message); });
            return;
        }

        dispatch_async(dispatch_get_main_queue(), ^{ completion(plist, http, nil); });
    }] resume];
}

#pragma mark - Login

- (void)attemptLoginWithEndpoints:(NSArray<NSString *> *)endpoints
                            index:(NSUInteger)index
                              log:(NSString *)log
                             body:(NSDictionary *)body
                            email:(NSString *)email
                       completion:(void (^)(BOOL ok, BOOL needsCode, NSString *message))completion {

    if (index >= endpoints.count) {
        completion(NO, NO, log);
        return;
    }

    NSString *endpoint = endpoints[index];
    NSURL *endpointURL = [NSURL URLWithString:endpoint];
    NSString *label = [NSString stringWithFormat:@"%@%@", endpointURL.host ?: @"", endpointURL.path ?: @""];

    __weak typeof(self) weakSelf = self;
    [self post:endpoint body:body headers:nil redirects:6 trail:@"" completion:^(NSDictionary *plist, NSHTTPURLResponse *response, NSString *error) {
        if (error) {
            NSString *entry = [NSString stringWithFormat:@"— المحاولة %lu: %@ —\n%@\n\n", (unsigned long)(index + 1), label, error];
            [weakSelf attemptLoginWithEndpoints:endpoints
                                          index:index + 1
                                            log:[log stringByAppendingString:entry]
                                           body:body
                                          email:email
                                     completion:completion];
            return;
        }

        NSString *dsid = plist[@"dsPersonId"] ? [NSString stringWithFormat:@"%@", plist[@"dsPersonId"]] : nil;
        NSString *token = [plist[@"passwordToken"] isKindOfClass:[NSString class]] ? plist[@"passwordToken"] : nil;

        if (dsid.length > 0 && token.length > 0) {
            weakSelf.email = email;
            weakSelf.dsid = dsid;
            weakSelf.passwordToken = token;
            NSString *pod = [response valueForHTTPHeaderField:@"pod"];
            if (pod.length > 0) weakSelf.pod = pod;
            [weakSelf saveState];
            completion(YES, NO, nil);
            return;
        }

        NSString *failure = [plist[@"failureType"] isKindOfClass:[NSString class]] ? plist[@"failureType"] : @"";
        NSString *message = [plist[@"customerMessage"] isKindOfClass:[NSString class]] ? plist[@"customerMessage"] : @"";

        if (failure.length == 0 && [message isEqualToString:@"MZFinance.BadLogin.Configurator_message"]) {
            completion(NO, YES, @"أدخل رمز التحقق المرسل لأجهزتك");
            return;
        }

        if (message.length == 0) message = @"فشل تسجيل الدخول";
        if (failure.length > 0) message = [NSString stringWithFormat:@"%@ (%@)", message, failure];
        completion(NO, NO, message);
    }];
}

- (void)loginWithEmail:(NSString *)email
              password:(NSString *)password
                  code:(NSString *)code
            completion:(void (^)(BOOL ok, BOOL needsCode, NSString *message))completion {

    NSString *fullPassword = code.length > 0 ? [password stringByAppendingString:code] : password;
    NSDictionary *body = @{
        @"appleId": email,
        @"attempt": code.length > 0 ? @"2" : @"4",
        @"createSession": @"true",
        @"guid": self.guid,
        @"password": fullPassword,
        @"rmp": @"0",
        @"why": @"signIn"
    };

    NSArray<NSString *> *endpoints = @[
        [NSString stringWithFormat:@"https://auth.itunes.apple.com/auth/v1/native/fast?guid=%@", self.guid],
        [NSString stringWithFormat:@"https://buy.itunes.apple.com/WebObjects/MZFinance.woa/wa/authenticate?guid=%@", self.guid]
    ];

    [self attemptLoginWithEndpoints:endpoints index:0 log:@"" body:body email:email completion:completion];
}

#pragma mark - Download info

- (void)downloadInfoForTrackId:(NSString *)trackId
                     versionId:(NSString *)versionId
                    completion:(void (^)(NSDictionary *song, NSString *error))completion {

    if (!self.loggedIn) {
        completion(nil, @"سجّل الدخول أولاً");
        return;
    }

    NSString *pod = self.pod.length > 0 ? self.pod : @"25";
    NSString *urlString = [NSString stringWithFormat:@"https://p%@-buy.itunes.apple.com/WebObjects/MZFinance.woa/wa/volumeStoreDownloadProduct?guid=%@", pod, self.guid];
    NSMutableDictionary *body = [@{
        @"creditDisplay": @"",
        @"guid": self.guid,
        @"salableAdamId": trackId
    } mutableCopy];
    if (versionId.length > 0) body[@"externalVersionId"] = versionId;

    NSDictionary *headers = @{ @"X-Dsid": self.dsid, @"iCloud-DSID": self.dsid };

    [self post:urlString body:body headers:headers redirects:6 trail:@"" completion:^(NSDictionary *plist, NSHTTPURLResponse *response, NSString *error) {
        if (error) {
            completion(nil, error);
            return;
        }

        NSString *failure = [plist[@"failureType"] isKindOfClass:[NSString class]] ? plist[@"failureType"] : @"";
        if ([failure isEqualToString:@"2034"]) {
            completion(nil, @"انتهت الجلسة، سجّل الدخول من جديد");
            return;
        }
        if ([failure isEqualToString:@"9610"]) {
            completion(nil, @"هذا التطبيق غير مشترى على هذا الحساب، نزّله مرة من App Store أولاً");
            return;
        }

        NSArray *songList = [plist[@"songList"] isKindOfClass:[NSArray class]] ? plist[@"songList"] : nil;
        NSDictionary *song = songList.firstObject;
        if (![song isKindOfClass:[NSDictionary class]] || ![song[@"URL"] isKindOfClass:[NSString class]]) {
            NSString *message = [plist[@"customerMessage"] isKindOfClass:[NSString class]] ? plist[@"customerMessage"] : @"لم ترجع Apple رابط تنزيل";
            if (failure.length > 0) message = [NSString stringWithFormat:@"%@ (%@)", message, failure];
            completion(nil, message);
            return;
        }

        completion(song, nil);
    }];
}

@end
