//
//  InAppBrowserWebViewController.swift
//  flutter_inappwebview
//
//  Created by Lorenzo on 17/09/18.
//

import Flutter
import UIKit
import WebKit
import Foundation
#if SWIFT_PACKAGE
// SPM: 拆 OC target，需要显式 import 才能用 FloatButton / FloatButtonHost
import flutter_inappwebview_ios_internal
#endif
// CocoaPods 单 target 模式下，OC public header 自动通过 umbrella 可见

public class InAppBrowserWebViewController: UIViewController, InAppBrowserDelegate, UIScrollViewDelegate, UISearchBarDelegate, Disposable {
    static let METHOD_CHANNEL_NAME_PREFIX = "com.pichillilorenzo/flutter_inappbrowser_"
    
    var closeButton: UIBarButtonItem!
    var reloadButton: UIBarButtonItem!
    var backButton: UIBarButtonItem!
    var forwardButton: UIBarButtonItem!
    var shareButton: UIBarButtonItem!
    var searchBar: UISearchBar!
    var progressBar: UIProgressView!
    var menuButton: UIBarButtonItem?
    // 可拖拽关闭按钮
    var floatBtn:FloatButton?
    var view22:UIView!
    //朝向
    var faceOrientation:UIInterfaceOrientationMask = UIInterfaceOrientationMask.portrait
    private var _menu: Any?
    @available(iOS 13.0, *)
    var menu: UIMenu? {
        set {
            _menu = newValue
        }
        get {
            return _menu as? UIMenu
        }
    }
    
    var tmpWindow: UIWindow?
    /// bbtask#28676：悬浮按钮关闭是否交给宿主（默认关，关时行为不变）。
    var deferFloatCloseToHost = false
    /// bbtask#28676：冻结开启时转屏前截下的游戏页最后一帧（外包黑底），转屏期间反向旋转保持物理朝向不动，直到收起。
    var freezeSnapshotView: UIView?
    /// bbtask#28676：冻结期间关掉了 UIKit 动画（让转屏瞬时完成），需在转屏结束或页面消失时恢复。
    var freezeDisabledAnimations = false
    var id: String = ""
    var plugin: SwiftFlutterPlugin?
    var windowId: Int64?
    var webView: InAppWebView?
    var channelDelegate: InAppBrowserChannelDelegate?
    var initialUrlRequest: URLRequest?
    var initialFile: String?
    var contextMenu: [String: Any]?
    var browserSettings: InAppBrowserSettings?
    var webViewSettings: InAppWebViewSettings?
    var initialData: String?
    var initialMimeType: String?
    var initialEncoding: String?
    var initialBaseUrl: String?
    var previousStatusBarStyle = -1
    var initialUserScripts: [[String: Any]] = []
    var pullToRefreshInitialSettings: [String: Any?] = [:]
    var isHidden = false
    var menuItems: [InAppBrowserMenuItem] = []
    /// 上次按尺寸摆放小白点时的页面尺寸（见 viewDidLayoutSubviews）。
    private var lastFloatButtonLayoutSize: CGSize = .zero
    /// S-1226-P21：上次按尺寸重算网页边距时的页面尺寸（只有 Duo 裁切页用）。
    private var lastDuoWebLayoutSize: CGSize = .zero
    private var webViewLayoutConstraints: [NSLayoutConstraint] = []

    // MARK: bbtask#30189 横屏=1/强制=0：竖窗口里把网页+小白点+自画框放进同一个转 ±90° 的容器
    /// 旋转容器。只在 loadView 且设置 rotateContentToLandscape 为 true 时建一次；nil=总开关关，下面所有新逻辑都不走。
    var rotationContainer: UIView?
    /// 当前网页是否被转了（窗口竖=转，窗口本就横=不转）。
    var contentRotated = false
    /// 转的方向：+π/2（Home 在右拿）、-π/2（Home 在左拿），初值 +π/2。
    var rotationAngle: CGFloat = .pi / 2
    /// 自己的页面尺寸记录，不复用 lastFloatButtonLayoutSize。
    var lastRotationLayoutSize: CGSize = .zero
    var lastRotationLogKey = ""
    var isTrackingDeviceOrientation = false
    var webLoadingObservation: NSKeyValueObservation?

    public override func loadView() {
        guard let plugin = plugin, let registrar = plugin.registrar else {
            return
        }
        
        let channel = FlutterMethodChannel(name: InAppBrowserWebViewController.METHOD_CHANNEL_NAME_PREFIX + id, binaryMessenger: registrar.messenger())
        channelDelegate = InAppBrowserChannelDelegate(channel: channel)
        
        var userScripts: [UserScript] = []
        for initialUserScript in initialUserScripts {
            userScripts.append(UserScript.fromMap(map: initialUserScript, windowId: windowId)!)
        }
        
        let preWebviewConfiguration = InAppWebView.preWKWebViewConfiguration(settings: webViewSettings)
        if let wId = windowId, let webViewTransport = plugin.inAppWebViewManager?.windowWebViews[wId] {
            webView = webViewTransport.webView
            webView!.contextMenu = contextMenu
            webView!.initialUserScripts = userScripts
        } else {
            webView = InAppWebView(id: nil,
                                   plugin: nil,
                                   frame: .zero,
                                   configuration: preWebviewConfiguration,
                                   contextMenu: contextMenu,
                                   userScripts: userScripts)
        }
        
        guard let webView = webView else {
            return
        }
        
        webView.inAppBrowserDelegate = self
        webView.id = id
        webView.plugin = plugin
        webView.channelDelegate = WebViewChannelDelegate(webView: webView, channel: channel)
        
        let pullToRefreshSettings = PullToRefreshSettings()
        let _ = pullToRefreshSettings.parse(settings: pullToRefreshInitialSettings)
        let pullToRefreshControl = PullToRefreshControl(plugin: plugin, id: id, settings: pullToRefreshSettings)
        webView.pullToRefreshControl = pullToRefreshControl
        pullToRefreshControl.delegate = webView
        pullToRefreshControl.prepare()
        
        let findInteractionController = FindInteractionController(
            plugin: plugin,
            id: id, webView: webView, settings: nil)
        webView.findInteractionController = findInteractionController
        findInteractionController.prepare()
        
        prepareWebView()
        webView.windowCreated = true
        
        progressBar = UIProgressView(progressViewStyle: .bar)
        progressBar.isHidden = true
        
        view = UIView()
        let isCutTopButtom:Bool = (browserSettings?.isCutTopButtom)! // 是否裁切
        if browserSettings?.rotateContentToLandscape == true {
            // bbtask#30189：总开关。设置为 true 才建容器；网页和进度条都放进容器。
            setupRotationContainer(webView: webView, isCutTopButtom: isCutTopButtom)
        } else {
            setupWebViewLayout(isCutTopButtom: isCutTopButtom)
            view.insertSubview(progressBar, aboveSubview: webView)
        }
    }

    private func setupWebViewLayout(isCutTopButtom: Bool) {
        view.addSubview(webView!)
        webView!.translatesAutoresizingMaskIntoConstraints = false

        if isCutTopButtom {
            view.backgroundColor = .black
        }

        updateWebViewLayoutConstraints()
    }

