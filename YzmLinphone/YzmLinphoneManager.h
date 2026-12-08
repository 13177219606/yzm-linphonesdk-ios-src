//
//  YzmLinphoneManager.h
//  YzmLinphone
//
//  Linphone Core 管理器（与 Android 插件 YzmLinphoneModule 的内部处理逻辑一一对应）：
//  registerHandle / unregisterHandle / deleteHandle / destroyCore /
//  ensureCoreReady / callHandle / hangUpHandle / answerHandle /
//  pauseHandle / resumeHandle / muteMicHandle / waitRegistrationResult /
//  onNetworkAvailable / onNetworkLost
//
//  login 参数：{ username, password, host, port }，SIP 传输固定 UDP，
//  注册有效期 300 秒，keep_alive_period 25000（NAT 保活）。
//
//  API 说明：linphone-sdk 5.x 移除了 Objective-C wrapper（LinphoneCore 等类），
//  本插件直接使用 C API（linphone.framework，与 Android 端 linphone-sdk-android
//  5.1.73 的 JNI/C 层完全同源，枚举值与行为一致）。
//

#import <Foundation/Foundation.h>
#import <linphone/linphonecore.h>
#import "YzmLinphoneListener.h"

NS_ASSUME_NONNULL_BEGIN

/** JS 回调统一签名（模块层负责把 UniJSCallback 适配为该类型） */
typedef void (^YzmJSCallback)(NSDictionary *result);

@interface YzmLinphoneManager : NSObject

/** linphone Core（C 对象，创建方持有引用，destroyCore 中 stop + unref） */
@property (nonatomic, assign, nullable) LinphoneCore *core;
@property (nonatomic, copy, nullable) NSString *domain;
@property (nonatomic, copy, nullable) NSString *username;
@property (nonatomic, copy, nullable) NSString *password;
/** 服务层监听器（对应 Android YzmLinphoneModule.setYzmLinphoneListener） */
@property (nonatomic, strong, nullable) id<YzmLinphoneListener> listener;
/** 最近一次注册状态（对应 Android static RegistrationState registrationState） */
@property (nonatomic, assign) LinphoneRegistrationState registrationState;
/** B9：最近一次注册状态消息，用于登录失败/超时时透传给 JS */
@property (nonatomic, copy, nullable) NSString *lastRegistrationMessage;
/** 模块层注入的全局事件派发器（对应 Android mUniSDKInstance.fireGlobalEventCallback） */
@property (nonatomic, copy, nullable) void (^eventDispatcher)(NSString *event, NSDictionary *params);

+ (instancetype)sharedInstance;
+ (BOOL)isLogin;
- (BOOL)isLogin;

- (void)registerHandle:(nullable NSDictionary *)options;
- (void)unregisterHandle;
- (void)deleteHandle;
- (void)destroyCore;

- (BOOL)ensureCoreReady;
- (BOOL)callHandle:(nullable NSDictionary *)options;
- (void)hangUpHandle;
- (void)answerHandle;
- (void)pauseHandle;
- (void)resumeHandle;
- (void)muteMicHandle:(nullable NSDictionary *)options;

- (void)waitRegistrationResult:(nullable YzmJSCallback)callback;

/** B8 修复（iOS 对应实现）：网络恢复时强制 Core 重建连接并重新注册 */
+ (void)onNetworkAvailable;
/** B8 修复（iOS 对应实现）：网络断开时标记网络不可达 */
+ (void)onNetworkLost;

// 事件入口（由 YzmLinphoneDelegates 的 C 回调转调，对应 Android CoreListenerStub 等）
- (void)handleCallStateChanged:(nonnull LinphoneCall *)call
                          state:(LinphoneCallState)state
                        message:(nonnull NSString *)message;
- (void)handleGlobalStateChanged:(LinphoneGlobalState)state message:(nonnull NSString *)message;
- (void)handleRegistrationStateChanged:(nullable LinphoneAccount *)account
                                 state:(LinphoneRegistrationState)state
                               message:(nonnull NSString *)message;

@end

NS_ASSUME_NONNULL_END
