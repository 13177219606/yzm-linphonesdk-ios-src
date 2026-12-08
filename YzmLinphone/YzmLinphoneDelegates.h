//
//  YzmLinphoneDelegates.h
//  YzmLinphone
//
//  linphone C API 回调接线器（对应 Android 侧的 CoreListenerStub / AccountListener）。
//
//  说明：linphone-sdk 5.x 移除了 Objective-C wrapper（LinphoneCoreDelegate 等协议），
//  改用 C 回调对象（LinphoneCoreCbs / LinphoneAccountCbs）。本类负责创建回调对象、
//  挂载到 Core/Account，并持有其引用以便注销时统一释放。
//

#import <Foundation/Foundation.h>
#import <linphone/linphonecore.h>

NS_ASSUME_NONNULL_BEGIN

@interface YzmLinphoneDelegates : NSObject

/** 挂载 Core 级回调：呼叫状态 / 全局状态（对应 Android CoreListenerStub） */
+ (void)attachCoreCallbacks:(nonnull LinphoneCore *)core;

/** 挂载账号级回调：注册状态（对应 Android AccountListener） */
+ (void)attachAccountCallbacks:(nonnull LinphoneAccount *)account;

/** 释放全部回调对象引用（destroyCore 时调用，避免反复登录累积） */
+ (void)resetCallbacks;

@end

NS_ASSUME_NONNULL_END