    private func updateWebViewLayoutConstraints(isLandscapeOverride: Bool? = nil) {
        guard let webView = webView else { return }

        NSLayoutConstraint.deactivate(webViewLayoutConstraints)
        webViewLayoutConstraints.removeAll()

        // bbtask#30189：容器在时网页贴容器（容器按横向坐标），否则贴 view（原逻辑）。
        let host: UIView = rotationContainer ?? view
        for constraint in host.constraints {
            if constraint.firstItem as? UIView == webView || constraint.secondItem as? UIView == webView {
                host.removeConstraint(constraint)
            }
        }

        let isCutTopButtom = browserSettings?.isCutTopButtom ?? false
        webView.translatesAutoresizingMaskIntoConstraints = false

        if rotationContainer != nil {
            var leftInset: CGFloat = 0
            var rightInset: CGFloat = 0
            if #available(iOS 11.0, *), isCutTopButtom {
                let si = view.safeAreaInsets
                if contentRotated {
                    // 竖窗口的 top/bottom 变成容器的左右：+90° 时左=top、右=bottom，-90° 反过来。
                    leftInset = rotationAngle > 0 ? si.top : si.bottom
                    rightInset = rotationAngle > 0 ? si.bottom : si.top
                } else {
                    leftInset = si.left
                    rightInset = si.right
                }
            }
            webViewLayoutConstraints = [
                webView.topAnchor.constraint(equalTo: host.topAnchor),
                webView.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: leftInset),
                webView.bottomAnchor.constraint(equalTo: host.bottomAnchor),
                webView.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -rightInset)
            ]
        } else if #available(iOS 11.0, *), isCutTopButtom {
            let duoInsets = duoCutInsets()
            let safeAreaInsets = duoInsets ?? view.safeAreaInsets
            let isLandscape = duoInsets != nil ? view.bounds.width > view.bounds.height : (isLandscapeOverride ?? isCurrentLandscape())

            if isLandscape {
                if isDuoHostBrowser() {
                    log30189(String(format: "[31049] landscape viewRight=%g size=%gx%g table=%ld", Double(view.safeAreaInsets.right), Double(view.bounds.width), Double(view.bounds.height), duoInsets == nil ? 0 : 1))
                }
                webViewLayoutConstraints = [
                    webView.topAnchor.constraint(equalTo: view.topAnchor),
                    webView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: safeAreaInsets.left),
                    webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                    webView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -safeAreaInsets.right)
                ]
            } else {
                // bbtask#31049：Duo 竖屏顶边外屏 0、内竖 82；浏览器 view 在外屏多报 24，小于 40 按 0 算。
                // S-1226-P18：不取窗口的值。合上时窗口可能晚于页面更新，窗口变了又不会回调这里，网页会停在 82。
                let isDuoHost = browserSettings?.followHostOrientation == true
                let portraitTop: CGFloat = isDuoHost && safeAreaInsets.top < 40 ? 0 : safeAreaInsets.top
                if isDuoHost {
                    log30189(String(format: "[31049] portraitTop=%g viewTop=%g winTop=%g size=%gx%g table=%ld", Double(portraitTop), Double(view.safeAreaInsets.top), Double(view.window?.safeAreaInsets.top ?? -1), Double(view.bounds.width), Double(view.bounds.height), duoInsets == nil ? 0 : 1))
                }
                webViewLayoutConstraints = [
                    webView.topAnchor.constraint(equalTo: view.topAnchor, constant: portraitTop),
                    webView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: safeAreaInsets.left),
                    webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                    webView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -safeAreaInsets.right)
                ]
            }
        } else {
            webViewLayoutConstraints = [
                webView.topAnchor.constraint(equalTo: view.topAnchor),
                webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                webView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
            ]
        }

        NSLayoutConstraint.activate(webViewLayoutConstraints)
        // bbtask#30867：网页约束一改就让开着的自画框重算中心；转容器的排版不走 viewDidLayoutSubviews，靠这里。
        floatBtn?.webContentDidLayout()
    }

    /// S-1226-P21：Duo 裁切页按页面尺寸取边距，不等安全区（开合、转屏时它可能晚到，网页会先按旧边距排一次）。
    /// 数值是三种姿态停稳后的安全区；尺寸对不上或不是 Duo 裁切页返回 nil，仍用安全区。
    /// 小白点的位置表在 FloatButton.m 的 duoCutBallRow，尺寸和边距改一处必须同改另一处。
    private func duoCutInsets() -> UIEdgeInsets? {
        guard isDuoCutBrowser() else { return nil }
        let s = view.bounds.size
        func near(_ w: CGFloat, _ h: CGFloat) -> Bool { return abs(s.width - w) < 1 && abs(s.height - h) < 1 }
        if near(466, 678) || near(951, 669) { return UIEdgeInsets(top: 24, left: 0, bottom: 34, right: 84) }
        if near(669, 951) { return UIEdgeInsets(top: 82, left: 0, bottom: 34, right: 0) }
        return nil
    }

    /// S-1226-P21：页面尺寸一变，在同一轮排版前把网页边距换成新姿态的。
    public override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        guard isDuoCutBrowser(), rotationContainer == nil, view.bounds.size != lastDuoWebLayoutSize else { return }
        lastDuoWebLayoutSize = view.bounds.size
        updateWebViewLayoutConstraints()
    }

    private func isCurrentLandscape() -> Bool {
        if #available(iOS 13.0, *), let interfaceOrientation = view.window?.windowScene?.interfaceOrientation {
            return interfaceOrientation.isLandscape
        }

        return view.bounds.width > view.bounds.height
    }
    
    public override func viewDidLoad() {
        super.viewDidLoad()
        
        webView!.translatesAutoresizingMaskIntoConstraints = false
        progressBar.translatesAutoresizingMaskIntoConstraints = false
        
        
        if #available(iOS 9.0, *) {
            updateWebViewLayoutConstraints()

            let progressHost: UIView = rotationContainer ?? self.view
            progressBar.topAnchor.constraint(equalTo: progressHost.topAnchor, constant: 0.0).isActive = true
            progressBar.leadingAnchor.constraint(equalTo: progressHost.leadingAnchor, constant: 0.0).isActive = true
            progressBar.trailingAnchor.constraint(equalTo: progressHost.trailingAnchor, constant: 0.0).isActive = true
        } else {
            if let webView = webView {
                view.addConstraints([
                    NSLayoutConstraint(item: webView, attribute: .top, relatedBy: .equal, toItem: view, attribute: .top, multiplier: 1, constant: 0),
                    NSLayoutConstraint(item: webView, attribute: .bottom, relatedBy: .equal, toItem: view, attribute: .bottom, multiplier: 1, constant: 0),
                    NSLayoutConstraint(item: webView, attribute: .left, relatedBy: .equal, toItem: view, attribute: .left, multiplier: 1, constant: 0),
                    NSLayoutConstraint(item: webView, attribute: .right, relatedBy: .equal, toItem: view, attribute: .right, multiplier: 1, constant: 0)
                ])
            }
            if let progressBar = progressBar {
                view.addConstraints([
                    NSLayoutConstraint(item: progressBar, attribute: .top, relatedBy: .equal, toItem: view, attribute: .top, multiplier: 1, constant: 0),
                    NSLayoutConstraint(item: progressBar, attribute: .left, relatedBy: .equal, toItem: view, attribute: .left, multiplier: 1, constant: 0),
                    NSLayoutConstraint(item: progressBar, attribute: .right, relatedBy: .equal, toItem: view, attribute: .right, multiplier: 1, constant: 0)
                ])
            }
        }
        
        if windowId != nil {
            if let wId = windowId, let webViewTransport = plugin?.inAppWebViewManager?.windowWebViews[wId] {
                webView?.load(webViewTransport.request)
            }
            channelDelegate?.onBrowserCreated()
            webView?.runWindowBeforeCreatedCallbacks()
        } else {
            if #available(iOS 11.0, *) {
                if let contentBlockers = webView?.settings?.contentBlockers, contentBlockers.count > 0 {
                    do {
                        let jsonData = try JSONSerialization.data(withJSONObject: contentBlockers, options: [])
                        let blockRules = String(data: jsonData, encoding: .utf8)
                        WKContentRuleListStore.default().compileContentRuleList(
                            forIdentifier: "ContentBlockingRules",
                            encodedContentRuleList: blockRules) { (contentRuleList, error) in

                                if let error = error {
                                    print(error.localizedDescription)
                                    return
                                }

                                let configuration = self.webView!.configuration
                                configuration.userContentController.add(contentRuleList!)

                                self.initLoad()
                        }
                        return
                    } catch {
                        print(error.localizedDescription)
                    }
                }
            }
            
            initLoad()
        }
        showCloseButton(closeButtonOptions: closeOption)
        //状态重刷
        setNeedsStatusBarAppearanceUpdate()
    }

    public override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()

        if browserSettings?.isCutTopButtom ?? false {
            updateWebViewLayoutConstraints()
        }
        if rotationContainer != nil {
            layoutRotationContainer(reason: "layout")
        }
    }
    
    public func initLoad() {
        if let initialFile = initialFile {
            do {
                try webView?.loadFile(assetFilePath: initialFile)
            }
            catch let error as NSError {
                dump(error)
            }
        }
        else if let initialData = initialData {
            let baseUrl = URL(string: initialBaseUrl ?? "about:blank")!
            var allowingReadAccessToURL: URL? = nil
            if let allowingReadAccessTo = webView?.settings?.allowingReadAccessTo, baseUrl.scheme == "file" {
                allowingReadAccessToURL = URL(string: allowingReadAccessTo)
                if allowingReadAccessToURL?.scheme != "file" {
                    allowingReadAccessToURL = nil
                }
            }
            webView?.loadData(data: initialData, mimeType: initialMimeType!, encoding: initialEncoding!, baseUrl: baseUrl, allowingReadAccessTo: allowingReadAccessToURL)
        }
        else if let initialUrlRequest = initialUrlRequest {
            var allowingReadAccessToURL: URL? = nil
            if let allowingReadAccessTo = webView?.settings?.allowingReadAccessTo, let url = initialUrlRequest.url, url.scheme == "file" {
                allowingReadAccessToURL = URL(string: allowingReadAccessTo)
                if allowingReadAccessToURL?.scheme != "file" {
                    allowingReadAccessToURL = nil
                }
            }
            webView?.loadUrl(urlRequest: initialUrlRequest, allowingReadAccessTo: allowingReadAccessToURL)
        }
        
        channelDelegate?.onBrowserCreated()
    }
    
    // 设备朝向
    public func setUIInterfaceOrientation(ori: String) {
        faceOrientation = {
            switch ori {
            case "PortraitUp":
                return .portrait
            case "PortraitDown":
                return .portraitUpsideDown
            case "LandscapeLeft", "LandscapeRight":
                return .landscape
            default:
                return .all
            }
        }()
    }
    
    public override func viewDidDisappear(_ animated: Bool) {
        dispose()
        super.viewDidDisappear(animated)
    }
    
    public override func viewWillDisappear (_ animated: Bool) {
        restoreAnimationsAfterFreezeIfNeeded()
        super.viewWillDisappear(animated)
    }
    
    public func prepareNavigationControllerBeforeViewWillAppear() {
        if let browserOptions = browserSettings {
            navigationController?.modalPresentationStyle = UIModalPresentationStyle(rawValue: browserOptions.presentationStyle)!
            navigationController?.modalTransitionStyle = UIModalTransitionStyle(rawValue: browserOptions.transitionStyle)!
        }
    }
    
    public override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        holdFrozenSnapshotDuringTransition(to: size, with: coordinator)
        // bbtask#30867：过渡结束后让开着的系统退出框按此刻样式重判（Duo 外屏开框→展开内横）。
        coordinator.animate(alongsideTransition: nil) { [weak self] _ in
            self?.floatBtn?.confirmSizeTransitionDidEnd()
        }
        if rotationContainer != nil {
            coordinator.animate(alongsideTransition: nil) { [weak self] _ in
                self?.layoutRotationContainer(reason: "transition")
            }
        }
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // bbtask#30189：转容器重算放在下面「按尺寸摆小白点」的提前返回之前，否则没开 relayoutCloseButtonOnResize 时进不来。
        if rotationContainer != nil {
            layoutRotationContainer(reason: "layout")
        }
        // bbtask#30867：侧带改约束只重排网页，这里让开着的自画框重算中心；须在下面尺寸没变就返回之前。
        floatBtn?.webContentDidLayout()
        // 开合折叠屏时页面尺寸变了但方向没变，小白点还停在旧尺寸算出的位置（内屏右上角
        // 合上后落在外屏右边界外），按新尺寸重新摆一次。
        guard browserSettings?.relayoutCloseButtonOnResize == true else { return }
        let size = view.bounds.size
        guard size != lastFloatButtonLayoutSize else { return }
        let resized = lastFloatButtonLayoutSize != .zero
        lastFloatButtonLayoutSize = size
        if resized, view.window != nil, !isHidden {
            floatBtn?.restoreVisibility()
        }
    }

    public func prepareWebView() {
        webView?.settings = webViewSettings
        webView?.prepare()
              
        searchBar = UISearchBar()
        searchBar.keyboardType = .URL
        searchBar.sizeToFit()
        searchBar.delegate = self
        navigationItem.titleView = searchBar
        
        let spacer = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        reloadButton = UIBarButtonItem(barButtonSystemItem: .refresh, target: self, action: #selector(reload))
        shareButton = UIBarButtonItem(barButtonSystemItem: .action, target: self, action: #selector(share))
        forwardButton = UIBarButtonItem(title: "\u{203A}", style: .plain, target: self, action: #selector(goForward))
        forwardButton.isEnabled = false
        backButton = UIBarButtonItem(title: "\u{2039}", style: .plain, target: self, action: #selector(goBack))
        backButton.isEnabled = false
        
        toolbarItems = [backButton, spacer, forwardButton, spacer, shareButton, spacer, reloadButton]
        
        for state: UIControl.State in [.normal, .disabled, .highlighted, .selected] {
            forwardButton.setTitleTextAttributes([
                NSAttributedString.Key.font: UIFont.systemFont(ofSize: 50.0),
                NSAttributedString.Key.baselineOffset: 2.5
            ], for: state)
            backButton.setTitleTextAttributes([
                NSAttributedString.Key.font: UIFont.systemFont(ofSize: 50.0),
                NSAttributedString.Key.baselineOffset: 2.5
            ], for: state)
        }
        
        if let browserSettings = browserSettings {
            if !browserSettings.hideToolbarTop {
                navigationController?.navigationBar.isHidden = false
                if browserSettings.hideUrlBar {
                    searchBar.isHidden = true
                }
                if let bgColor = browserSettings.toolbarTopBackgroundColor, !bgColor.isEmpty {
                    navigationController?.navigationBar.backgroundColor = UIColor(hexString: bgColor)
                }
                if let barTintColor = browserSettings.toolbarTopBarTintColor, !barTintColor.isEmpty {
                    navigationController?.navigationBar.barTintColor = UIColor(hexString: barTintColor)
                }
                if let tintColor = browserSettings.toolbarTopTintColor, !tintColor.isEmpty {
                    navigationController?.navigationBar.tintColor = UIColor(hexString: tintColor)
                }
                navigationController?.navigationBar.isTranslucent = browserSettings.toolbarTopTranslucent
            }
            else {
                navigationController?.navigationBar.isHidden = true
            }
            
            if !browserSettings.hideToolbarBottom {
                navigationController?.isToolbarHidden = false
                if let bgColor = browserSettings.toolbarBottomBackgroundColor, !bgColor.isEmpty {
                    navigationController?.toolbar.barTintColor = UIColor(hexString: bgColor)
                }
                if let tintColor = browserSettings.toolbarBottomTintColor, !tintColor.isEmpty {
                    navigationController?.toolbar.tintColor = UIColor(hexString: tintColor)
                }
                navigationController?.toolbar.isTranslucent = false
            }
            else {
                navigationController?.isToolbarHidden = true
            }
            
            if let closeButtonCaption = browserSettings.closeButtonCaption, !closeButtonCaption.isEmpty {
                closeButton = UIBarButtonItem(title: closeButtonCaption, style: .plain, target: self, action: #selector(close))
            } else {
                setDefaultCloseButton()
            }
            
            if let closeButtonColor = browserSettings.closeButtonColor, !closeButtonColor.isEmpty {
                closeButton.tintColor = UIColor(hexString: closeButtonColor)
            }
            
            if browserSettings.hideProgressBar {
                progressBar.isHidden = true
            }
            
            navigationItem.rightBarButtonItems = []
            
            if !browserSettings.hideCloseButton {
                navigationItem.rightBarButtonItems = [closeButton]
            }
            
            if #available(iOS 14.0, *), !menuItems.isEmpty {
                var uiActions: [UIAction] = []
                menuItems = menuItems.sorted(by: {$0.order ?? 0 < $1.order ?? 0})
                for menuItem in menuItems {
                    let uiAction = UIAction(title: menuItem.title, image: menuItem.icon, handler: {_ in
                        self.channelDelegate?.onMenuItemClicked(menuItem: menuItem)
                    })
                    if !menuItem.showAsAction {
                        uiActions.append(uiAction)
                    } else {
                        let buttonItem = UIBarButtonItem(primaryAction: uiAction)
                        buttonItem.tintColor = menuItem.iconColor
                        navigationItem.rightBarButtonItems?.append(buttonItem)
                    }
                }
                if !uiActions.isEmpty {
                    menu = UIMenu(title: "", options: .displayInline, children: uiActions)
                    menuButton = UIBarButtonItem(image: UIImage(systemName: "ellipsis.circle"), menu: menu)
                    if let menuButtonColor = browserSettings.menuButtonColor, !menuButtonColor.isEmpty {
                        menuButton?.tintColor = UIColor(hexString: menuButtonColor)
                    }
                    let index = browserSettings.hideCloseButton ? 0 : 1
                    navigationItem.rightBarButtonItems?.insert(menuButton!, at: index)
                }
            }
        }
        navigationItem.rightBarButtonItem = closeButton
        //在这里设置根本来不及了
        if browserSettings?.faceOrientation != "" {
            setUIInterfaceOrientation(ori: browserSettings!.faceOrientation)
        }
    }
    
    func setDefaultCloseButton() {
        if closeButton != nil {
            closeButton.target = nil
            closeButton.action = nil
        }
        var barButtonSystemItem = UIBarButtonItem.SystemItem.cancel
        if #available(iOS 13.0, *) {
            barButtonSystemItem = UIBarButtonItem.SystemItem.close
        }
        closeButton = UIBarButtonItem(barButtonSystemItem: barButtonSystemItem, target: self, action: #selector(close))
    }
    
    @objc public func updateOrientation(){
       faceOrientation = UIInterfaceOrientationMask.portrait
       print("===========()",faceOrientation)
       if #available(iOS 16.0, *) {
           self.setNeedsUpdateOfSupportedInterfaceOrientations()
           // 根据需要更新接口方向
       }
       if let navController = navigationController as? InAppBrowserNavigationController {
           navController.tempOrienta = UIInterfaceOrientationMask.portrait
           if #available(iOS 16.0, *) {
               navController.setNeedsUpdateOfSupportedInterfaceOrientations()
           }
       }
    }
    
#if swift(>=4.2)
    @available(iOS 11.0, *)
    override public var prefersHomeIndicatorAutoHidden: Bool {
        return false
    }

    override public var preferredScreenEdgesDeferringSystemGestures: UIRectEdge {
        // 所有的角落都不要激活下横线
        return UIRectEdge(rawValue: 15)
    }

    override public var prefersStatusBarHidden: Bool {
       return true
    }
    

    override public var shouldAutorotate: Bool{
        return false
    }
    
    
    
    override public var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return faceOrientation
    }

    #else
    @available(iOS 11.0, *)
    override func prefersHomeIndicatorAutoHidden() -> Bool {
        return true
    }
    override func preferredScreenEdgesDeferringSystemGestures() -> UIRectEdge {
        return UIRectEdge(rawValue: 15)
    }
    
    override func prefersStatusBarHidden() -> Bool {
       return true
    }
    override func preferredStatusBarStyle() -> UIStatusBarStyle {
        return UIStatusBarStyle.LightContent
    }
    
    override func shouldAutorotate() -> Bool {
        return true
    }
    
    override func supportedInterfaceOrientations() -> UIInterfaceOrientationMask {
        return orientation
    }

    #endif
    
    public func didChangeTitle(title: String?) {
        guard let _ = title else {
            return
        }
    }
    
    public func didStartNavigation(url: URL?) {
        forwardButton.isEnabled = webView?.canGoForward ?? false
        backButton.isEnabled = webView?.canGoBack ?? false
        progressBar.setProgress(0.0, animated: false)
        guard let url = url else {
            return
        }
        searchBar.text = url.absoluteString
    }
    
    public func didUpdateVisitedHistory(url: URL?) {
        forwardButton.isEnabled = webView?.canGoForward ?? false
        backButton.isEnabled = webView?.canGoBack ?? false
        guard let url = url else {
            return
        }
        searchBar.text = url.absoluteString
    }
    
    public func didFinishNavigation(url: URL?) {
        forwardButton.isEnabled = webView?.canGoForward ?? false
        backButton.isEnabled = webView?.canGoBack ?? false
        progressBar.setProgress(0.0, animated: false)
        guard let url = url else {
            return
        }
        searchBar.text = url.absoluteString
    }
    
    public func didFailNavigation(url: URL?, error: Error) {
        forwardButton.isEnabled = webView?.canGoForward ?? false
        backButton.isEnabled = webView?.canGoBack ?? false
        progressBar.setProgress(0.0, animated: false)
    }
    
    public func didChangeProgress(progress: Double) {
        progressBar.setProgress(Float(progress), animated: true)
    }
    
    public func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        guard let text = searchBar.text,
              let urlEncoded = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: urlEncoded) else {
            return
        }
        let request = URLRequest(url: url)
        webView?.load(request)
    }
    
    public func show(completion: (() -> Void)? = nil) {
        if let navController = navigationController as? InAppBrowserNavigationController, let window = navController.tmpWindow {
            isHidden = false
            window.alpha = 0.0
            window.isHidden = false
            window.makeKeyAndVisible()
            // 隐藏期间开合过折叠屏时尺寸已变，viewDidLayoutSubviews 那次因隐藏没摆，显示时补一次。
            if browserSettings?.relayoutCloseButtonOnResize == true {
                floatBtn?.restoreVisibility()
            }
            UIView.animate(withDuration: 0.2) {
                window.alpha = 1.0
                completion?()
            }
        }
    }

    public func hide(completion: (() -> Void)? = nil) {
        if let navController = navigationController as? InAppBrowserNavigationController, let window = navController.tmpWindow {
            isHidden = true
            window.alpha = 1.0
            UIView.animate(withDuration: 0.2) {
                window.alpha = 0.0
            } completion: { (finished) in
                if finished {
                    window.isHidden = true
                    if #available(iOS 13.0, *) {
                        if let keyWindow = UIApplication.shared.connectedScenes
                            .compactMap({ $0 as? UIWindowScene })
                            .flatMap({ $0.windows })
                            .first(where: { $0.isKeyWindow && $0 !== window }) {
                            keyWindow.makeKeyAndVisible()
                        } else {
                            UIApplication.shared.delegate?.window??.makeKeyAndVisible()
                        }
                    } else {
                        UIApplication.shared.delegate?.window??.makeKeyAndVisible()
                    }
                    completion?()
                }
            }
        }
    }
    var closeOption: [String: String] = [:]

    public func showCloseButton(closeButtonOptions: [String: String]) {
        closeOption = closeButtonOptions
        guard !closeButtonOptions.isEmpty else { return }

        floatBtn = floatBtn ?? FloatButton(controller: self)
        floatBtn?.createClose(closeButtonOptions as [AnyHashable: Any])
    }

    /// 更新关闭按钮位置（根据屏幕方向）
    public func updateCloseButtonPosition(isLandscape: Bool) {
        floatBtn?.updatePosition(isLandscape)
    }

    /// 更新 WebView 布局和小球位置（根据屏幕方向变化）
    public func updateWebViewLayout(isLandscape: Bool) {
        let isCutTopButtom = browserSettings?.isCutTopButtom ?? false

        if isCutTopButtom {
            updateWebViewLayoutConstraints(isLandscapeOverride: isLandscape)
            view.setNeedsLayout()
            view.layoutIfNeeded()
        }

        // 更新小球位置
        floatBtn?.updatePosition(isLandscape)

        NSLog("[InAppBrowser] updateWebViewLayout: %@, isCut: %@", isLandscape ? "横屏" : "竖屏", isCutTopButtom ? "是" : "否")
    }

    @objc public func reload() {
        webView?.reload()
        didUpdateVisitedHistory(url: webView?.url)
    }
    
    @objc public func share() {
        let vc = UIActivityViewController(activityItems: [webView?.url?.absoluteString ?? ""], applicationActivities: [])
        present(vc, animated: true, completion: nil)
    }
    
    public func close(completion: (() -> Void)? = nil) {
        guard let navController = navigationController else {
            // navigationController 已经为 nil，直接调用 completion
            completion?()
            return
        }

        if navController.presentingViewController != nil {
            navController.presentingViewController?.dismiss(animated: false, completion: {() -> Void in
                completion?()
            })
        }
        else {
            navController.parent?.dismiss(animated: true, completion: {() -> Void in
                completion?()
            })
        }
    }

    // @objc public func close() {
    //     guard let navController = navigationController else {
    //         // navigationController 已经为 nil，无需处理
    //         return
    //     }

    //     if navController.presentingViewController != nil {
    //         navController.presentingViewController?.dismiss(animated: false, completion: nil)
    //     }
    //     else {
    //         navController.parent?.dismiss(animated: true, completion: nil)
    //     }     
    // }
    @objc public func close() {
        // 取得導覽控制器與它持有的臨時視窗
        guard let navController = navigationController as? InAppBrowserNavigationController else {
            self.dismiss(animated: true, completion: nil)
            return
        }

        // 執行 Dismiss 關閉視圖控制器
        // 使用 presentingViewController?.dismiss 是最穩定的做法
        let presenter = navController.presentingViewController ?? navController.parent
        
        presenter?.dismiss(animated: true) { [weak navController] in
            // 當動畫完成後，徹底清理 tmpWindow
            if let window = navController?.tmpWindow {
                // 隱藏視窗並解除根控制器
                window.isHidden = true
                window.rootViewController = nil
                
                // 強制將控制權還給原本的主視窗 (Flutter 視窗)
                if #available(iOS 13.0, *) {
                    UIApplication.shared.connectedScenes
                        .compactMap { $0 as? UIWindowScene }
                        .flatMap { $0.windows }
                        .first { !$0.isHidden && $0 != window }?
                        .makeKeyAndVisible()
                } else {
                    UIApplication.shared.delegate?.window??.makeKeyAndVisible()
                }
                
                // 斷開引用，釋放記憶體
                navController?.tmpWindow = nil
                print("🚀 DEBUG: tmpWindow has been destroyed and KeyWindow restored.")
            }
        }
    }
 
    @objc public func goBack() {
        if let webView = webView, webView.canGoBack {
            webView.goBack()
        }
    }
    
    @objc public func goForward() {
        if let webView = webView, webView.canGoForward {
            webView.goForward()
        }
    }
    
    @objc public func goBackOrForward(steps: Int) {
        webView?.goBackOrForward(steps: steps)
    }

    public func setSettings(newSettings: InAppBrowserSettings, newSettingsMap: [String: Any]) {
        let newInAppWebViewSettings = InAppWebViewSettings()
        let _ = newInAppWebViewSettings.parse(settings: newSettingsMap)
        webView?.setSettings(newSettings: newInAppWebViewSettings, newSettingsMap: newSettingsMap)
        
        if newSettingsMap["hidden"] != nil, browserSettings?.hidden != newSettings.hidden {
            if newSettings.hidden {
                hide()
            }
            else {
                show()
            }
        }

        if newSettingsMap["hideUrlBar"] != nil, browserSettings?.hideUrlBar != newSettings.hideUrlBar {
            searchBar.isHidden = newSettings.hideUrlBar
        }

        if newSettingsMap["hideToolbarTop"] != nil, browserSettings?.hideToolbarTop != newSettings.hideToolbarTop {
            navigationController?.navigationBar.isHidden = newSettings.hideToolbarTop
        }

        if newSettingsMap["toolbarTopBackgroundColor"] != nil, browserSettings?.toolbarTopBackgroundColor != newSettings.toolbarTopBackgroundColor {
            if let bgColor = newSettings.toolbarTopBackgroundColor, !bgColor.isEmpty {
                navigationController?.navigationBar.backgroundColor = UIColor(hexString: bgColor)
            } else {
                navigationController?.navigationBar.backgroundColor = nil
            }
        }
        
        if newSettingsMap["toolbarTopBarTintColor"] != nil, browserSettings?.toolbarTopBarTintColor != newSettings.toolbarTopBarTintColor {
            if let barTintColor = newSettings.toolbarTopBarTintColor, !barTintColor.isEmpty {
                navigationController?.navigationBar.barTintColor = UIColor(hexString: barTintColor)
            } else {
                navigationController?.navigationBar.barTintColor = nil
            }
        }
        
        if newSettingsMap["toolbarTopTintColor"] != nil, browserSettings?.toolbarTopTintColor != newSettings.toolbarTopTintColor {
            if let tintColor = newSettings.toolbarTopTintColor, !tintColor.isEmpty {
                navigationController?.navigationBar.tintColor = UIColor(hexString: tintColor)
            } else {
                navigationController?.navigationBar.tintColor = nil
            }
        }

        if newSettingsMap["hideToolbarBottom"] != nil, browserSettings?.hideToolbarBottom != newSettings.hideToolbarBottom {
            navigationController?.isToolbarHidden = !newSettings.hideToolbarBottom
        }

        if newSettingsMap["toolbarBottomBackgroundColor"] != nil, browserSettings?.toolbarBottomBackgroundColor != newSettings.toolbarBottomBackgroundColor {
            if let bgColor = newSettings.toolbarBottomBackgroundColor, !bgColor.isEmpty {
                navigationController?.toolbar.barTintColor = UIColor(hexString: bgColor)
            } else {
                navigationController?.toolbar.barTintColor = nil
            }
        }
        
        if newSettingsMap["toolbarBottomTintColor"] != nil, browserSettings?.toolbarBottomTintColor != newSettings.toolbarBottomTintColor {
            if let tintColor = newSettings.toolbarBottomTintColor, !tintColor.isEmpty {
                navigationController?.toolbar.tintColor = UIColor(hexString: tintColor)
            } else {
                navigationController?.toolbar.tintColor = nil
            }
        }

        if newSettingsMap["toolbarTopTranslucent"] != nil, browserSettings?.toolbarTopTranslucent != newSettings.toolbarTopTranslucent {
            navigationController?.navigationBar.isTranslucent = newSettings.toolbarTopTranslucent
        }
        
        if newSettingsMap["toolbarBottomTranslucent"] != nil, browserSettings?.toolbarBottomTranslucent != newSettings.toolbarBottomTranslucent {
            navigationController?.toolbar.isTranslucent = newSettings.toolbarBottomTranslucent
        }

        if newSettingsMap["closeButtonCaption"] != nil, browserSettings?.closeButtonCaption != newSettings.closeButtonCaption {
            if let closeButtonCaption = newSettings.closeButtonCaption, !closeButtonCaption.isEmpty {
                if let oldTitle = closeButton.title, !oldTitle.isEmpty {
                    closeButton.title = closeButtonCaption
                } else {
                    closeButton.target = nil
                    closeButton.action = nil
                    closeButton = UIBarButtonItem(title: closeButtonCaption, style: .plain, target: self, action: #selector(close))
                }
            } else {
                setDefaultCloseButton()
            }
        }

        if newSettingsMap["closeButtonColor"] != nil, browserSettings?.closeButtonColor != newSettings.closeButtonColor {
            if let tintColor = newSettings.closeButtonColor, !tintColor.isEmpty {
                closeButton.tintColor = UIColor(hexString: tintColor)
            } else {
                closeButton.tintColor = nil
            }
        }
        
        if newSettingsMap["hideCloseButton"] != nil, browserSettings?.hideCloseButton != newSettings.hideCloseButton {
            if !newSettings.hideCloseButton {
                navigationItem.rightBarButtonItems = [closeButton]
            } else {
                navigationItem.rightBarButtonItems = []
            }
        }
        
        if newSettingsMap["presentationStyle"] != nil, browserSettings?.presentationStyle != newSettings.presentationStyle {
            navigationController?.modalPresentationStyle = UIModalPresentationStyle(rawValue: newSettings.presentationStyle)!
        }
        
        if newSettingsMap["transitionStyle"] != nil, browserSettings?.transitionStyle != newSettings.transitionStyle {
            navigationController?.modalTransitionStyle = UIModalTransitionStyle(rawValue: newSettings.transitionStyle)!
        }
        
        if newSettingsMap["hideProgressBar"] != nil, browserSettings?.hideProgressBar != newSettings.hideProgressBar {
            progressBar.isHidden = newSettings.hideProgressBar
        }
        
        if newSettingsMap["menuButtonColor"] != nil, browserSettings?.menuButtonColor != newSettings.menuButtonColor {
            if let tintColor = newSettings.menuButtonColor, !tintColor.isEmpty {
                menuButton?.tintColor = UIColor(hexString: tintColor)
            } else {
                menuButton?.tintColor = nil
            }
        }
        
        browserSettings = newSettings
        webViewSettings = newInAppWebViewSettings
    }
    
    public func getSettings() -> [String: Any?]? {
        let webViewSettingsMap = webView?.getSettings()
        if (self.browserSettings == nil || webViewSettingsMap == nil) {
            return nil
        }
        var settingsMap = self.browserSettings!.getRealSettings(obj: self)
        settingsMap.merge(webViewSettingsMap!, uniquingKeysWith: { (current, _) in current })
        return settingsMap
    }
    
    public func dispose() {
        stopRotationTracking()
        channelDelegate?.onExit()
        channelDelegate?.dispose()
        channelDelegate = nil
        webView?.dispose()
        webView?.removeFromSuperview()
        webView = nil
        rotationContainer = nil
        view = nil
        if previousStatusBarStyle != -1, let statusBarStyle = UIStatusBarStyle(rawValue: previousStatusBarStyle) {
            UIApplication.shared.statusBarStyle = statusBarStyle
        }
        transitioningDelegate = nil
        searchBar?.delegate = nil
        closeButton?.target = nil
        forwardButton?.target = nil
        backButton?.target = nil
        reloadButton?.target = nil
        shareButton?.target = nil
        menuButton?.target = nil
        plugin = nil
    }
    
    deinit {
        debugPrint("InAppBrowserWebViewController - dealloc")
        dispose()
    }
}

