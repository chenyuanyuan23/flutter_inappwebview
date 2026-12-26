#import <UIKit/UIKit.h>
#import "FloatButton.h"
#import "FanweDeviceMacro.h"
#import "FWColorMacro.h"
#import "OrientationListener.h"
#import "UIViewController+webviewViewControl.h"
#import "UIAlertController+viewc.h"
#import <objc/message.h>

// bbtask#30867：Duo 展开（宿主 LiveFoldLayoutPlugin 的只读开关）；类或方法不存在（普通 iPhone、其他宿主）恒 NO。
static BOOL SLK30867HostIsDuoUnfolded(void) {
    Class c = NSClassFromString(@"LiveFoldLayoutPlugin");
    SEL s = NSSelectorFromString(@"live30867DuoUnfolded");
    if (c == nil || ![c respondsToSelector:s]) return NO;
    return ((BOOL (*)(id, SEL))objc_msgSend)(c, s);
}


// bbtask#30189：转容器里的自画确认框（外观照系统框：黑 0.4 吞触摸，270 宽圆角 14 模糊底，标题粗 17，正文 13，取消/确定各占一半 44 高）。
@interface SLK30189ConfirmView : UIView
@property (nonatomic, copy) void (^onConfirm)(void);
@property (nonatomic, copy) void (^onCancel)(void);
// bbtask#30867：非 nil 时卡片中心按它的实际 frame 中心每次布局重算（Duo 内横）；nil 保持 30189 原样（整 overlay 居中）。
@property (nonatomic, weak) UIView *contentView;
- (instancetype)initWithFrame:(CGRect)frame title:(NSString *)title text:(NSString *)text cancleText:(NSString *)cancleText confirmText:(NSString *)confirmText;
@end

@implementation SLK30189ConfirmView {
    CGPoint _last30867Center;
    CGRect _last30867Web;
    UIVisualEffectView *_card;
    UILabel *_titleLabel;
    UILabel *_textLabel;
    UIView *_hLine;
    UIView *_vLine;
    UIButton *_cancelBtn;
    UIButton *_confirmBtn;
}

static NSString *SLK30189Str(id v) {
    return [v isKindOfClass:[NSString class]] ? v : @"";
}

- (instancetype)initWithFrame:(CGRect)frame title:(NSString *)title text:(NSString *)text cancleText:(NSString *)cancleText confirmText:(NSString *)confirmText {
    if (self = [super initWithFrame:frame]) {
        self.backgroundColor = [UIColor colorWithWhite:0 alpha:0.4];
        self.accessibilityViewIsModal = YES;

        UIBlurEffectStyle style = UIBlurEffectStyleExtraLight;
        if (@available(iOS 13.0, *)) {
            style = UIBlurEffectStyleSystemThickMaterial;
        }
        _card = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:style]];
        _card.layer.cornerRadius = 14;
        _card.clipsToBounds = YES;
        [self addSubview:_card];

        UIColor *labelColor = [UIColor blackColor];
        UIColor *lineColor = [UIColor colorWithWhite:0.5 alpha:0.4];
        if (@available(iOS 13.0, *)) {
            labelColor = [UIColor labelColor];
            lineColor = [UIColor separatorColor];
        }
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.text = SLK30189Str(title);
        _titleLabel.font = [UIFont boldSystemFontOfSize:17];
        _titleLabel.textColor = labelColor;
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.numberOfLines = 0;
        [_card.contentView addSubview:_titleLabel];

        _textLabel = [[UILabel alloc] init];
        _textLabel.text = SLK30189Str(text);
        _textLabel.font = [UIFont systemFontOfSize:13];
        _textLabel.textColor = labelColor;
        _textLabel.textAlignment = NSTextAlignmentCenter;
        _textLabel.numberOfLines = 0;
        [_card.contentView addSubview:_textLabel];

        _hLine = [[UIView alloc] init];
        _hLine.backgroundColor = lineColor;
        [_card.contentView addSubview:_hLine];
        _vLine = [[UIView alloc] init];
        _vLine.backgroundColor = lineColor;
        [_card.contentView addSubview:_vLine];

        _cancelBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        [_cancelBtn setTitle:SLK30189Str(cancleText) forState:UIControlStateNormal];
        _cancelBtn.titleLabel.font = [UIFont systemFontOfSize:17];
        [_cancelBtn addTarget:self action:@selector(cancelAction) forControlEvents:UIControlEventTouchUpInside];
        [_card.contentView addSubview:_cancelBtn];

        _confirmBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        [_confirmBtn setTitle:SLK30189Str(confirmText) forState:UIControlStateNormal];
        _confirmBtn.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
        [_confirmBtn addTarget:self action:@selector(confirmAction) forControlEvents:UIControlEventTouchUpInside];
        [_card.contentView addSubview:_confirmBtn];
    }
    return self;
}

- (void)cancelAction {
    void (^cb)(void) = self.onCancel;
    self.onCancel = nil;
    self.onConfirm = nil;
    if (cb) cb();
}

- (void)confirmAction {
    void (^cb)(void) = self.onConfirm;
    self.onConfirm = nil;
    self.onCancel = nil;
    if (cb) cb();
}

