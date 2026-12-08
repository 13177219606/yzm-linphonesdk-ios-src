//
//  YzmNetworkMonitor.m
//  YzmLinphone
//
//  网络监听（B8 修复：网络变化触发重新注册）。
//  使用 SCNetworkReachability（SystemConfiguration，经典 C API，全 SDK 版本稳定）。
//  网络状态变化 → 调 YzmLinphoneManager 的 onNetworkAvailable/onNetworkLost，
//  由 Core 触发 setNetworkReachable + refreshRegisters 完成重注册。
//

#import "YzmNetworkMonitor.h"

#import "YzmLinphoneManager.h"

#import <SystemConfiguration/SystemConfiguration.h>
#import <netinet/in.h>

static SCNetworkReachabilityRef _reachability = nil;

/** 按苹果官方 Sample 语义判定：可达且无需建立新连接（VPN/蜂窝确认页视为不可达） */
static BOOL YzmIsReachable(SCNetworkConnectionFlags flags) {
    // 注意：IsWWAN 表示蜂窝网络（属于可达），不排除
    BOOL reachable = (flags & kSCNetworkFlagsReachable) != 0
                     && (flags & kSCNetworkFlagsConnectionRequired) == 0
                     && (flags & kSCNetworkFlagsConnectionAutomatic) == 0;
    return reachable;
}

static void YzmReachabilityCallback(SCNetworkReachabilityRef target,
                                    SCNetworkConnectionFlags flags,
                                    void *info) {
    if (YzmIsReachable(flags)) {
        NSLog(@"[NetworkMonitor] 系统网络恢复");
        [YzmLinphoneManager onNetworkAvailable];
    } else {
        NSLog(@"[NetworkMonitor] 系统网络断开");
        [YzmLinphoneManager onNetworkLost];
    }
}

@implementation YzmNetworkMonitor

+ (void)start {
    if (_reachability) {
        return;
    }
    // 0.0.0.0 地址形式：监听"默认路由"的整体可达性（苹果推荐做法）
    struct sockaddr_in address;
    memset(&address, 0, sizeof(address));
    address.sin_len = sizeof(address);
    address.sin_family = AF_INET;

    _reachability = SCNetworkReachabilityCreateWithAddress(
        kCFAllocatorDefault, (const struct sockaddr *)&address);
    if (!_reachability) {
        NSLog(@"[NetworkMonitor] SCNetworkReachability 创建失败");
        return;
    }

    SCNetworkReachabilityContext context = {0, NULL, NULL, NULL, NULL};
    SCNetworkReachabilitySetCallback(_reachability, YzmReachabilityCallback, &context);
    // 调度到主 RunLoop，回调在主线程触发
    SCNetworkReachabilityScheduleWithRunLoop(
        _reachability, CFRunLoopGetMain(), kCFRunLoopDefaultMode);

    // 启动时同步检查一次当前状态（回调只在状态变化时触发）
    SCNetworkConnectionFlags flags = 0;
    if (SCNetworkReachabilityGetFlags(_reachability, &flags)) {
        YzmReachabilityCallback(_reachability, flags, NULL);
    }
}

+ (void)stop {
    if (_reachability) {
        SCNetworkReachabilityUnscheduleFromRunLoop(
            _reachability, CFRunLoopGetMain(), kCFRunLoopDefaultMode);
        CFRelease(_reachability);
        _reachability = NULL;
    }
}

@end