// MARK: - bbtask#28676 先转后收：运行时改方向掩码 + 悬浮按钮关闭交给宿主
extension InAppBrowserWebViewController {
    /// 冻结开启时，转屏期间把截图反向旋转，抵消界面旋转（不写死角度，左横右横都由 targetTransform 决定）。
    /// 转屏动画已关（见 setFaceOrientationAtRuntime），这里的反向变换与界面旋转在同一帧生效，
    /// 不会出现旋转中途被转动的父视图裁成多边形的帧。
    func holdFrozenSnapshotDuringTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        guard let holder = freezeSnapshotView else { return }
        NSLog("[28676] 游戏窗口转屏开始 size=\(NSCoder.string(for: size)) freeze=true animated=\(UIView.areAnimationsEnabled)")
        let inverse = coordinator.targetTransform.inverted()
        coordinator.animate(alongsideTransition: { _ in
            holder.transform = holder.transform.concatenating(inverse)
            holder.center = CGPoint(x: size.width / 2, y: size.height / 2)
        }, completion: { [weak self] _ in
            self?.restoreAnimationsAfterFreezeIfNeeded()
        })
    }

    func restoreAnimationsAfterFreezeIfNeeded() {
        guard freezeDisabledAnimations else { return }
        freezeDisabledAnimations = false
        UIView.setAnimationsEnabled(true)
        NSLog("[28676] 冻结转屏结束，恢复 UIKit 动画")
    }

    /// 只查询接管开关（FloatButton 据此决定确认后是否还固定等 0.1s）。
    @objc public func isFloatCloseDeferredToHost() -> Bool {
        return deferFloatCloseToHost
    }

    /// 悬浮按钮确认关闭时由 FloatButton 询问；开启接管时通知宿主并返回 true（宿主负责最终 close）。
    @objc public func handleFloatCloseByHost() -> Bool {
        guard deferFloatCloseToHost, let channelDelegate = channelDelegate else {
            return false
        }
        NSLog("[28676] FloatButton 关闭交给宿主")
        channelDelegate.onFloatCloseRequested()
        return true
    }

    /// 运行时改游戏控制器与导航控制器的方向掩码（ori 取值同 faceOrientation 设置），并请求系统按新掩码转屏。
    public func setFaceOrientationAtRuntime(ori: String, freeze: Bool = false) {
        // 冻结：截下游戏页当前画面放进游戏页自己的视图（下面垫黑底，截成空白时最坏等于原来的黑），
        // 转屏时在 viewWillTransition 里反向旋转保持物理朝向不动；随游戏窗口一起移除。
        // 确认弹窗由 FloatButton 另行 present，不在本视图层级里，不会被截进来。
        if freeze, freezeSnapshotView == nil {
            if let snap = view.snapshotView(afterScreenUpdates: false) {
                let holder = UIView(frame: view.bounds)
                holder.backgroundColor = .black
                holder.isUserInteractionEnabled = false
                snap.frame = holder.bounds
                holder.addSubview(snap)
                view.addSubview(holder)
                freezeSnapshotView = holder
                // 转屏动画期间父视图跟着转、会把截图裁成多边形；关掉动画让转屏瞬时完成。
                if UIView.areAnimationsEnabled {
                    UIView.setAnimationsEnabled(false)
                    freezeDisabledAnimations = true
                }
                NSLog("[28676] 冻结游戏页最后一帧 size=\(NSCoder.string(for: view.bounds.size))")
            } else {
                // 截不到就照常先转后收（会有短黑），不再加其他兜底。
                NSLog("[28676] 冻结游戏页失败（snapshotView 为空）")
            }
        }
        setUIInterfaceOrientation(ori: ori)
        let mask = faceOrientation
        if let navController = navigationController as? InAppBrowserNavigationController {
            navController.tempOrienta = mask
        }
        if #available(iOS 16.0, *) {
            setNeedsUpdateOfSupportedInterfaceOrientations()
            navigationController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            if let scene = view.window?.windowScene {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { error in
                    NSLog("[28676] 游戏窗口转屏请求失败: \(error.localizedDescription)")
                }
            }
        }
        NSLog("[28676] 游戏窗口方向掩码改为 \(ori) mask=\(mask.rawValue)")
    }
}