- (void)layoutSubviews {
    [super layoutSubviews];
    const CGFloat cardW = 270, pad = 20, btnH = 44;
    CGFloat innerW = cardW - pad * 2;
    CGSize ts = [_titleLabel sizeThatFits:CGSizeMake(innerW, CGFLOAT_MAX)];
    CGSize xs = [_textLabel sizeThatFits:CGSizeMake(innerW, CGFLOAT_MAX)];
    CGFloat y = pad;
    _titleLabel.frame = CGRectMake(pad, y, innerW, ceil(ts.height));
    y += ceil(ts.height);
    if (_textLabel.text.length > 0) {
        y += 4;
        _textLabel.frame = CGRectMake(pad, y, innerW, ceil(xs.height));
        y += ceil(xs.height);
    } else {
        _textLabel.frame = CGRectZero;
    }
    y += pad;
    _hLine.frame = CGRectMake(0, y, cardW, 0.5);
    _cancelBtn.frame = CGRectMake(0, y + 0.5, cardW / 2, btnH);
    _confirmBtn.frame = CGRectMake(cardW / 2, y + 0.5, cardW / 2, btnH);
    _vLine.frame = CGRectMake(cardW / 2 - 0.25, y + 0.5, 0.5, btnH);
    CGFloat cardH = y + 0.5 + btnH;
    _card.bounds = CGRectMake(0, 0, cardW, cardH);
    UIView *cv = self.contentView;
    if (cv != nil && cv.window != nil && cv.window == self.window) {
        CGRect r = [cv convertRect:cv.bounds toView:self];
        // 大厅网页会上移到屏外：上下按露出来的部分居中；左右按整个网页（内竖左边故意伸出 32，游戏按整宽居中）。
        CGRect v = CGRectIntersection(r, self.bounds);
        CGFloat cy = CGRectIsEmpty(v) ? CGRectGetMidY(r) : CGRectGetMidY(v);   // 不相交时交集是无穷值，不能拿来算
        _card.center = CGPointMake(CGRectGetMidX(r), cy);
        if (fabs(_card.center.x - _last30867Center.x) > 0.01 || fabs(_card.center.y - _last30867Center.y) > 0.01 || !CGRectEqualToRect(r, _last30867Web)) {
            _last30867Center = _card.center;
            _last30867Web = r;
            SLK30189Log([NSString stringWithFormat:@"[30867] card center x=%.1f y=%.1f web=%@ overlay=%@ vis=%.1f~%.1f", _card.center.x, _card.center.y, NSStringFromCGRect(r), NSStringFromCGRect(self.bounds), CGRectGetMinY(v), CGRectGetMaxY(v)]);
        }
    } else {
        _card.center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    }
}

@end


@implementation FloatButton {
    UIViewController *_webCtrl;
    UIView *rootView;
    
    //-------------------拖拽按钮---------------------
    UIView *_viewPot;
    UIButton *_btn;
    CGPoint beginPoint;
    CGFloat rightMargin;
    CGFloat leftMargin;
    CGFloat topMargin;
    CGFloat bottomMargin;
    CGMutablePathRef pathRef;
    UIPanGestureRecognizer * pan;
    
    //是否横屏
    BOOL isRotationRight;
    OrientationListener *listener;

    // bbtask#30189：自画确认框（转容器里用，随容器同向）
    UIView *_confirmOverlay;
    // bbtask#30189：点确定后进入收尾，不再把小白点挂回（先转后收、手机转动都会触发重新摆位）。
    BOOL _closing;
    // bbtask#30867：开着的系统退出框（弱引用）+ 7 个参数；窗口过渡结束/呈现完成时按此刻样式重判，该换就换成 Duo 自画框。
    __weak UIAlertController *_systemAlert30867;
    NSDictionary *_confirmArgs30867;
    BOOL _swapping30867;
}

// bbtask#30189：取小白点/自画框的父视图（宿主开了转容器=容器，否则=webCtrl.view，原行为）。
- (UIView *)currentRootView {
    id host = _webCtrl;
    if ([host respondsToSelector:@selector(floatButtonContainerView)]) {
        UIView *v = [(id<FloatButtonHost>)host floatButtonContainerView];
        if (v) {
            return v;
        }
    }
    return _webCtrl.viewIfLoaded; // 不用 .view：页面清理后再取会触发 loadView 重建
}

// 小白点是否挂在转容器里（容器坐标按「横向」摆，不读 isRotationRight）。
- (BOOL)inBoxMode {
    return rootView != nil && _webCtrl.viewIfLoaded != nil && rootView != _webCtrl.viewIfLoaded;
}

// bbtask#30189：宿主给的容器坐标安全区（+90° 玩家左=竖窗口顶部，-90° 取底部）；宿主没有该方法=0。
- (UIEdgeInsets)boxSafeInsets {
    id host = _webCtrl;
    if ([host respondsToSelector:@selector(floatButtonContainerSafeInsets)]) {
        return [(id<FloatButtonHost>)host floatButtonContainerSafeInsets];
    }
    return UIEdgeInsetsZero;
}

- (CGFloat)resolvedTopSafeInset {
    // bbtask#30189：转容器里按转角换算后的安全区。
    if ([self inBoxMode]) {
        return [self boxSafeInsets].top;
    }
    CGFloat topInset = 0;

    if (@available(iOS 11.0, *)) {
        topInset = rootView.safeAreaInsets.top;
        if (topInset <= 0 && rootView.window != nil) {
            topInset = rootView.window.safeAreaInsets.top;
        }
    }

    if (topInset <= 0) {
        if (@available(iOS 13.0, *)) {
            for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                if (![scene isKindOfClass:[UIWindowScene class]]) {
                    continue;
                }
                UIWindowScene *windowScene = (UIWindowScene *)scene;
                if (windowScene.activationState != UISceneActivationStateForegroundActive) {
                    continue;
                }
                topInset = windowScene.statusBarManager.statusBarFrame.size.height;
                if (topInset > 0) {
                    break;
                }
            }
        } else {
            topInset = UIApplication.sharedApplication.statusBarFrame.size.height;
        }
    }

    return topInset;
}

