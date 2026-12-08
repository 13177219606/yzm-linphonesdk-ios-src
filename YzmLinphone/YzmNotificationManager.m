//
//  YzmNotificationManager.m
//  YzmLinphone
//

#import "YzmNotificationManager.h"

#import "YzmPrefsUtil.h"

#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#import <UserNotifications/UserNotifications.h>

/** 状态通知 id（对应 Android notificationId = 110） */
static NSString * const kStatusNotificationId = @"yzm_status_110";
/** 来电通知 id（对应 Android INCOMING_CALL_NOTIFICATION_ID = 111） */
static NSString * const kIncomingCallNotificationId = @"yzm_incoming_call_111";
/** 状态通知默认标题（对应 Android SERVICE_NOTIF_TITLE = "话机服务"） */
static NSString * const kStatusNotificationTitle = @"话机服务";

static NSString *YzmUsernameOfAddress(const LinphoneAddress *address) {
    NSString *username = address && linphone_address_get_username(address) ? @(linphone_address_get_username(address)) : @"";
    return username;
}

@interface YzmNotificationManager () <UNUserNotificationCenterDelegate>
@property (nonatomic, strong, nullable) AVAudioPlayer *ringPlayer;
@end

@implementation YzmNotificationManager

+ (instancetype)sharedInstance {
    static YzmNotificationManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    if (self = [super init]) {
        [self setup];
    }
    return self;
}

- (void)setup {
    [UNUserNotificationCenter currentNotificationCenter].delegate = self;
}

// ------------------------------------------------------------------
// 权限
// ------------------------------------------------------------------

- (void)requestNotificationAuthorization {
    UNUserNotificationCenter *center = [UNUserNotificationCenter currentNotificationCenter];
    center.delegate = self;
    UNAuthorizationOptions options = UNAuthorizationOptionAlert
                                    | UNAuthorizationOptionSound
                                    | UNAuthorizationOptionBadge;
    [center requestAuthorizationWithOptions:options
                          completionHandler:^(BOOL granted, NSError *error) {
        NSLog(@"[SampleService] 通知权限: %@%@", granted ? @"已授予" : @"被拒绝",
              error ? [NSString stringWithFormat:@" (%@)", error] : @"");
    }];
}

// ------------------------------------------------------------------
// 通知发布
// ------------------------------------------------------------------

- (void)postNotificationWithIdentifier:(NSString *)identifier
                                 title:(NSString *)title
                                  body:(NSString *)body
                             soundName:(nullable NSString *)soundName
                              userInfo:(nullable NSDictionary *)userInfo {
    UNMutableNotificationContent *content = [[UNMutableNotificationContent alloc] init];
    content.title = title;
    content.body = body;
    if (soundName.length > 0) {
        content.sound = [UNNotificationSound soundNamed:soundName];
    } else {
        content.sound = [UNNotificationSound defaultSound];
    }
    if (userInfo) {
        content.userInfo = userInfo;
    }
    if (@available(iOS 15.0, *)) {
        // 来电通知尽量使用高打扰等级（对应 Android IMPORTANCE_HIGH 横幅提醒）
        content.interruptionLevel = UNNotificationInterruptionLevelTimeSensitive;
    }
    UNNotificationRequest *request =
        [UNNotificationRequest requestWithIdentifier:identifier content:content trigger:nil];
    [[UNUserNotificationCenter currentNotificationCenter]
        addNotificationRequest:request withCompletionHandler:nil];
}

/** 更新状态通知（B6：单条通知承载注册状态信息） */
- (void)updateStatusNotificationForState:(LinphoneRegistrationState)state sip:(NSString *)sip {
    NSString *status = state == LinphoneRegistrationOk ? @"在线" : @"离线";
    NSString *title = (sip.length == 0) ? kStatusNotificationTitle : sip;
    [self postNotificationWithIdentifier:kStatusNotificationId
                                   title:title
                                    body:[NSString stringWithFormat:@"%@ · 保持通话后台运行", status]
                               soundName:nil
                                userInfo:nil];
    [YzmPrefsUtil putInt:@"reg_status" value:state];
}