// MARK: - bbtask#30189 横屏=1/强制=0：竖窗口里网页+小白点+自画框同转一个 ±90° 容器
extension InAppBrowserWebViewController {
    /// 日志出口：NSLog + 运行时找 SLKQaLog 的 +append:（进 QA 日志）。
    func log30189(_ line: String) {
        NSLog("%@", line)
        if let cls = NSClassFromString("SLKQaLog") as AnyObject? {
            let sel = NSSelectorFromString("append:")
            if cls.responds(to: sel) {
                _ = cls.perform(sel, with: line)
            }
        }
    }

    /// 只在 loadView 里设置 rotateContentToLandscape 为 true 时调用：建容器、挂方向通知、挂加载完成回读。
    func setupRotationContainer(webView: InAppWebView, isCutTopButtom: Bool) {
        let container = UIView()
        container.backgroundColor = .clear
        view.addSubview(container)
        rotationContainer = container
        container.addSubview(webView)
        webView.translatesAutoresizingMaskIntoConstraints = false
        container.insertSubview(progressBar, aboveSubview: webView)
        if isCutTopButtom {
            view.backgroundColor = .black
        }

        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        isTrackingDeviceOrientation = true
        NotificationCenter.default.addObserver(self, selector: #selector(rotationDeviceOrientationChanged),
                                               name: UIDevice.orientationDidChangeNotification, object: nil)
        _ = refreshRotationAngleFromDevice()

        webLoadingObservation = webView.observe(\.isLoading, options: [.new]) { [weak self] _, change in
            if change.newValue == false {
                self?.scheduleWebViewportReadback(reason: "loaded", delay: 0.1)
            }
        }

        updateWebViewLayoutConstraints()
        layoutRotationContainer(reason: "load")
    }

