#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// Swift 侧入口
extern void ShellXWeChatStart(void);

__attribute__((constructor))
static void shellx_wechat_init(void) {
    // 等微信自己的 UI 起来再挂悬浮球，避免和启动流程抢主线程
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        @try {
            ShellXWeChatStart();
        } @catch (NSException *exception) {
            NSLog(@"[ShellXWeChat] start failed: %@", exception);
        }
    });
}
