
#import <UIKit/UIKit.h>
#import <Flutter/Flutter.h>

typedef void(^floatButtonClickDelegate)(void);

// FloatButton 的宿主 ViewController 协议。Swift 端
// InAppBrowserWebViewController 通过 extension 声明 conformance，
// 让 FloatButton 不直接引用 Swift 类（避免 OC↔Swift 循环依赖，
// 解锁 SPM target 拆分）。
@protocol FloatButtonHost <NSObject>
- (void)close;
- (void)updateOrientation;
@optional
/// bbtask#28676：宿主接管悬浮按钮关闭时返回 YES（宿主负责最终 close）；未开启接管返回 NO，按原样直接 close。
- (BOOL)handleFloatCloseByHost;
/// bbtask#28676：宿主是否已开启接管（只查询，不触发）；开启时确认后不再固定等 0.1s。
- (BOOL)isFloatCloseDeferredToHost;
/// bbtask#30189：网页被转成横着（竖窗口里转 ±90° 容器）时返回 YES；宿主没开该功能返回 NO。
- (BOOL)isContentRotatedToLandscape;
/// bbtask#30189：小白点、自画确认框的父视图；开启转容器时返回容器，否则返回宿主的 view。
- (nullable UIView *)floatButtonContainerView;
/// bbtask#30189：转容器坐标下的安全区（按转角把竖窗口的安全区换算到容器的左右上下）。
- (UIEdgeInsets)floatButtonContainerSafeInsets;
/// bbtask#30867：网页视图（WKWebView 所在 view），用于 Duo 展开横握时退出确认框按网页居中；宿主没开返回 nil。
- (nullable UIView *)floatButtonWebContentView;
/// bbtask#31211：宿主是 iPhone Duo（内外屏都为 YES）；普通机为 NO。
- (BOOL)isDuoHostBrowser;
/// S-1226-P21：iPhone Duo 上的裁切页；普通机、不裁切页（含东方彩票大厅）为 NO。
- (BOOL)isDuoCutBrowser;
@end

@interface FloatButton : NSObject

@property (nonatomic, copy) floatButtonClickDelegate onFloatButtonClick;

- (instancetype)initWithController:(UIViewController*)webCtrl;

- (void)createCloseButton:(NSDictionary*)dict ;

- (void)dispose;

// 创建关闭按钮
- (void)handleCreateCloseButton:(FlutterMethodCall*)call result:(FlutterResult)result;

// 更新按钮位置（根据方向）
- (void)updatePosition:(BOOL)isLandscape;

// 按当前根视图尺寸重新显示并摆放按钮（iPhone Duo 开合后尺寸变化，见 relayoutCloseButtonOnResize）
- (void)restoreVisibility;

// bbtask#30867：宿主在窗口尺寸过渡结束时调，开着的系统退出框按此刻样式重判（Duo 外屏开框后展开到内横 → 换成居中自画框）。
- (void)confirmSizeTransitionDidEnd;

// bbtask#30867：宿主每次重排网页后调，开着的自画框按网页新位置重算中心。
- (void)webContentDidLayout;

//显示确认框
- (void)showConfirmDialog:(NSString*)title
                     text:(NSString*)text
               cancleText:(NSString*)cancleText
              confirmText:(NSString*)confirmText
            callbackIndex:(id)callbackIndex
              cancleValue:(id)cancleValue
               otherValue:(id)otherValue;
@end