// S-1226-P19/P21：Duo 裁切页按页面尺寸直接定小白点，不看安全区（开合时它可能比尺寸晚到，会先摆错）。
// 每行：页面宽、高，球左、球顶，拖动时球中心最右。尺寸不在表里、横屏摆法、转容器、其他页面返回 NULL，走原公式。
// 网页边距表在 InAppBrowserWebViewController.swift 的 duoCutInsets，改一处必须同改另一处。
- (const CGFloat *)duoCutBallRow {
    static const CGFloat rows[3][5] = {
        {466, 678, 350,  36, 366}, // 外屏竖
        {669, 951, 599,  94, 645}, // 内屏竖
        {951, 669, 893, 107, 909}, // 内屏横：右侧黑带中线；电量环清空区最低 105，留 2，同彩票大厅
    };
    id host = _webCtrl;
    if (isRotationRight || [self inBoxMode] || ![host respondsToSelector:@selector(isDuoCutBrowser)] ||
        ![(id<FloatButtonHost>)host isDuoCutBrowser]) return NULL;
    CGSize s = [self resolvedRootBounds].size;
    for (int i = 0; i < 3; i++) {
        if (fabs(s.width - rows[i][0]) < 1 && fabs(s.height - rows[i][1]) < 1) return rows[i];
    }
    return NULL;
}

- (CGFloat)portraitButtonX:(CGFloat)screenW {
    const CGFloat *row = [self duoCutBallRow];
    return row ? row[2] : screenW - 70;
}

- (CGFloat)portraitButtonY {
    const CGFloat *row = [self duoCutBallRow];
    if (row) return row[3];
    // Keep the button below status/notch area plus a small touch-friendly gap.
    return [self resolvedTopSafeInset] + 12.0;
}

- (CGFloat)resolvedLeftSafeInset {
    // bbtask#30189：转容器里按转角换算后的安全区。
    if ([self inBoxMode]) {
        return [self boxSafeInsets].left;
    }
    CGFloat leftInset = 0;

    if (@available(iOS 11.0, *)) {
        leftInset = rootView.safeAreaInsets.left;
        if (leftInset <= 0 && rootView.window != nil) {
            leftInset = rootView.window.safeAreaInsets.left;
        }
    }

    return leftInset;
}

- (CGFloat)resolvedRightSafeInset {
    // bbtask#30189：转容器里按转角换算后的安全区。
    if ([self inBoxMode]) {
        return [self boxSafeInsets].right;
    }
    CGFloat rightInset = 0;

    if (@available(iOS 11.0, *)) {
        rightInset = rootView.safeAreaInsets.right;
        if (rightInset <= 0 && rootView.window != nil) {
            rightInset = rootView.window.safeAreaInsets.right;
        }
    }

    return rightInset;
}

- (CGFloat)resolvedBottomSafeInset {
    // bbtask#30189：转容器里按转角换算后的安全区。
    if ([self inBoxMode]) {
        return [self boxSafeInsets].bottom;
    }
    CGFloat bottomInset = 0;

    if (@available(iOS 11.0, *)) {
        bottomInset = rootView.safeAreaInsets.bottom;
        if (bottomInset <= 0 && rootView.window != nil) {
            bottomInset = rootView.window.safeAreaInsets.bottom;
        }
    }

    return bottomInset;
}

- (CGRect)resolvedRootBounds {
    CGRect bounds = rootView.bounds;
    if (CGRectIsEmpty(bounds) || CGRectGetWidth(bounds) <= 0 || CGRectGetHeight(bounds) <= 0) {
        bounds = [UIScreen mainScreen].bounds;
    }
    return bounds;
}

- (CGFloat)landscapeLeftButtonX {
    // Keep the button away from left-side notch/safe area in landscape.
    return MAX(22.0, [self resolvedLeftSafeInset] + 12.0);
}

- (CGPoint)clampedCenterPoint:(CGPoint)point {
    CGFloat x = MIN(MAX(point.x, leftMargin), rightMargin);
    CGFloat y = MIN(MAX(point.y, topMargin), bottomMargin);
    return CGPointMake(x, y);
}

- (void)clampFloatButtonToVisibleArea {
    if (!_viewPot) {
        return;
    }
    _viewPot.center = [self clampedCenterPoint:_viewPot.center];
}

- (instancetype)initWithController:(UIViewController*)webCtrl{
    //是否横屏
    if (self == [super init])
    {
        _webCtrl = webCtrl;
        rootView = webCtrl.view;
        isRotationRight = FALSE;
        listener = [[OrientationListener alloc]init];
    }
    return self;
}

/// 客服按钮拖拽事件
- (void)panGestureRecognizer:(UIPanGestureRecognizer *) pan {
    if (pan.state == UIGestureRecognizerStateBegan) {
        beginPoint = [pan locationInView:self->rootView];
    }
    
    else if (pan.state == UIGestureRecognizerStateChanged){
        
        CGPoint nowPoint = [pan locationInView:self->rootView];
        
        float offsetX = nowPoint.x - beginPoint.x;
        float offsetY = nowPoint.y - beginPoint.y;
        CGPoint centerPoint = CGPointMake(beginPoint.x + offsetX, beginPoint.y + offsetY);
        _viewPot.center = [self clampedCenterPoint:centerPoint];
    }else if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateFailed){
        [self clampFloatButtonToVisibleArea];
    }
}