    func stopRotationTracking() {
        webLoadingObservation?.invalidate()
        webLoadingObservation = nil
        if isTrackingDeviceOrientation {
            isTrackingDeviceOrientation = false
            NotificationCenter.default.removeObserver(self, name: UIDevice.orientationDidChangeNotification, object: nil)
            UIDevice.current.endGeneratingDeviceOrientationNotifications()
        }
    }

    /// 读设备方向：Home 在右（LandscapeLeft）→ +π/2，Home 在左（LandscapeRight）→ -π/2，其它保持上次。返回角度是否变了。
    func refreshRotationAngleFromDevice() -> Bool {
        var newAngle = rotationAngle
        switch UIDevice.current.orientation {
        case .landscapeLeft: newAngle = .pi / 2
        case .landscapeRight: newAngle = -.pi / 2
        default: break
        }
        if newAngle != rotationAngle {
            rotationAngle = newAngle
            return true
        }
        return false
    }

    @objc func rotationDeviceOrientationChanged() {
        guard rotationContainer != nil else { return }
        if refreshRotationAngleFromDevice() {
            layoutRotationContainer(reason: "device")
        }
    }

    /// 摆容器：窗口竖=转（bounds=长边×短边，transform=±90°），窗口本就横=不转（angle 0）。
    /// 左右翻只改 transform，bounds 不变（网页不重排）。变化才改、才打日志。
    func layoutRotationContainer(reason: String) {
        guard let container = rotationContainer else { return }
        let vb = view.bounds
        let rotated = !isCurrentLandscape()
        let wasRotated = contentRotated
        contentRotated = rotated
        var changed = (wasRotated != rotated)
        if vb.width > 0, vb.height > 0 {
            let long = max(vb.width, vb.height)
            let short = min(vb.width, vb.height)
            let newBounds = rotated ? CGRect(x: 0, y: 0, width: long, height: short)
                                    : CGRect(origin: .zero, size: vb.size)
            let newCenter = CGPoint(x: vb.midX, y: vb.midY)
            let newTransform = CGAffineTransform(rotationAngle: rotated ? rotationAngle : 0)
            if container.bounds != newBounds { container.bounds = newBounds; changed = true }
            if container.center != newCenter { container.center = newCenter }
            if container.transform != newTransform { container.transform = newTransform; changed = true }
            if changed {
                if browserSettings?.isCutTopButtom ?? false { updateWebViewLayoutConstraints() }
                container.setNeedsLayout()
                container.layoutIfNeeded()
            }
        }
        let sizeChanged = (vb.size != lastRotationLayoutSize)
        lastRotationLayoutSize = vb.size
        let logged = logRotationState(reason: reason)
        if logged || (changed && sizeChanged) {
            scheduleWebViewportReadback(reason: reason, delay: 0.35)
        }
        if (changed || logged), !isHidden {
            // 容器尺寸/转向变了，小白点按容器坐标重摆。
            floatBtn?.restoreVisibility()
        }
    }

