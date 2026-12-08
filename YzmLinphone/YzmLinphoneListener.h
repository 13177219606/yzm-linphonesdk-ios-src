//
//  YzmLinphoneListener.h
//  YzmLinphone
//
//  原生内部监听器（与 Android 插件 com.yzm.linphone.YzmLinphoneListener 一一对应）。
//  SampleService 的 iOS 等价物（YzmNotificationManager）通过
//  YzmLinphoneManager.listener 挂载，用于在服务层跟踪注册状态与呼叫状态、
//  更新本地通知与持久化存储。
//
//  说明：linphone-sdk 5.x 无 ObjC wrapper，参数中的 LinphoneCore/LinphoneCall/
//  LinphoneAccount 为 C API 不透明指针（enum 与 Android 端 toInt() 值一致）。
//

#import <Foundation/Foundation.h>
#import <linphone/linphonecore.h>

NS_ASSUME_NONNULL_BEGIN

@protocol YzmLinphoneListener <NSObject>

- (void)onCallStateChanged:(nullable LinphoneCore *)core
                      call:(nonnull LinphoneCall *)call
                     state:(LinphoneCallState)state
                   message:(nonnull NSString *)message;

- (void)onGlobalStateChanged:(nullable LinphoneCore *)core
                       state:(LinphoneGlobalState)state
                     message:(nonnull NSString *)message;

- (void)onRegistrationStateChanged:(nullable LinphoneAccount *)account
                             state:(LinphoneRegistrationState)state
                           message:(nonnull NSString *)message;

@end

NS_ASSUME_NONNULL_END