/// 设置客服按钮拖拽范围
- (void) updatePangestureRect {
    CGRect bounds = [self resolvedRootBounds];
    CGFloat viewWidth = CGRectGetWidth(_viewPot.bounds) > 0 ? CGRectGetWidth(_viewPot.bounds) : 32.0;
    CGFloat viewHeight = CGRectGetHeight(_viewPot.bounds) > 0 ? CGRectGetHeight(_viewPot.bounds) : 32.0;
    CGFloat halfW = viewWidth / 2.0;
    CGFloat halfH = viewHeight / 2.0;
    CGFloat edgePadding = 8.0;

    //防止越界，控制移动范围
    leftMargin = halfW + MAX([self resolvedLeftSafeInset], edgePadding);
    rightMargin = CGRectGetWidth(bounds) - halfW - MAX([self resolvedRightSafeInset], edgePadding);
    const CGFloat *duoRow = [self duoCutBallRow];
    if (duoRow) rightMargin = duoRow[4];
    topMargin = MAX(halfH + edgePadding, [self portraitButtonY] + halfH);

    CGFloat reservedBottom = MAX([self resolvedBottomSafeInset], edgePadding);
    if (!isRotationRight && ![self inBoxMode]) {
        reservedBottom = MAX(reservedBottom, (CGFloat)kTabBarHeight(_webCtrl));
    }
    bottomMargin = CGRectGetHeight(bounds) - halfH - reservedBottom;

    if (rightMargin < leftMargin) {
        CGFloat centerX = CGRectGetMidX(bounds);
        leftMargin = centerX;
        rightMargin = centerX;
    }
    if (bottomMargin < topMargin) {
        CGFloat centerY = CGRectGetMidY(bounds);
        topMargin = centerY;
        bottomMargin = centerY;
    }

    if (pathRef) {
        CGPathRelease(pathRef);
        pathRef = NULL;
    }

    pathRef=CGPathCreateMutable();
    CGPathMoveToPoint(pathRef, NULL, leftMargin, topMargin);
    CGPathAddLineToPoint(pathRef, NULL, rightMargin, topMargin);
    CGPathAddLineToPoint(pathRef, NULL, rightMargin, bottomMargin);
    CGPathAddLineToPoint(pathRef, NULL, leftMargin, bottomMargin);
    CGPathAddLineToPoint(pathRef, NULL, leftMargin, topMargin);
    CGPathCloseSubpath(pathRef);
}

- (void)floatButtonAction
{
    if (_onFloatButtonClick) {
        _onFloatButtonClick();
    }
}

- (BOOL)isDeviceNotchScreen {
    if (@available(iOS 11.0, *)) {
        UIWindow *mainWindow = [[[UIApplication sharedApplication] delegate] window];
        UIEdgeInsets safeAreaInsets = mainWindow.safeAreaInsets;
        if (safeAreaInsets.top > 20 || safeAreaInsets.bottom > 20 || safeAreaInsets.left > 0 || safeAreaInsets.right > 0) {
            return YES;
        }
    }
    return NO;
}


- (void)addFloatButton
{
    if (_closing) return;
    UIView *newRoot = [self currentRootView];
    if (!newRoot) return; // 页面已清理/未加载，不摆
    rootView = newRoot;
    CGFloat y = [self portraitButtonY];
    CGRect bounds = [self resolvedRootBounds];
    CGFloat screenW = CGRectGetWidth(bounds);
    CGFloat screenH = CGRectGetHeight(bounds);
    //    if (iPhoneX || iPhoneX_R || iPhoneX_Max)
    //    {
    //        y = 44;
    //    }
    if(!_viewPot)
        _viewPot = [[UIView alloc] initWithFrame:CGRectMake(screenW-98, y, 32, 32)];
    _viewPot.backgroundColor = kGrayTransparentColor1;
    _viewPot.layer.cornerRadius = 16;
    _viewPot.layer.masksToBounds = YES;
    if(!_btn)
        _btn = [UIButton buttonWithType:UIButtonTypeCustom];
    
    _btn.frame = CGRectMake(-5, 0, 43, 32);
    
    if (!pan) {
        pan = [[UIPanGestureRecognizer alloc] initWithTarget: self action: @selector(panGestureRecognizer:)];
    }
    
    [_viewPot addGestureRecognizer: pan];
    [self updatePangestureRect];
    // 资源查找：优先 SPM 模块 bundle，回退到插件 framework bundle（Pod），再回退 mainBundle（旧路径兼容）
    NSBundle *pluginBundle = [NSBundle bundleForClass:[self class]];
    NSBundle *resourceBundle = pluginBundle;
    NSURL *spmBundleURL = [pluginBundle URLForResource:@"flutter_inappwebview_ios_flutter_inappwebview_ios_internal" withExtension:@"bundle"];
    if (spmBundleURL) {
        NSBundle *spmBundle = [NSBundle bundleWithURL:spmBundleURL];
        if (spmBundle) {
            resourceBundle = spmBundle;
        }
    }
    UIImage *img = [UIImage imageNamed:@"ic_sp_web_close" inBundle:resourceBundle compatibleWithTraitCollection:nil];
    if (!img) {
        // 兜底（极端情况），保持老行为不至于完全找不到
        NSData *tongueData = [NSData dataWithContentsOfFile:[[NSBundle mainBundle] pathForResource:@"ic_sp_web_close@2x.png" ofType:nil]];
        img = [UIImage imageWithData:tongueData scale:2];
    }
    [_btn setImage:img forState:UIControlStateNormal];
    [_btn setImage:img forState:UIControlStateHighlighted];
    [_btn addTarget:self action:@selector(floatButtonAction) forControlEvents:UIControlEventTouchUpInside];
    [_viewPot addSubview:_btn];
    UILabel * label = [[UILabel alloc] initWithFrame:CGRectMake(43.5, 5, 1, 22)];
    label.backgroundColor = kWhiteColor;
    label.hidden = YES;
    [_viewPot addSubview:label];
    
    //    NSLog(@"++++=====+++++++getOrientation:%@ 使用传入配置", [UIApplication sharedApplication].statusBarOrientation);
    if ([self inBoxMode]) {
        // bbtask#30189：转容器里，小白点摆在容器坐标左侧中间、正着（容器已和游戏同向），不读 isRotationRight / iOS 版本。
        [self placeInBox];
    } else if (@available(iOS 16.0, *)) {
        //    switch ([UIApplication sharedApplication].statusBarOrientation) {
        //        case UIInterfaceOrientationLandscapeRight:
        //        case UIInterfaceOrientationLandscapeLeft:
        // 真横屏
        if (isRotationRight)
        {
            _viewPot.frame = CGRectMake([self landscapeLeftButtonX], (screenH/2) - 16, 32, 32);
            [_viewPot setTransform:CGAffineTransformMakeRotation(M_PI_2)];
        }
        else
        {
            _viewPot.frame = CGRectMake([self portraitButtonX:screenW], y, 32, 32);
            _viewPot.transform = CGAffineTransformIdentity;
        }
        //            break;
        //        case UIInterfaceOrientationPortrait:
        //        default:
        //            // 真竖屏
        //            if (isRotationRight)
        //            {
        //                _viewPot.frame = CGRectMake((kScreenW/2)-16, y - 20, 32, 32);
        //            }
        //            else
        //            {
        //                _viewPot.frame = CGRectMake(kScreenW-70, y - 20, 32, 32);
        //            }
        //            _viewPot.transform = CGAffineTransformIdentity;
        //            break;
        //   }
    }else{
        switch ([UIApplication sharedApplication].statusBarOrientation) {
            case UIInterfaceOrientationLandscapeRight:
            case UIInterfaceOrientationLandscapeLeft:
                // 真横屏
                if (isRotationRight)
                {
                    _viewPot.frame = CGRectMake([self landscapeLeftButtonX], (screenH/2) - 16, 32, 32);
                    [_viewPot setTransform:CGAffineTransformMakeRotation(M_PI_2)];
                }
                else
                {
                    _viewPot.frame = CGRectMake(screenW-70, y, 32, 32);
                    _viewPot.transform = CGAffineTransformIdentity;
                }
                break;
            case UIInterfaceOrientationPortrait:
            default:
                // 真竖屏
                if (isRotationRight)
                {
                    _viewPot.frame = CGRectMake((screenW/2)-16, y, 32, 32);
                }
                else
                {
                    _viewPot.frame = CGRectMake(screenW-70, y, 32, 32);
                }
                _viewPot.transform = CGAffineTransformIdentity;
                break;
        }
    }
    
    [self->rootView addSubview:_viewPot];
    [self updatePangestureRect];
    [self clampFloatButtonToVisibleArea];
    //    self.titleView = view;
}

