//
//  YzmKeepAliveManager.m
//  YzmLinphone
//

#import "YzmKeepAliveManager.h"

#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>

@interface YzmKeepAliveManager ()
@property (nonatomic, strong, nullable) AVAudioPlayer *player;
@property (nonatomic, strong, nullable) NSTimer *watchdog;
@property (nonatomic, assign) UIBackgroundTaskIdentifier backgroundTask;
@property (nonatomic, assign) BOOL running;
@end

@implementation YzmKeepAliveManager

+ (instancetype)sharedInstance {
    static YzmKeepAliveManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    if (self = [super init]) {
        _backgroundTask = UIBackgroundTaskInvalid;
    }
    return self;
}

// ------------------------------------------------------------------
// 静音音频（对应 Android raw/no_notice.mp3）
// ------------------------------------------------------------------

/**
 * 在内存生成静音 WAV 数据（8kHz 16bit 单声道 PCM，样本全为 0），
 * 避免在插件包里携带二进制音频资源。
 */
+ (NSData *)silentWavDataWithDurationSeconds:(NSUInteger)seconds {
    const uint32_t sampleRate = 8000;
    const uint16_t channels = 1;
    const uint16_t bitsPerSample = 16;
    const uint32_t byteRate = sampleRate * channels * bitsPerSample / 8;
    const uint16_t blockAlign = channels * bitsPerSample / 8;
    const uint32_t dataBytes = (uint32_t)(seconds * byteRate);

    NSMutableData *wav = [NSMutableData dataWithCapacity:44 + dataBytes];

    // RIFF 头
    char riffHeader[12];
    memcpy(riffHeader, "RIFF", 4);
    uint32_t riffSize = (uint32_t)(36 + dataBytes);
    memcpy(riffHeader + 4, &riffSize, 4);
    memcpy(riffHeader + 8, "WAVE", 4);
    [wav appendBytes:riffHeader length:12];

    // fmt 块
    char fmtHeader[8];
    memcpy(fmtHeader, "fmt ", 4);
    uint32_t fmtSize = 16;
    memcpy(fmtHeader + 4, &fmtSize, 4);
    [wav appendBytes:fmtHeader length:8];

    uint16_t audioFormat = 1; // PCM
    uint8_t fmtBody[16];
    memcpy(fmtBody, &audioFormat, 2);
    memcpy(fmtBody + 2, &channels, 2);
    memcpy(fmtBody + 4, &sampleRate, 4);
    memcpy(fmtBody + 8, &byteRate, 4);
    memcpy(fmtBody + 12, &blockAlign, 2);
    memcpy(fmtBody + 14, &bitsPerSample, 2);
    [wav appendBytes:fmtBody length:16];

    // data 块
    char dataHeader[8];
    memcpy(dataHeader, "data", 4);
    memcpy(dataHeader + 4, &dataBytes, 4);
    [wav appendBytes:dataHeader length:8];

    // 静音样本全为 0
    [wav increaseLengthBy:dataBytes];
    return wav;
}

// ------------------------------------------------------------------
// 后台执行时间（对应 Android 前台服务的进程保活职责）
// ------------------------------------------------------------------

- (void)beginBackgroundTask {
    if (_backgroundTask != UIBackgroundTaskInvalid) {
        return;
    }
    __weak typeof(self) weakSelf = self;
    _backgroundTask = [[UIApplication sharedApplication] beginBackgroundTaskWithName:@"yzm_keepalive"
                                                                   expirationHandler:^{
        [weakSelf endBackgroundTask];
        // 到期后尝试续期，尽量维持最长可用后台时间
        [weakSelf beginBackgroundTask];
    }];
}

- (void)endBackgroundTask {
    if (_backgroundTask != UIBackgroundTaskInvalid) {
        [[UIApplication sharedApplication] endBackgroundTask:_backgroundTask];
        _backgroundTask = UIBackgroundTaskInvalid;
    }
}

- (void)configureAudioSession {
    NSError *error = nil;
    AVAudioSession *session = [AVAudioSession sharedInstance];
    // MixWithOthers：静音保活音频不抢占其他 App 的音频焦点
    [session setCategory:AVAudioSessionCategoryPlayback
                    mode:AVAudioSessionModeDefault
                 options:AVAudioSessionCategoryOptionMixWithOthers
                   error:&error];
    if (error) {
        NSLog(@"[KeepAliveManager] 配置音频会话失败: %@", error);
    }
    [session setActive:YES error:&error];
    if (error) {
        NSLog(@"[KeepAliveManager] 激活音频会话失败: %@", error);
    }
}

// ------------------------------------------------------------------
// 生命周期
// ------------------------------------------------------------------

/** 开始循环播放静音音频 + 启动看门狗 */
- (void)start {
    if (_running) {
        return;
    }
    _running = YES;

    [self configureAudioSession];
    [self beginBackgroundTask];

    NSData *silentData = [[self class] silentWavDataWithDurationSeconds:1];
    NSError *error = nil;
    _player = [[AVAudioPlayer alloc] initWithData:silentData fileTypeHint:@"wav" error:&error];
    if (!_player || error) {
        NSLog(@"[KeepAliveManager] 创建静音播放器失败: %@", error);
    } else {
        _player.numberOfLoops = -1; // 无限循环（对应 Android setLooping(true)）
        _player.volume = 0.0f;
        [_player prepareToPlay];
        [_player play];
    }

    // 看门狗：每 5 秒检测播放器/后台任务是否存活（对应 Android progressRunnable）
    dispatch_async(dispatch_get_main_queue(), ^{
        NSTimer *timer = [NSTimer timerWithTimeInterval:5.0
                                                 target:self
                                               selector:@selector(watchdogTick)
                                               userInfo:nil
                                                repeats:YES];
        [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
        self.watchdog = timer;
    });
}

/** 看门狗：若播放器死亡则重启播放，后台任务失效则重新申请 */
- (void)watchdogTick {
    if (_player && !_player.isPlaying) {
        NSLog(@"[KeepAliveManager] 看门狗：重启静音播放");
        [_player play];
    }
    if (_backgroundTask == UIBackgroundTaskInvalid) {
        [self beginBackgroundTask];
    }
}

/** 停止保活（登出时调用） */
- (void)stop {
    if (!_running) {
        return;
    }
    _running = NO;

    dispatch_async(dispatch_get_main_queue(), ^{
        [self.watchdog invalidate];
        self.watchdog = nil;
    });

    [_player stop];
    _player = nil;
    [self endBackgroundTask];

    // 结束音频会话，让出音频焦点
    [[AVAudioSession sharedInstance] setActive:NO
                                   withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                                         error:nil];
}

@end
