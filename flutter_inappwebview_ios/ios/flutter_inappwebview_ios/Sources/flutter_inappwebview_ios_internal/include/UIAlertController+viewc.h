//
//  UIAlertController+viewc.h
//  flutter_inappwebview
//
//  Created by baby on 16/10/2022.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// bbtask#30189：NSLog + 运行时转交 SLKQaLog +append:（QA 日志）。
FOUNDATION_EXTERN void SLK30189Log(NSString *line);

@interface UIAlertController (viewc)
@end

NS_ASSUME_NONNULL_END