// bbtask#30189：容器坐标「左侧中间」摆小白点，transform=Identity。
- (void)placeInBox {
    CGRect bounds = [self resolvedRootBounds];
    _viewPot.transform = CGAffineTransformIdentity;
    _viewPot.frame = CGRectMake([self landscapeLeftButtonX], (CGRectGetHeight(bounds) / 2.0) - 16, 32, 32);
    UIEdgeInsets si = [self boxSafeInsets];
    SLK30189Log([NSString stringWithFormat:@"[30189] float in box x=%.0f y=%.0f box=%.0fx%.0f inset=%.0f,%.0f,%.0f,%.0f", CGRectGetMinX(_viewPot.frame), CGRectGetMinY(_viewPot.frame), CGRectGetWidth(bounds), CGRectGetHeight(bounds), si.top, si.left, si.bottom, si.right]);
}

- (void)createCloseButton:(NSDictionary*)dict {
    id callbackIndex = dict[@"callback"];
    NSString *title = [dict objectForKey:@"title"];
    NSString *text = [dict objectForKey:@"text"];
    NSString *confirmText = [dict objectForKey:@"confirmText"];
    NSString *cancleText = [dict objectForKey:@"cancleText"];
    
    __weak typeof(self) weakSelf = self;
    _onFloatButtonClick = ^(){
        __strong typeof(self) strongSelf = weakSelf;
        if (!strongSelf) {
            return ;
        }
        
        //弹出确认框
        if([text isEqual:[NSNull null]]){
            [strongSelf doCallback:callbackIndex args:@"1"];
        }else{
            [strongSelf showConfirmDialog:title text:text cancleText:cancleText confirmText:confirmText callbackIndex:callbackIndex cancleValue:nil otherValue:@"1"];
        }
    };
    
    [listener getOrientation:^(NSString* orientation){
        __strong typeof(self) strongSelf = weakSelf;
        if (!strongSelf) {
            return ;
        }
        // 如果有配置则使用配置的
        if ([dict objectForKey:@"isRotationRight"])
            strongSelf->isRotationRight = ([[dict objectForKey:@"isRotationRight"] isEqual:@"1"]);
        else if ([LANDSCAPE_RIGHT isEqual:orientation]) {
            // 不然就使用目前横竖屏的情况
            strongSelf->isRotationRight = TRUE;
        }
        
        NSLog(@"+++++++++++++++++++listener getOrientation:%@ 使用传入配置:%@", orientation, strongSelf->isRotationRight ? @"横屏":@"竖屏");
        
        //创建浮动窗口
        [self addFloatButton];
    }];
}

- (void)dispose {
    if (_btn) {
        [_btn removeTarget:self action:@selector(floatButtonAction) forControlEvents:UIControlEventTouchUpInside];
        _btn = nil;
    }
    if (pan) {
        [pan removeTarget:self action:@selector(panGestureRecognizer:)];
        pan = nil;
    }
    if (pathRef) {
        CGPathRelease(pathRef);
        pathRef = NULL;
    }
    _onFloatButtonClick = nil;
    [_confirmOverlay removeFromSuperview];
    _confirmOverlay = nil;
    // bbtask#30867：不去 dismiss 系统框（与现状一致），只清引用。
    _systemAlert30867 = nil;
    _confirmArgs30867 = nil;
    _swapping30867 = NO;
}