    func deviceOrientationName() -> String {
        switch UIDevice.current.orientation {
        case .unknown: return "unknown"
        case .portrait: return "portrait"
        case .portraitUpsideDown: return "portraitUpsideDown"
        case .landscapeLeft: return "landscapeLeft"
        case .landscapeRight: return "landscapeRight"
        case .faceUp: return "faceUp"
        case .faceDown: return "faceDown"
        @unknown default: return "other"
        }
    }

    func sizeText(_ s: CGSize) -> String {
        return "\(Int(s.width.rounded()))x\(Int(s.height.rounded()))"
    }

    /// 「[30189] content rotate …」，变化才打；返回是否打了。
    @discardableResult
    func logRotationState(reason: String) -> Bool {
        guard let container = rotationContainer else { return false }
        let angleDeg = contentRotated ? Int((rotationAngle * 180 / .pi).rounded()) : 0
        var safe = UIEdgeInsets.zero
        if #available(iOS 11.0, *) { safe = view.safeAreaInsets }
        let webSize = webView?.frame.size ?? .zero
        let cut = (browserSettings?.isCutTopButtom ?? false) ? 1 : 0
        let key = "on=\(contentRotated ? 1 : 0) angle=\(angleDeg) dev=\(deviceOrientationName()) view=\(sizeText(view.bounds.size)) box=\(sizeText(container.bounds.size)) web=\(sizeText(webSize)) safe=\(Int(safe.top)),\(Int(safe.left)),\(Int(safe.bottom)),\(Int(safe.right)) cut=\(cut)"
        if key == lastRotationLogKey { return false }
        lastRotationLogKey = key
        log30189("[30189] content rotate \(key) reason=\(reason)")
        return true
    }

