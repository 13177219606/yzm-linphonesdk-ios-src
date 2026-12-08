//
//  YzmPrefsUtil.m
//  YzmLinphone
//

#import "YzmPrefsUtil.h"

@implementation YzmPrefsUtil

/** 与 Android 端 SharedPreferences("sample_data") 对应的持久化域 */
+ (NSUserDefaults *)prefs {
    static NSUserDefaults *prefs = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        prefs = [[NSUserDefaults alloc] initWithSuiteName:@"sample_data"];
    });
    return prefs;
}

+ (void)putString:(NSString *)key value:(NSString *)value {
    if (value == nil) {
        return;
    }
    [[self prefs] setObject:value forKey:key];
}

+ (void)putInt:(NSString *)key value:(NSInteger)value {
    [[self prefs] setInteger:value forKey:key];
}

+ (void)putBool:(NSString *)key value:(BOOL)value {
    [[self prefs] setBool:value forKey:key];
}

+ (NSString *)getString:(NSString *)key defaultValue:(NSString *)defaultValue {
    NSString *value = [[self prefs] stringForKey:key];
    return value ?: defaultValue;
}

+ (NSInteger)getInt:(NSString *)key defaultValue:(NSInteger)defaultValue {
    NSObject *value = [[self prefs] objectForKey:key];
    if ([value isKindOfClass:[NSNumber class]]) {
        return [(NSNumber *)value integerValue];
    }
    return defaultValue;
}

+ (BOOL)getBool:(NSString *)key defaultValue:(BOOL)defaultValue {
    NSObject *value = [[self prefs] objectForKey:key];
    if ([value isKindOfClass:[NSNumber class]]) {
        return [(NSNumber *)value boolValue];
    }
    return defaultValue;
}

@end
