//
//  YzmLinphoneModule.m
//  YzmLinphone
//
//  uni-app 原生模块实现（iOS 版）。
//  方法名、参数、回调码、事件名与 Android 插件 1.0.1 完全一致，
//  JS 层（SipUtil.js）无需按平台区分调用方式。
//

#import "YzmLinphoneModule.h"

#import "YzmLinphoneManager.h"
#import "YzmKeepAliveManager.h"
#import "YzmNotificationManager.h"
#import "YzmNetworkMonitor.h"

#import <AVFoundation/AVFoundation.h>
#import <DCUniMP/DCUniMPDefinition.h>
#import <UIKit/UIKit.h>

@interface YzmLinphoneModule ()
- (void)invokeCallback:(UniJSCallback)callback result:(NSDictionary *)result;
- (void)startKeeplive;
- (void)stopKeepLive;
- (void)dispatchEvent:(NSString *)event params:(NSDictionary *)params;
@end

@implementation YzmLinphoneModule

- (instancetype)init {
    if (self = [super init]) {
        NSLog(@"[YzmLinphoneModule] 启动linphone");
        // 通知管理器尽早初始化（设置 UNUserNotificationCenter 代理）
        [[YzmNotificationManager sharedInstance] setup];
        // 把管理器的事件派发到模块的全局事件通道（对应 Android fireGlobalEventCallback）
        __weak typeof(self) weakSelf = self;
        [YzmLinphoneManager sharedInstance].eventDispatcher = ^(NSString *event, NSDictionary *params) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) {
                return;
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                [strongSelf dispatchEvent:event params:params];
            });
        };
    }
    return self;
}

- (void)dealloc {
    NSLog(@"[YzmLinphoneModule] 模块实例释放");
}

// ------------------------------------------------------------------
// 工具
// ------------------------------------------------------------------

/** 统一在主线程回调（对应 Android uiThread = true） */
- (void)invokeCallback:(UniJSCallback)callback result:(NSDictionary *)result {
    if (!callback) {
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        callback(result);
    });
}

/** 启动前台保活（循环静音音频 + 看门狗 + 网络监听） */
- (void)startKeeplive {
    [[YzmKeepAliveManager sharedInstance] start];
    [YzmNetworkMonitor start];
}

/** 停止前台保活 */
- (void)stopKeepLive {
    [YzmNetworkMonitor stop];
    [[YzmKeepAliveManager sharedInstance] stop];
}

/**
 * 全局事件派发（对应 Android mUniSDKInstance.fireGlobalEventCallback）：
 * JS 层通过 uni.$on 监听 callStateChanged / registrationStateChanged / globalStateChanged
 */
- (void)dispatchEvent:(NSString *)event params:(NSDictionary *)params {
    if (self.uniInstance) {
        [self.uniInstance fireGlobalEvent:event params:params ?: @{}];
    }
}

// ------------------------------------------------------------------
// JS 导出方法
// ------------------------------------------------------------------

/** 登录并注册 SIP 账号。参数：{ username, password, host, port }。code=0 成功，code=-2 注册失败，code=-3 超时 */
UNI_EXPORT_METHOD(@selector(login:callback:))
- (void)login:(NSDictionary *)options callback:(UniJSCallback)callback {
    [[YzmLinphoneManager sharedInstance] registerHandle:options];
    [self startKeeplive];
    // B9 修复：注册是异步过程，改为轮询等待真实注册结果（最长 10 秒）后再回调
    [[YzmLinphoneManager sharedInstance] waitRegistrationResult:^(NSDictionary *result) {
        [self invokeCallback:callback result:result];
    }];
}

/** 注销并清理账号，停止保活。code=0 成功 */
UNI_EXPORT_METHOD(@selector(logout:callback:))
- (void)logout:(NSDictionary *)options callback:(UniJSCallback)callback {
    [[YzmLinphoneManager sharedInstance] unregisterHandle];
    [[YzmLinphoneManager sharedInstance] deleteHandle];
    [self stopKeepLive];
    // B10 修复：销毁 Core 及其内部线程，避免反复签入/签出造成 Core 实例累积
    [[YzmLinphoneManager sharedInstance] destroyCore];
    [self invokeCallback:callback result:@{ @"code": @(0), @"msg": @"success" }];
}

/** 发起呼叫。参数：{ phone }。code=-1 未登录，code=-2 参数/状态异常 */
UNI_EXPORT_METHOD(@selector(call:callback:))
- (void)call:(NSDictionary *)options callback:(UniJSCallback)callback {
    YzmLinphoneManager *manager = [YzmLinphoneManager sharedInstance];
    if (![manager ensureCoreReady]) {
        [self invokeCallback:callback result:@{ @"code": @(-1), @"msg": @"not logged in" }];
        return;
    }
    BOOL ok = [manager callHandle:options];
    [self invokeCallback:callback result:@{
        @"code": ok ? @(0) : @(-2),
        @"msg": ok ? @"success" : @"invalid phone or core state"
    }];
}

