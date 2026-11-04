//
//  InAppBrowserNavigationController.swift
//  flutter_inappwebview
//
//  Created by Lorenzo Pichilli on 14/02/21.
//

import UIKit
import Foundation

/// 浏览器临时窗口的根控制器：允许方向取打开前的前台窗口根控制器（App 主页面）的设置。
/// 普通 UIViewController 默认允许「竖 + 左横 + 右横」：浏览器页收起后、临时窗口释放前，
/// 系统按它重新取方向，App 锁的竖屏就此失效且之后不会再取回（iPhone Duo 外屏关掉竖屏 H5
/// 游戏后能横过来）。
class InAppBrowserHostRootViewController: UIViewController {
    weak var hostWindow: UIWindow?

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return hostWindow?.rootViewController?.supportedInterfaceOrientations
            ?? super.supportedInterfaceOrientations
    }
}

public class InAppBrowserNavigationController: UINavigationController {
    var tmpWindow: UIWindow?
    var tempshouldAutorotate:Bool?
    var tempOrienta:UIInterfaceOrientationMask?

    deinit {
        debugPrint("InAppBrowserNavigationController - dealloc")
        tmpWindow?.windowLevel = UIWindow.Level(rawValue: 0.0)
        tmpWindow = nil
        if #available(iOS 13.0, *) {
            if let keyWindow = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .flatMap({ $0.windows })
                .first(where: { $0.isKeyWindow }) {
                keyWindow.makeKeyAndVisible()
            } else {
                UIApplication.shared.delegate?.window??.makeKeyAndVisible()
            }
        } else {
            UIApplication.shared.delegate?.window??.makeKeyAndVisible()
        }
    }
    
   #if swift(>=4.2)



    override public var shouldAutorotate: Bool{
//        return faceOrientation == UIInterfaceOrientationMask.all
        return tempshouldAutorotate!
    }




    override public var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return tempOrienta!
    }


    #else

    override func shouldAutorotate() -> Bool {
        return tempshouldAutorotate!
    }

    override func supportedInterfaceOrientations() -> UIInterfaceOrientationMask {
        return tempOrienta!
    }

    #endif
}
