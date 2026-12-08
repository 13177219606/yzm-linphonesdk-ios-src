//
//  YzmNetworkMonitor.h
//  YzmLinphone
//
//  系统网络监听（iOS 版，对应 Android SampleService 的 ConnectivityManager.NetworkCallback）。
//
//  B8 修复（与 Android 一致）：linphone Core 不自动感知网络切换，
//  断网重连后 socket 失效、注册卡死，必须由应用层调用
//  core.setNetworkReachable() / refreshRegisters() 才能触发重连。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface YzmNetworkMonitor : NSObject

/** 开始监听（登录后启动，对应 Android registerNetworkCallback） */
+ (void)start;

/** 停止监听（登出后停止，对应 Android unregisterNetworkCallback） */
+ (void)stop;

@end

NS_ASSUME_NONNULL_END