/** 挂断通话。code=-1 未登录 */
UNI_EXPORT_METHOD(@selector(hangUp:callback:))
- (void)hangUp:(NSDictionary *)options callback:(UniJSCallback)callback {
    YzmLinphoneManager *manager = [YzmLinphoneManager sharedInstance];
    if (![manager ensureCoreReady]) {
        [self invokeCallback:callback result:@{ @"code": @(-1), @"msg": @"not logged in" }];
        return;
    }
    [manager hangUpHandle];
    [self invokeCallback:callback result:@{ @"code": @(0), @"msg": @"success" }];
}

/** 接听来电。code=-1 未登录 */
UNI_EXPORT_METHOD(@selector(answer:callback:))
- (void)answer:(NSDictionary *)options callback:(UniJSCallback)callback {
    YzmLinphoneManager *manager = [YzmLinphoneManager sharedInstance];
    if (![manager ensureCoreReady]) {
        [self invokeCallback:callback result:@{ @"code": @(-1), @"msg": @"not logged in" }];
        return;
    }
    [manager answerHandle];
    [self invokeCallback:callback result:@{ @"code": @(0), @"msg": @"success" }];
}

/** 通话保持。code=-1 未登录 */
UNI_EXPORT_METHOD(@selector(pause:callback:))
- (void)pause:(NSDictionary *)options callback:(UniJSCallback)callback {
    YzmLinphoneManager *manager = [YzmLinphoneManager sharedInstance];
    if (![manager ensureCoreReady]) {
        [self invokeCallback:callback result:@{ @"code": @(-1), @"msg": @"not logged in" }];
        return;
    }
    [manager pauseHandle];
    [self invokeCallback:callback result:@{ @"code": @(0), @"msg": @"success" }];
}

/** 通话恢复。code=-1 未登录 */
UNI_EXPORT_METHOD(@selector(resume:callback:))
- (void)resume:(NSDictionary *)options callback:(UniJSCallback)callback {
    YzmLinphoneManager *manager = [YzmLinphoneManager sharedInstance];
    if (![manager ensureCoreReady]) {
        [self invokeCallback:callback result:@{ @"code": @(-1), @"msg": @"not logged in" }];
        return;
    }
    [manager resumeHandle];
    [self invokeCallback:callback result:@{ @"code": @(0), @"msg": @"success" }];
}

/** 麦克风静音。参数：{ enable } 可选。code=-1 未登录 */
UNI_EXPORT_METHOD(@selector(muteMic:callback:))
- (void)muteMic:(NSDictionary *)options callback:(UniJSCallback)callback {
    YzmLinphoneManager *manager = [YzmLinphoneManager sharedInstance];
    if (![manager ensureCoreReady]) {
        [self invokeCallback:callback result:@{ @"code": @(-1), @"msg": @"not logged in" }];
        return;
    }
    [manager muteMicHandle:options];
    [self invokeCallback:callback result:@{ @"code": @(0), @"msg": @"success" }];
}

/**
 * 呼叫前权限准备（iOS 对应实现）：
 * - 申请麦克风权限（对应 Android RECORD_AUDIO）；
 * - 申请本地通知权限（来电横幅提醒，对应 Android 的来电通知/全屏 Intent）；
 * - Android 的前台服务/悬浮窗/电池优化在 iOS 无对应概念，无需处理。
 */
UNI_EXPORT_METHOD(@selector(callPermissions:callback:))
- (void)callPermissions:(NSDictionary *)json callback:(UniJSCallback)callback {
    [[YzmNotificationManager sharedInstance] requestNotificationAuthorization];

    AVAudioSessionRecordPermission micPermission = [AVAudioSession sharedInstance].recordPermission;
    if (micPermission == AVAudioSessionRecordPermissionUndetermined) {
        [[AVAudioSession sharedInstance] requestRecordPermission:^(BOOL granted) {
            NSLog(@"[YzmLinphoneModule] 麦克风权限: %@", granted ? @"已授予" : @"被拒绝");
        }];
    }

    [self invokeCallback:callback result:@{ @"code": @(0), @"msg": @"success" }];
}

/**
 * iOS 无悬浮窗权限概念（对应 Android checkOp op 10021），恒返回已授予。
 * 以同步导出方式提供，JS 可直接取返回值。
 */
UNI_EXPORT_METHOD_SYNC(@selector(checkOp))
- (NSNumber *)checkOp {
    return @YES;
}

@end
