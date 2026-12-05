#import <Foundation/Foundation.h>

void SHXSafeRun(void (^block)(void)) {
    @try {
        if (block) {
            block();
        }
    } @catch (NSException *exception) {
        NSLog(@"[ShellXWeChat] exception: %@ | %@", exception.name, exception.reason);
    }
}