/// 更新按钮位置（根据方向变化）
- (void)updatePosition:(BOOL)isLandscape {
    if (!_viewPot || _closing) return;

    UIView *newRoot = [self currentRootView];
    if (!newRoot) return;
    rootView = newRoot;
    if ([self inBoxMode]) {
        // bbtask#30189：转容器里不看外部传入的横竖，固定摆容器左侧中间。
        [self updatePangestureRect];
        [self placeInBox];
        [self updatePangestureRect];
        [self clampFloatButtonToVisibleArea];
        NSLog(@"[FloatButton] updatePosition: 转容器");
        return;
    }
    isRotationRight = isLandscape;
    [self updatePangestureRect];

    CGFloat y = [self portraitButtonY];
    CGRect bounds = [self resolvedRootBounds];
    CGFloat screenW = CGRectGetWidth(bounds);
    CGFloat screenH = CGRectGetHeight(bounds);

    if (isLandscape) {
        // 横屏布局：左侧垂直居中
        _viewPot.frame = CGRectMake([self landscapeLeftButtonX], (screenH/2) - 16, 32, 32);
        [_viewPot setTransform:CGAffineTransformMakeRotation(M_PI_2)];
    } else {
        // 竖屏布局：右上角
        _viewPot.frame = CGRectMake([self portraitButtonX:screenW], y, 32, 32);
        _viewPot.transform = CGAffineTransformIdentity;
    }
    [self updatePangestureRect];
    [self clampFloatButtonToVisibleArea];

    NSLog(@"[FloatButton] updatePosition: %@", isLandscape ? @"横屏" : @"竖屏");
}

// 显示关闭小窗口
- (void)restoreVisibility {
    if (!_viewPot || _closing) return;
    UIView *newRoot = [self currentRootView];
    if (!newRoot) return;
    rootView = newRoot;

    _viewPot.hidden = NO;
    _viewPot.alpha = 1.0;
    if (_viewPot.superview != rootView) {
        [rootView addSubview:_viewPot];
    } else {
        [rootView bringSubviewToFront:_viewPot];
    }
    if (_confirmOverlay.superview) {
        [rootView bringSubviewToFront:_confirmOverlay];
    }
    [rootView setNeedsLayout];
    [rootView layoutIfNeeded];
    [self updatePosition:isRotationRight];

    NSLog(@"[FloatButton] restoreVisibility frame:%@", NSStringFromCGRect(_viewPot.frame));
}

- (void)handleCreateCloseButton:(FlutterMethodCall*)call result:(FlutterResult)result {
    NSDictionary *dict = call.arguments;
    [self createCloseButton:dict];
    result(nil);
}


- (void)doCallback:(id)callback args:(id)args {
    //    NSMutableDictionary *dict = [[NSMutableDictionary alloc]init];
    //    [dict setValue:callback forKey:@"callback"];
    //    [dict setValue:args forKey:@"args"];
    //    [_methodChannel invokeMethod:@"doCallback" arguments:dict];
    // bbtask#28676：宿主开启接管时交给宿主（Dart）先转后收；未开启时行为不变。
    id host = _webCtrl;
    if ([host respondsToSelector:@selector(handleFloatCloseByHost)] &&
        [(id<FloatButtonHost>)host handleFloatCloseByHost]) {
        return;
    }
    [(id<FloatButtonHost>)_webCtrl close];
}

- (UIViewController *) topMostController {
    UIViewController* topController = [UIApplication sharedApplication].keyWindow.rootViewController;
    while(topController.presentedViewController){
        topController = topController.presentedViewController;
    }
    //    [[UIDevice currentDevice] setValue:@(UIDeviceOrientationLandscapeRight) forKey:@"orientation"];
    return topController;
}

////是否允许旋转
//- (BOOL)shouldAutorotate {
//    NSLog(@"%s",__FUNCTION__);
//    return YES;
//}
////present时可支持的旋转方向（present时在supportedInterfaceOrientations前执行）
//- (UIInterfaceOrientation)preferredInterfaceOrientationForPresentation {
//    NSLog(@"%s",__FUNCTION__);
////    if (_orientationMask & UIInterfaceOrientationMaskLandscapeLeft) {
////        return UIInterfaceOrientationLandscapeLeft;
////    }
////    return UIInterfaceOrientationPortrait;
//    return UIInterfaceOrientationLandscapeRight;
//}
////支持的旋转方向
//- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
//    NSLog(@"%s",__FUNCTION__);
////    if ([AppDelegate sharedInstance].supportLandscape) {
////        return _orientationMask | UIInterfaceOrientationMaskLandscapeLeft;
////    } else {
////        return UIInterfaceOrientationMaskPortrait;
////    }
//    return UIInterfaceOrientationLandscapeRight;
//}

// 确认：原 showConfirmDialog 里确定按钮的处理，系统框与自画框共用。
- (void)confirmTapped:(id)callbackIndex otherValue:(id)otherValue {
    if (otherValue) {
        // bbtask#30189：点确定即禁小白点，防连点；放在确定分支内，确定但不退出时才不会永久点不了。
        _viewPot.userInteractionEnabled = NO;
        _closing = YES;
        [(id<FloatButtonHost>)_webCtrl updateOrientation];
        // bbtask#28676：宿主接管关闭时不再固定等 0.1s，直接交给宿主先转后收；未接管时原样。
        id host = _webCtrl;
        if ([host respondsToSelector:@selector(isFloatCloseDeferredToHost)] &&
            [(id<FloatButtonHost>)host isFloatCloseDeferredToHost]) {
            [_viewPot removeFromSuperview];
            [self doCallback:callbackIndex args:otherValue];
            return;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1*NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self->_viewPot removeFromSuperview];
            [self doCallback:callbackIndex args:otherValue];
        });
    }
}

// 取消：原 showConfirmDialog 里取消按钮的处理。
- (void)cancelTapped:(id)callbackIndex cancleValue:(id)cancleValue {
    if (cancleValue) {
        [self doCallback:callbackIndex args:cancleValue];
        [_viewPot removeFromSuperview];
    }
}

