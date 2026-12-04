#import "LoginViewController.h"
#import "AppleStore.h"

@interface LoginViewController () <UITextFieldDelegate>
@property (nonatomic, strong) UITextField *emailField;
@property (nonatomic, strong) UITextField *passwordField;
@property (nonatomic, strong) UITextField *codeField;
@property (nonatomic, strong) UIButton *loginButton;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@end

@implementation LoginViewController

- (UITextField *)makeFieldWithPlaceholder:(NSString *)placeholder {
    UITextField *field = [[UITextField alloc] init];
    field.placeholder = placeholder;
    field.borderStyle = UITextBorderStyleRoundedRect;
    field.backgroundColor = [UIColor secondarySystemBackgroundColor];
    field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.textAlignment = NSTextAlignmentRight;
    field.delegate = self;
    [field.heightAnchor constraintEqualToConstant:48].active = YES;
    return field;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"تسجيل الدخول";
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"إغلاق"
                                                                              style:UIBarButtonItemStylePlain
                                                                             target:self
                                                                             action:@selector(closeTapped)];

    UILabel *info = [[UILabel alloc] init];
    info.text = @"سجّل الدخول بحساب Apple ID لتنزيل الإصدارات القديمة. بيانات الدخول تُرسل إلى Apple فقط، ولا تُحفظ كلمة المرور في الجهاز.";
    info.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    info.textColor = [UIColor secondaryLabelColor];
    info.numberOfLines = 0;
    info.textAlignment = NSTextAlignmentRight;

    self.emailField = [self makeFieldWithPlaceholder:@"Apple ID (البريد الإلكتروني)"];
    self.emailField.keyboardType = UIKeyboardTypeEmailAddress;
    self.emailField.textContentType = UITextContentTypeUsername;
    self.emailField.returnKeyType = UIReturnKeyNext;

    self.passwordField = [self makeFieldWithPlaceholder:@"كلمة المرور"];
    self.passwordField.secureTextEntry = YES;
    self.passwordField.textContentType = UITextContentTypePassword;
    self.passwordField.returnKeyType = UIReturnKeyGo;

    self.codeField = [self makeFieldWithPlaceholder:@"رمز التحقق (6 أرقام)"];
    self.codeField.keyboardType = UIKeyboardTypeNumberPad;
    self.codeField.textContentType = UITextContentTypeOneTimeCode;
    self.codeField.hidden = YES;

    UIButtonConfiguration *config = [UIButtonConfiguration filledButtonConfiguration];
    config.title = @"دخول";
    config.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    self.loginButton = [UIButton buttonWithConfiguration:config primaryAction:nil];
    [self.loginButton addTarget:self action:@selector(loginTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.loginButton.heightAnchor constraintEqualToConstant:50].active = YES;

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spinner.hidesWhenStopped = YES;

    self.statusLabel = [[UILabel alloc] init];
    self.statusLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    self.statusLabel.numberOfLines = 0;
    self.statusLabel.textAlignment = NSTextAlignmentRight;

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[
        info, self.emailField, self.passwordField, self.codeField, self.loginButton, self.spinner, self.statusLabel
    ]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 14;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];

    UILayoutGuide *guide = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:guide.topAnchor constant:24],
        [stack.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor constant:-20]
    ]];

    NSString *saved = [AppleStore shared].email;
    if (saved.length > 0) self.emailField.text = saved;
}

#pragma mark - Actions

- (void)closeTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    if (textField == self.emailField) {
        [self.passwordField becomeFirstResponder];
    } else {
        [self loginTapped];
    }
    return YES;
}

- (void)setBusy:(BOOL)busy {
    self.loginButton.enabled = !busy;
    self.emailField.enabled = !busy;
    self.passwordField.enabled = !busy;
    self.codeField.enabled = !busy;
    if (busy) {
        [self.spinner startAnimating];
    } else {
        [self.spinner stopAnimating];
    }
}

- (void)showStatus:(NSString *)message isError:(BOOL)isError {
    self.statusLabel.text = message;
    self.statusLabel.textColor = isError ? [UIColor systemRedColor] : [UIColor secondaryLabelColor];
}

- (void)loginTapped {
    [self.view endEditing:YES];

    NSString *email = [self.emailField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *password = self.passwordField.text ?: @"";
    NSString *code = [self.codeField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    if (email.length == 0 || password.length == 0) {
        [self showStatus:@"أدخل البريد الإلكتروني وكلمة المرور" isError:YES];
        return;
    }

    [self showStatus:@"" isError:NO];
    [self setBusy:YES];

    __weak typeof(self) weakSelf = self;
    [[AppleStore shared] loginWithEmail:email
                               password:password
                                   code:code
                             completion:^(BOOL ok, BOOL needsCode, NSString *message) {
        [weakSelf setBusy:NO];

        if (ok) {
            void (^callback)(void) = weakSelf.onLogin;
            [weakSelf dismissViewControllerAnimated:YES completion:^{
                if (callback) callback();
            }];
            return;
        }

        if (needsCode) {
            weakSelf.codeField.hidden = NO;
            [weakSelf showStatus:@"أرسلت Apple رمز التحقق إلى أجهزتك الموثوقة. أدخله ثم اضغط دخول." isError:NO];
            [weakSelf.codeField becomeFirstResponder];
            return;
        }

        [weakSelf showStatus:message ?: @"فشل تسجيل الدخول" isError:YES];
    }];
}

@end
