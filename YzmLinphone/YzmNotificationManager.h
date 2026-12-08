//
//  YzmNotificationManager.h
//  YzmLinphone
//
//  状态/来电通知管理器（iOS 版，对应 Android 插件 com.yzm.linphone.SampleService）。
//
//  Android SampleService 职责与 iOS 对应实现：
//  1. "离线/在线"状态通知            → 本地通知（id yzm_status_110）
//  2. 跟踪注册/呼叫状态写 SharedPreferences → YzmPrefsUtil（同 key 同值）
//  3. 来电（IncomingReceived）铃声提醒      → 本地铃声播放 + 本地通知（id yzm_incoming_call_111）
//  4. 亮屏/解锁/全屏 Intent 拉起应用        → iOS 无对应能力，由本地通知提醒用户，
//                                            前台后由 JS 层 callStateChanged 事件接管 UI
//  5. 网络监听                             → YzmNetworkMonitor（独立组件）
//

#import <Foundation/Foundation.h>
#import <linphone/linphonecore.h>
#import "YzmLinphoneListener.h"

NS_ASSUME_NONNULL_BEGIN

@interface YzmNotificationManager : NSObject <YzmLinphoneListener>

+ (instancetype)sharedInstance;

/** 尽早调用（模块 init 时），设置 UNUserNotificationCenter 代理 */
- (void)setup;

/** 申请本地通知权限（对应 Android 的通知渠道创建） */
- (void)requestNotificationAuthorization;

/** 更新"在线/离线 · 保持通话后台运行"状态通知（对应 SampleService.updateStatusNotification） */
- (void)updateStatusNotificationForState:(LinphoneRegistrationState)state sip:(nullable NSString *)sip;

@end

NS_ASSUME_NONNULL_END
