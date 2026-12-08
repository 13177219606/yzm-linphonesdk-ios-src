//
//  YzmKeepAliveManager.h
//  YzmLinphone
//
//  保活管理器（iOS 版，对应 Android 插件 com.yzm.linphone.KeepAliveManager）。
//
//  Android 保活原理：循环播放静音音频 raw/no_notice.mp3 + 每 5 秒看门狗拉起前台服务。
//  iOS 无前台服务概念，对应实现：
//  1. 循环播放内存生成的静音 WAV（零字节 PCM，无需打包音频资源），配合
//     UIBackgroundModes audio 在后台维持进程活跃；
//  2. beginBackgroundTask 申请后台执行时间；
//  3. 每 5 秒看门狗：检测静音播放器是否存活，死亡则自动重启。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface YzmKeepAliveManager : NSObject

+ (instancetype)sharedInstance;

/** 开始保活（登录成功后调用，对应 Android KeepAliveManager.create） */
- (void)start;

/** 停止保活（登出时调用，对应 Android KeepAliveManager.stop） */
- (void)stop;

@end

NS_ASSUME_NONNULL_END