/** 构建来电通知（对应 SampleService.buildIncomingCallNotification） */
- (void)postIncomingCallNotificationRemote:(NSString *)remote local:(NSString *)local {
    [self postNotificationWithIdentifier:kIncomingCallNotificationId
                                   title:local
                                    body:[NSString stringWithFormat:@"%@    来电呼入", remote]
                               soundName:nil
                                userInfo:@{ @"call_type": @"call_in", @"call_sip": remote ?: @"" }];
}

// ------------------------------------------------------------------
// 来电铃声（对应 Android 来电通知声音/振动提醒）
// ------------------------------------------------------------------

- (void)startRingtone {
    if (_ringPlayer && _ringPlayer.isPlaying) {
        return;
    }
    // 依次查找插件包提供的铃声资源（资源名固定：ring，格式 caf/mp3/wav/aiff）
    NSURL *ringURL = nil;
    for (NSString *ext in @[ @"caf", @"mp3", @"wav", @"aiff" ]) {
        ringURL = [[NSBundle mainBundle] URLForResource:@"ring" withExtension:ext];
        if (ringURL) {
            break;
        }
    }
    if (!ringURL) {
        NSLog(@"[SampleService] 未找到铃声资源 ring.caf，仅由本地通知声音提醒");
        return;
    }
    NSError *error = nil;
    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setCategory:AVAudioSessionCategoryPlayback
                    mode:AVAudioSessionModeDefault
                 options:AVAudioSessionCategoryOptionDuckOthers
                   error:&error];
    [session setActive:YES error:&error];
    _ringPlayer = [[AVAudioPlayer alloc] initWithContentsOfURL:ringURL error:&error];
    if (!_ringPlayer || error) {
        NSLog(@"[SampleService] 加载铃声失败: %@", error);
        return;
    }
    _ringPlayer.numberOfLoops = -1; // 持续响铃直到接听/挂断
    [_ringPlayer play];
}

- (void)stopRingtone {
    [_ringPlayer stop];
    _ringPlayer = nil;
    [[AVAudioSession sharedInstance] setActive:NO
                                   withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                                         error:nil];
}

// ------------------------------------------------------------------
// YzmLinphoneListener 实现（对应 Android SampleService.setupCallListener）
// ------------------------------------------------------------------