// 弹出确认窗口
- (void)showConfirmDialog:(NSString*)title
                     text:(NSString*)text
               cancleText:(NSString*)cancleText
              confirmText:(NSString*)confirmText
            callbackIndex:(id)callbackIndex
              cancleValue:(id)cancleValue
               otherValue:(id)otherValue
{
    // bbtask#30189：网页被转成横着（转容器）且当前没有别的弹层时，用容器里的自画框（随容器与游戏同向，窗口不转）；其余走系统框。
    id host = _webCtrl;
    BOOL hostRotated = [host respondsToSelector:@selector(isContentRotatedToLandscape)] &&
                       [(id<FloatButtonHost>)host isContentRotatedToLandscape];
    BOOL presented = _webCtrl.navigationController.presentedViewController != nil;
    BOOL useRotated = hostRotated && !presented && [self inBoxMode];
    SLK30189Log([NSString stringWithFormat:@"[30189] confirm style=%@ rot=%d presented=%d", useRotated ? @"rotated" : @"system", hostRotated, presented]);
    if (useRotated) {
        [self showRotatedConfirm:title text:text cancleText:cancleText confirmText:confirmText callbackIndex:callbackIndex cancleValue:cancleValue otherValue:otherValue duoContentCenter:NO];
        return;
    }
    // bbtask#30867/31211：iPhone Duo（内外屏、横竖都算）或 Duo 展开+窗口横向，且没有别的弹层时，走自画框并按网页视图实际 frame 居中；闸外（普通 iPhone、iPad）仍走下面的系统框。
    BOOL duo = SLK30867HostIsDuoUnfolded();
    BOOL duoHost = [host respondsToSelector:@selector(isDuoHostBrowser)] && [(id<FloatButtonHost>)host isDuoHostBrowser];
    UIWindow *w30867 = rootView.window;
    BOOL landscape = w30867 != nil && CGRectGetWidth(w30867.bounds) > CGRectGetHeight(w30867.bounds);
    BOOL useDuoCard = !useRotated && !presented && rootView != nil && (duoHost || (duo && landscape));
    if (duo || duoHost) {
        SLK30189Log([NSString stringWithFormat:@"[30867] confirm duo=%d landscape=%d useDuoCard=%d presented=%d win=%.0fx%.0f duoHost=%d", duo, landscape, useDuoCard, presented, w30867 ? CGRectGetWidth(w30867.bounds) : 0, w30867 ? CGRectGetHeight(w30867.bounds) : 0, duoHost]);
    }
    if (useDuoCard) {
        [self showRotatedConfirm:title text:text cancleText:cancleText confirmText:confirmText callbackIndex:callbackIndex cancleValue:cancleValue otherValue:otherValue duoContentCenter:YES];
        return;
    }

    [self presentSystemConfirm30867:title text:text cancleText:cancleText confirmText:confirmText callbackIndex:callbackIndex cancleValue:cancleValue otherValue:otherValue];
}

// bbtask#30867：系统退出框（原 showConfirmDialog 末段原样搬出），建框后记弱引用和参数供过渡结束后重判。
- (void)presentSystemConfirm30867:(NSString *)title
                             text:(NSString *)text
                       cancleText:(NSString *)cancleText
                      confirmText:(NSString *)confirmText
                    callbackIndex:(id)callbackIndex
                      cancleValue:(id)cancleValue
                       otherValue:(id)otherValue
{
    // 初始化对话框
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:text preferredStyle:UIAlertControllerStyleAlert];
    // bbtask#30189：弹框方向由 UIAlertController+viewc 跟随当前界面方向，这里不再指定。
    
    _systemAlert30867 = alert;
    _confirmArgs30867 = @{
        @"title": title ?: [NSNull null],
        @"text": text ?: [NSNull null],
        @"cancleText": cancleText ?: [NSNull null],
        @"confirmText": confirmText ?: [NSNull null],
        @"callbackIndex": callbackIndex ?: [NSNull null],
        @"cancleValue": cancleValue ?: [NSNull null],
        @"otherValue": otherValue ?: [NSNull null],
    };

    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:confirmText style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){
        __strong typeof(self) strongSelf = weakSelf;
        if (strongSelf) {
            strongSelf->_systemAlert30867 = nil;
            strongSelf->_confirmArgs30867 = nil;
        }
        if (strongSelf && otherValue) {
            [strongSelf confirmTapped:callbackIndex otherValue:otherValue];
        }
    }]];
    
    [alert addAction:[UIAlertAction actionWithTitle:cancleText style:UIAlertActionStyleCancel handler:^(UIAlertAction *action){
        __strong typeof(self) strongSelf = weakSelf;
        if (strongSelf) {
            strongSelf->_systemAlert30867 = nil;
            strongSelf->_confirmArgs30867 = nil;
        }
        if (strongSelf && cancleValue) {
            [strongSelf cancelTapped:callbackIndex cancleValue:cancleValue];
        }
    }]];
    // 弹出对话框
    // bbtask#30867：呈现完成后重判一次（点小白点后很快展开时，过渡结束那刻框还在呈现中会被跳过）。
    [[self topMostController] presentViewController:alert animated:true completion:^{
        __strong typeof(self) strongSelf = weakSelf;
        if (strongSelf) [strongSelf reconcileConfirm30867:@"presented"];
    }];
}

- (void)confirmSizeTransitionDidEnd {
    [self reconcileConfirm30867:@"transition"];
}

// bbtask#30867：网页单独变化（如合上后给右侧栏让位）时弹层自己不会排版，让它重算卡片中心。
- (void)webContentDidLayout {
    SLK30189ConfirmView *overlay = (SLK30189ConfirmView *)_confirmOverlay;
    if (overlay.superview != nil && overlay.contentView != nil) {
        [overlay setNeedsLayout];
    }
}

