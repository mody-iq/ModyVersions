#import <Foundation/Foundation.h>

@interface AppleStore : NSObject

+ (instancetype)shared;

@property (nonatomic, readonly) BOOL loggedIn;
@property (nonatomic, readonly, copy) NSString *email;

- (void)loginWithEmail:(NSString *)email
              password:(NSString *)password
                  code:(NSString *)code
            completion:(void (^)(BOOL ok, BOOL needsCode, NSString *message))completion;

- (void)logout;

- (void)downloadInfoForTrackId:(NSString *)trackId
                     versionId:(NSString *)versionId
                    completion:(void (^)(NSDictionary *song, NSString *error))completion;

@end
