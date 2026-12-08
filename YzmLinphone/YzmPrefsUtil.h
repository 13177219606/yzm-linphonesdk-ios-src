//
//  YzmPrefsUtil.h
//  YzmLinphone
//
//  NSUserDefaults 工具（与 Android 插件 com.yzm.linphone.PrefsUtil 一一对应）。
//  存储文件名固定为 "sample_data"，存储的 key：
//  reg_status / reg_sip / call_sip / call_duration / call_type / video_enabled_flag
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface YzmPrefsUtil : NSObject

+ (void)putString:(NSString *)key value:(nullable NSString *)value;
+ (void)putInt:(NSString *)key value:(NSInteger)value;
+ (void)putBool:(NSString *)key value:(BOOL)value;

+ (NSString *)getString:(NSString *)key defaultValue:(NSString *)defaultValue;
+ (NSInteger)getInt:(NSString *)key defaultValue:(NSInteger)defaultValue;
+ (BOOL)getBool:(NSString *)key defaultValue:(BOOL)defaultValue;

@end

NS_ASSUME_NONNULL_END