    /// N4：回读网页自己看到的视口，打「[30189] web viewport …」。
    func scheduleWebViewportReadback(reason: String, delay: TimeInterval) {
        guard rotationContainer != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            self?.readbackWebViewport(reason: reason)
        }
    }

    func readbackWebViewport(reason: String) {
        guard rotationContainer != nil, let webView = webView else { return }
        let js = "(function(){var d=document.createElement('div');d.style.cssText='position:fixed;visibility:hidden;padding-left:env(safe-area-inset-left);padding-right:env(safe-area-inset-right)';(document.body||document.documentElement).appendChild(d);var cs=getComputedStyle(d);var l=cs.paddingLeft,r=cs.paddingRight;d.remove();return JSON.stringify({iw:innerWidth,ih:innerHeight,sw:screen.width,sh:screen.height,wo:(typeof window.orientation==='undefined'?null:window.orientation),mq:matchMedia('(orientation: landscape)').matches,sal:l,sar:r});})()"
        webView.evaluateJavaScript(js) { [weak self] result, error in
            guard let self = self else { return }
            if let text = result as? String,
               let data = text.data(using: .utf8),
               let m = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                self.log30189("[30189] web viewport iw=\(m["iw"] ?? "?") ih=\(m["ih"] ?? "?") sw=\(m["sw"] ?? "?") sh=\(m["sh"] ?? "?") wo=\(m["wo"] ?? "nil") mqL=\(m["mq"] ?? "?") sal=\(m["sal"] ?? "?") sar=\(m["sar"] ?? "?") reason=\(reason)")
            } else {
                self.log30189("[30189] web viewport readback failed reason=\(reason) err=\(error?.localizedDescription ?? "nil")")
            }
        }
    }

    /// FloatButton 询问：网页现在是否被转成横着（容器存在且窗口竖）。
    @objc public func isContentRotatedToLandscape() -> Bool {
        return rotationContainer != nil && contentRotated
    }

    /// FloatButton 摆小白点/自画框的父视图：容器在时返回容器，否则返回 view（原行为）。
    /// 取不到（页面还没加载或已清理）返回 nil，调用方不摆；不能用 view，清理后取 view 会重建页面。
    @objc public func floatButtonContainerView() -> UIView? {
        return rotationContainer ?? viewIfLoaded
    }

    /// bbtask#30867：网页视图，Duo 展开横握时退出确认框按它的实际 frame 居中。注意 webView 不是 @objc，不能用 valueForKey 取。
    @objc public func floatButtonWebContentView() -> UIView? {
        return webView
    }

    /// bbtask#31211：followHostOrientation 由 GameBrowser 取 isDuo，内外屏都为 true。
    @objc public func isDuoHostBrowser() -> Bool {
        return browserSettings?.followHostOrientation == true
    }

    /// S-1226-P21：iPhone Duo 上的裁切页（三方游戏）；东方彩票大厅不裁切，为 false。
    @objc public func isDuoCutBrowser() -> Bool {
        return isDuoHostBrowser() && browserSettings?.isCutTopButtom == true
    }

    /// 容器坐标下的安全区：+90° 时 左=竖窗口顶、右=底、上=右、下=左；-90° 时 左=底、右=顶、上=左、下=右；不转时原样。
    @objc public func floatButtonContainerSafeInsets() -> UIEdgeInsets {
        guard rotationContainer != nil, let v = viewIfLoaded else { return .zero }
        let si = v.safeAreaInsets
        guard contentRotated else { return si }
        if rotationAngle > 0 {
            return UIEdgeInsets(top: si.right, left: si.top, bottom: si.left, right: si.bottom)
        }
        return UIEdgeInsets(top: si.left, left: si.bottom, bottom: si.right, right: si.top)
    }
}

// FloatButton 的宿主协议 conformance。close() 和 updateOrientation()
// 都已经是 @objc public func，extension 仅需声明协议满足即可。
// 解耦 OC → Swift 反向桥接，让 SPM target 可拆分（FloatButton 在 OC target，
// InAppBrowserWebViewController 在 Swift target）。
extension InAppBrowserWebViewController: FloatButtonHost {}