// bbtask#30867：系统退出框开着时窗口变横且 Duo 已展开 → 无动画关掉系统框，改弹居中自画框（单向）。
// 程序 dismiss 不触发 UIAlertAction handler（不走取消/确定）；换框不经 showConfirmDialog（避免 presented 闸把自己的框当别的弹层、避免多打 [30189] confirm style）。
- (void)reconcileConfirm30867:(NSString *)reason {
    UIAlertController *a = _systemAlert30867;
    if (_closing || _swapping30867 || a == nil || _confirmArgs30867 == nil) return;
    if (a.presentingViewController == nil || a.isBeingDismissed) return;          // 已关/正在关（含用户刚点按钮）
    id host = _webCtrl;
    BOOL hostRotated = [host respondsToSelector:@selector(isContentRotatedToLandscape)] &&
                       [(id<FloatButtonHost>)host isContentRotatedToLandscape];
    if (hostRotated) return;                                                     // 转容器（30189），不打日志
    UIViewController *pvc = _webCtrl.navigationController.presentedViewController;
    if (pvc != nil && pvc != a) return;                                          // 别的弹层
    UIView *rv = [self currentRootView] ?: rootView;                             // 局部变量，不写 ivar
    UIWindow *w = rv.window;
    BOOL duo = SLK30867HostIsDuoUnfolded();
    BOOL landscape = w != nil && CGRectGetWidth(w.bounds) > CGRectGetHeight(w.bounds);
    // reason=transition 时每次都打一行结果；reason=presented 时非 Duo 不打（普通 iPhone 无 [30867] 日志）。
    BOOL logIt = [reason isEqualToString:@"transition"] || duo;
    void (^logResult)(NSString *) = ^(NSString *res) {
        if (!logIt) return;
        SLK30189Log([NSString stringWithFormat:@"[30867] reconcile reason=%@ duo=%d landscape=%d win=%.0fx%.0f result=%@", reason, duo, landscape, w ? CGRectGetWidth(w.bounds) : 0, w ? CGRectGetHeight(w.bounds) : 0, res]);
    };
    if (!landscape) { logResult(@"noop-portrait"); return; }                     // 竖窗口：系统框就是对的
    if (!duo) { logResult(@"skipped-duo0"); return; }
    if (rv == nil || rv != _webCtrl.viewIfLoaded) { logResult(@"not-root"); return; } // 只在非转容器 rootView 上换
    if (a.isBeingPresented || a.transitionCoordinator != nil) { logResult(@"deferred"); return; } // 呈现/过渡中系统会拒 dismiss；呈现中由 present completion 再来
    logResult(@"swap");
    NSDictionary *args = _confirmArgs30867;
    _swapping30867 = YES;
    __weak typeof(self) weakSelf = self;
    [a dismissViewControllerAnimated:NO completion:^{
        __strong typeof(self) s = weakSelf;
        if (!s) return;
        s->_swapping30867 = NO;
        s->_systemAlert30867 = nil;
        s->_confirmArgs30867 = nil;
        if (s->_closing) return;
        s->rootView = [s currentRootView] ?: s->rootView;   // 与 updatePosition 同法，保证自画框挂在当前根视图
        id (^val)(NSString *) = ^id(NSString *k) { id v = args[k]; return v == [NSNull null] ? nil : v; };
        [s showRotatedConfirm:val(@"title") text:val(@"text") cancleText:val(@"cancleText") confirmText:val(@"confirmText")
                callbackIndex:val(@"callbackIndex") cancleValue:val(@"cancleValue") otherValue:val(@"otherValue")
             duoContentCenter:YES];
    }];
}

// bbtask#30189：容器里的自画确认框（原签名，转容器路径用，行为不变）。
- (void)showRotatedConfirm:(NSString*)title
                      text:(NSString*)text
                cancleText:(NSString*)cancleText
               confirmText:(NSString*)confirmText
             callbackIndex:(id)callbackIndex
               cancleValue:(id)cancleValue
                otherValue:(id)otherValue
{
    [self showRotatedConfirm:title text:text cancleText:cancleText confirmText:confirmText callbackIndex:callbackIndex cancleValue:cancleValue otherValue:otherValue duoContentCenter:NO];
}

// bbtask#30867：duoCenter 为 YES 时卡片中心按网页视图实际 frame 居中（Duo 内横）；NO 保持 30189 原样。
- (void)showRotatedConfirm:(NSString*)title
                      text:(NSString*)text
                cancleText:(NSString*)cancleText
               confirmText:(NSString*)confirmText
             callbackIndex:(id)callbackIndex
               cancleValue:(id)cancleValue
                otherValue:(id)otherValue
          duoContentCenter:(BOOL)duoCenter
{
    if (_confirmOverlay.superview) {
        return; // 不重复弹
    }
    SLK30189ConfirmView *overlay = [[SLK30189ConfirmView alloc] initWithFrame:rootView.bounds
                                                                         title:title
                                                                          text:text
                                                                    cancleText:cancleText
                                                                   confirmText:confirmText];
    overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    if (duoCenter) {
        id hostObj = _webCtrl;
        UIView *web = [hostObj respondsToSelector:@selector(floatButtonWebContentView)] ? [(id<FloatButtonHost>)hostObj floatButtonWebContentView] : nil;
        if (web != nil) {
            overlay.contentView = web;
        } else {
            SLK30189Log(@"[30867] web view missing, card=overlay center");
        }
    }
    __weak typeof(self) weakSelf = self;
    __weak SLK30189ConfirmView *weakOverlay = overlay;
    overlay.onConfirm = ^{
        SLK30189Log(@"[30189] rotated confirm tap=confirm");
        [weakOverlay removeFromSuperview]; // 先同步移除再调方法
        __strong typeof(self) strongSelf = weakSelf;
        if (strongSelf && otherValue) {
            [strongSelf confirmTapped:callbackIndex otherValue:otherValue];
        }
    };
    overlay.onCancel = ^{
        SLK30189Log(@"[30189] rotated confirm tap=cancel");
        [weakOverlay removeFromSuperview];
        __strong typeof(self) strongSelf = weakSelf;
        if (strongSelf && cancleValue) {
            [strongSelf cancelTapped:callbackIndex cancleValue:cancleValue];
        }
    };
    _confirmOverlay = overlay;
    [rootView addSubview:overlay];
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, overlay);
}

@end