- (void)onCallStateChanged:(LinphoneCore *)core
                      call:(LinphoneCall *)call
                     state:(LinphoneCallState)state
                   message:(NSString *)message {
    LinphoneCallLog *log = linphone_call_get_call_log(call);
    NSInteger duration = log ? linphone_call_log_get_duration(log) : 0;
    NSString *callId = (log && linphone_call_log_get_call_id(log)) ? @(linphone_call_log_get_call_id(log)) : @"";
    NSString *remoteSip = YzmUsernameOfAddress(linphone_call_get_remote_address(call));
    NSLog(@"[SampleService] onCallStateChanged message:%@ state:%ld duration:%ld sip:%@ callId:%@",
          message, (long)state, (long)duration, remoteSip, callId);

    if (state == LinphoneCallReleased) {
        [self stopRingtone];
        [YzmPrefsUtil putString:@"call_type" value:@"call_end"];
        NSInteger regStatus = [YzmPrefsUtil getInt:@"reg_status" defaultValue:LinphoneRegistrationNone];
        [self updateStatusNotificationForState:regStatus
                                           sip:[YzmPrefsUtil getString:@"reg_sip" defaultValue:@""]];
    } else if (state == LinphoneCallStreamsRunning) {
        [YzmPrefsUtil putString:@"call_sip" value:remoteSip];
        [YzmPrefsUtil putInt:@"call_duration" value:duration];
        [YzmPrefsUtil putString:@"call_type" value:@"calling"];
        [YzmPrefsUtil putBool:@"video_enabled_flag" value:NO];
    } else if (state == LinphoneCallOutgoingProgress) {
        [YzmPrefsUtil putString:@"call_sip" value:remoteSip];
        [YzmPrefsUtil putInt:@"call_duration" value:duration];
        [YzmPrefsUtil putString:@"call_type" value:@"call_out"];
        [YzmPrefsUtil putBool:@"video_enabled_flag" value:NO];
    } else if (state == LinphoneCallError) {
        [self stopRingtone];
        [YzmPrefsUtil putString:@"call_sip" value:remoteSip];
        [YzmPrefsUtil putInt:@"call_duration" value:duration];
        [YzmPrefsUtil putString:@"call_type" value:@"call_end"];
        [YzmPrefsUtil putBool:@"video_enabled_flag" value:NO];
    } else if (state == LinphoneCallEnd) {
        [self stopRingtone];
        [YzmPrefsUtil putString:@"call_sip" value:remoteSip];
        [YzmPrefsUtil putInt:@"call_duration" value:duration];
        [YzmPrefsUtil putString:@"call_type" value:@"call_end"];
        [YzmPrefsUtil putBool:@"video_enabled_flag" value:NO];
    } else if (state == LinphoneCallIncomingReceived) {
        [self startRingtone];
        NSString *remote = remoteSip;
        NSString *local = YzmUsernameOfAddress(log ? linphone_call_log_get_local_address(log) : NULL);
        [self postIncomingCallNotificationRemote:remote local:local];
        [YzmPrefsUtil putString:@"call_sip" value:remote];
        [YzmPrefsUtil putInt:@"call_duration" value:0];
        [YzmPrefsUtil putString:@"call_type" value:@"call_in"];
        // Android 原版此处置屏、解锁 Keyguard 并拉起应用；
        // iOS 无对应能力（应用切后台后无法自行拉起），依赖本地通知提醒用户，
        // 用户点开通知或回到前台后由 JS 层 callStateChanged 事件接管通话 UI。
    }
}

- (void)onGlobalStateChanged:(LinphoneCore *)core state:(LinphoneGlobalState)state message:(NSString *)message {
    // 对齐 Android SampleService 空实现
}

- (void)onRegistrationStateChanged:(LinphoneAccount *)account
                             state:(LinphoneRegistrationState)state
                           message:(NSString *)message {
    const LinphoneAddress *identity = account
        ? linphone_account_params_get_identity_address(linphone_account_get_params(account))
        : NULL;
    NSString *sip = YzmUsernameOfAddress(identity);
    // 状态为 Ok(2)/Cleared(3) 时无条件刷新"在线/离线"状态通知（与 Android 一致）
    if (state == LinphoneRegistrationOk || state == LinphoneRegistrationCleared) {
        [self updateStatusNotificationForState:state sip:sip];
    }
    [YzmPrefsUtil putString:@"reg_sip" value:sip];
    NSLog(@"[SampleService] register status message:%@ state:%ld", message, (long)state);
}

// ------------------------------------------------------------------
// UNUserNotificationCenterDelegate：前台也展示通知横幅
// ------------------------------------------------------------------

- (void)userNotificationCenter:(UNUserNotificationCenter *)center
       willPresentNotification:(UNNotification *)notification
         withCompletionHandler:(void (^)(UNNotificationPresentationOptions))completionHandler {
    if (@available(iOS 14.0, *)) {
        completionHandler(UNNotificationPresentationOptionBanner
                          | UNNotificationPresentationOptionSound
                          | UNNotificationPresentationOptionBadge);
    } else {
        completionHandler(UNNotificationPresentationOptionAlert
                          | UNNotificationPresentationOptionSound
                          | UNNotificationPresentationOptionBadge);
    }
}

@end
