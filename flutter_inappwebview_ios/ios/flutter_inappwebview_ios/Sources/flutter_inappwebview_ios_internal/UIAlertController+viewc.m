#import <UIKit/UIKit.h>
//
//  UIAlertController+viewc.m
//  flutter_inappwebview
//
//  Created by baby on 16/10/2022.
//

#import "UIAlertController+viewc.h"
#import <objc/runtime.h>
#import <objc/message.h>

// bbtask#30189：日志出口。NSLog + 运行时找 SLKQaLog 的 +append:（本插件不直接依赖 slk_qa_log）进 QA 日志。
void SLK30189Log(NSString *line) {
    NSLog(@"%@", line);
    Class cls = NSClassFromString(@"SLKQaLog");
    SEL sel = NSSelectorFromString(@"append:");
    if (cls && [cls respondsToSelector:sel]) {
        ((void (*)(id, SEL, NSString *))objc_msgSend)(cls, sel, line);
    }
}

static const void *kAlert30189LastLogKey = &kAlert30189LastLogKey;

// bbtask#30189：弹窗一律跟随当前界面方向，不再自己决定方向（避免系统按弹窗掩码转屏）。
// 取当前界面方向，有效值 1~4，取不到返回 0；src 返回来源。
static NSInteger alert30189CurOrientation(UIAlertController *alert, NSString **src) {
    if (@available(iOS 13.0, *)) {
        UIWindowScene *scene = alert.viewIfLoaded.window.windowScene;
        if (scene) {
            NSInteger o = (NSInteger)scene.interfaceOrientation;
            if (o >= 1 && o <= 4) { *src = @"win"; return o; }
        }
        scene = alert.presentingViewController.view.window.windowScene;
        if (scene) {
            NSInteger o = (NSInteger)scene.interfaceOrientation;
            if (o >= 1 && o <= 4) { *src = @"presenter"; return o; }
        }
        // 前台活跃的场景优先；找不到再接受前台非活跃（如系统弹层盖住时）。
        UISceneActivationState states[2] = { UISceneActivationStateForegroundActive, UISceneActivationStateForegroundInactive };
        for (int i = 0; i < 2; i++) {
            for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
                if (![s isKindOfClass:[UIWindowScene class]]) continue;
                if (s.activationState != states[i]) continue;
                NSInteger o = (NSInteger)((UIWindowScene *)s).interfaceOrientation;
                if (o >= 1 && o <= 4) { *src = (i == 0) ? @"scene" : @"scene-inactive"; return o; }
            }
        }
    }
    return 0;
}

// 按弹框实例去重：同一个弹框同一条日志只打一次。
static void alert30189Log(UIAlertController *alert, NSInteger cur, NSUInteger mask, NSString *src) {
    NSString *line = [NSString stringWithFormat:@"[30189] alert mask alert=%p cur=%ld mask=%lu src=%@", alert, (long)cur, (unsigned long)mask, src];
    NSString *last = objc_getAssociatedObject(alert, kAlert30189LastLogKey);
    if ([line isEqualToString:last]) return;
    objc_setAssociatedObject(alert, kAlert30189LastLogKey, line, OBJC_ASSOCIATION_COPY_NONATOMIC);
    SLK30189Log(line);
}

@implementation UIAlertController (viewc)


// 支持哪些屏幕方向
- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    NSString *src = @"fallback";
    if (self.isBeingDismissed) {
        UIInterfaceOrientationMask pm = self.presentingViewController.supportedInterfaceOrientations;
        if (pm != 0) {
            alert30189Log(self, 0, pm, @"dismissing");
            return pm;
        }
    }
    NSInteger cur = alert30189CurOrientation(self, &src);
    if (cur >= 1 && cur <= 4) {
        UIInterfaceOrientationMask m = (UIInterfaceOrientationMask)(1 << cur);
        alert30189Log(self, cur, m, src);
        return m;
    }
    UIInterfaceOrientationMask pm = self.presentingViewController.supportedInterfaceOrientations;
    if (pm != 0) {
        alert30189Log(self, 0, pm, @"presenter");
        return pm;
    }
    alert30189Log(self, 0, UIInterfaceOrientationMaskPortrait, @"fallback");
    return UIInterfaceOrientationMaskPortrait;
}

// 默认的屏幕方向（当前ViewController必须是通过模态出来的UIViewController（模态带导航的无效）方式展现出来的，才会调用这个方法）
- (UIInterfaceOrientation)preferredInterfaceOrientationForPresentation {
    NSString *src = @"fallback";
    NSInteger cur = alert30189CurOrientation(self, &src);
    if (cur >= 1 && cur <= 4) {
        return (UIInterfaceOrientation)cur;
    }
    // 与 supportedInterfaceOrientations 同源：取不到当前方向时按呈现者掩码里的第一个方向。
    UIInterfaceOrientationMask pm = self.presentingViewController.supportedInterfaceOrientations;
    // 顺序：竖(1)→右横(3)→左横(4)→倒竖(2)；mask 位 = 1 << 方向值。
    static const NSInteger order[4] = {1, 3, 4, 2};
    for (int i = 0; i < 4; i++) {
        if (pm & (1u << order[i])) return (UIInterfaceOrientation)order[i];
    }
    return UIInterfaceOrientationPortrait;
}
@end
