//
//  YzmLinphoneManager.m
//  YzmLinphone
//
//  Linphone Core 管理器实现（linphone-sdk 5.x C API）。
//  与 Android 插件 YzmLinphoneModule 的内部逻辑逐段对应：
//  - registerHandle      ：创建 Core、注册 SIP 账号并挂载事件回调
//  - unregisterHandle    ：注销注册（关闭默认账号的注册开关）
//  - deleteHandle        ：删除全部账号与认证信息
//  - destroyCore         ：停止并释放 Core，重置注册状态
//  - ensureCoreReady     ：通话类操作统一前置校验（A1 修复）
//  - callHandle          ：发起呼叫（媒体加密 None，A3 修复逐项判空）
//  - waitRegistrationResult：B9 修复，轮询注册结果（最长 10 秒）
//  - onNetworkAvailable/Lost：B8 修复，网络变化触发重注册
//
//  注：linphone-sdk 5.x 移除 ObjC wrapper，本文件使用 C API
//  （函数签名已逐一核对 5.1.x 头文件）。
//

#import "YzmLinphoneManager.h"
#import "YzmLinphoneDelegates.h"
#import "YzmNotificationManager.h"
#import "YzmPrefsUtil.h"

/** C 字符串 → NSString（空安全） */
static NSString *YzmStr(const char *cstr) {
    return cstr ? @(cstr) : @"";
}

@implementation YzmLinphoneManager

+ (instancetype)sharedInstance {
    static YzmLinphoneManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    if (self = [super init]) {
        _registrationState = LinphoneRegistrationNone;
        _lastRegistrationMessage = @"";
    }
    return self;
}

+ (BOOL)isLogin {
    return [[YzmLinphoneManager sharedInstance] isLogin];
}

- (BOOL)isLogin {
    return self.registrationState == LinphoneRegistrationOk;
}

// ------------------------------------------------------------------
// 内部处理逻辑
// ------------------------------------------------------------------

- (NSString *)stringFromOptions:(NSDictionary *)options key:(NSString *)key {
    if (![options isKindOfClass:[NSDictionary class]]) {
        return @"";
    }
    NSObject *value = options[key];
    if ([value isKindOfClass:[NSString class]]) {
        return (NSString *)value;
    }
    if ([value isKindOfClass:[NSNumber class]]) {
        return [(NSNumber *)value stringValue];
    }
    return @"";
}

/** 创建 Core、注册 SIP 账号并挂载事件回调（login 参数：username/password/host/port） */
- (void)registerHandle:(NSDictionary *)options {
    // B10 修复：未 logout 直接再次 login 时，先销毁旧 Core，避免 Core/线程累积泄漏
    if (self.core) {
        NSLog(@"[YzmLinphoneModule] 检测到旧 Core 未销毁，先停止");
        @try {
            linphone_core_stop(self.core);
        } @catch (NSException *exception) {
            NSLog(@"[YzmLinphoneModule] 旧 Core 停止异常: %@", exception);
        }
        linphone_core_unref(self.core);
        self.core = NULL;
        [YzmLinphoneDelegates resetCallbacks];
    }
    // 重置注册状态，保证本次登录的注册结果判定从 None 开始
    self.registrationState = LinphoneRegistrationNone;
    self.lastRegistrationMessage = @"";

    NSString *username = [self stringFromOptions:options key:@"username"];
    NSString *password = [self stringFromOptions:options key:@"password"];
    NSString *host = [self stringFromOptions:options key:@"host"];
    NSString *port = [self stringFromOptions:options key:@"port"];
    if (username.length == 0 || host.length == 0 || port.length == 0) {
        // 对齐 Android 行为：参数缺失不回调失败，让 waitRegistrationResult 走超时分支
        NSLog(@"[YzmLinphoneModule] login 参数缺失（username/host/port 为空）");
        return;
    }
    self.username = username;
    self.password = password;
    self.domain = [NSString stringWithFormat:@"%@:%@", host, port];

    LinphoneFactory *factory = linphone_factory_get();

    // NAT 保活修复（与 Android 一致）：UDP NAT 映射通常 30–60 秒无流量即被回收，
    // 通过 keep_alive_period=25000 让 Core 每 25 秒向服务器发 UDP 保活包维持映射。
    LinphoneConfig *config = linphone_config_new_from_buffer("[sip]\nkeep_alive_period=25000\n");
    // system_context 在 iOS 上可为 NULL
    self.core = linphone_factory_create_core_with_config_3(factory, config, NULL);
    if (!self.core) {
        NSLog(@"[YzmLinphoneModule] 创建 Linphone Core 失败");
        return;
    }

    // User-Agent（与 Android 一致）：软交换要求 REGISTER / MESSAGE 等请求携带「yzmzxzs/<App 版本号>」。
    // 优先用 JS 传入的 userAgent（完整字符串），否则用 App 的 CFBundleShortVersionString 组装。
    // linphone 的 User-Agent 头即 name/version 格式（set_user_agent 分开传 name 与 version）。
    NSString *userAgent = [self stringFromOptions:options key:@"userAgent"];
    if (userAgent.length == 0) {
        userAgent = [NSString stringWithFormat:@"yzmzxzs/%@", [self appShortVersion]];
    }
    [self applyUserAgent:userAgent];

    // 账号认证信息（Core 持有自身引用，此处引用随 Core 生命周期管理）
    LinphoneAuthInfo *authInfo = linphone_factory_create_auth_info(factory,
                                                                   username.UTF8String,
                                                                   NULL,
                                                                   password.UTF8String,
                                                                   NULL,
                                                                   NULL,
                                                                   self.domain.UTF8String);
    linphone_core_add_auth_info(self.core, authInfo);

    // 账号参数：身份地址 + 代理服务器（UDP）+ 注册开关
    LinphoneAccountParams *params = linphone_core_create_account_params(self.core);
    LinphoneAddress *identity = linphone_factory_create_address(
        factory, [NSString stringWithFormat:@"sip:%@@%@", username, self.domain].UTF8String);
    if (identity) {
        linphone_account_params_set_identity_address(params, identity);
        linphone_address_unref(identity);
    }
    LinphoneAddress *server = linphone_factory_create_address(
        factory, [NSString stringWithFormat:@"sip:%@", self.domain].UTF8String);
    if (server) {
        linphone_address_set_transport(server, LinphoneTransportUdp);
        linphone_account_params_set_server_address(params, server);
        linphone_address_unref(server);
    }
    linphone_account_params_set_register_enabled(params, TRUE);
    // B8 收尾（与 Android 一致）：注册有效期 300 秒，
    // 断网重连不再依赖到期刷新，由网络回调触发的 setNetworkReachable/refreshRegisters 立即完成。
    linphone_account_params_set_expires(params, 300);
    LinphoneAccount *account = linphone_core_create_account(self.core, params);

    linphone_core_add_account(self.core, account);
    linphone_core_set_default_account(self.core, account);

    // Core 级回调：呼叫状态 / 全局状态；账号级回调：注册状态
    [YzmLinphoneDelegates attachCoreCallbacks:self.core];
    [YzmLinphoneDelegates attachAccountCallbacks:account];

    // 显式启用 UDP SIP 保活（配合 keep_alive_period=25000，防止后台 NAT 映射失效）
    linphone_core_enable_keep_alive(self.core, TRUE);

    linphone_core_start(self.core);
}

/** 注销注册（关闭默认账号的注册开关，不删除账号） */
- (void)unregisterHandle {
    LinphoneCore *core = self.core;
    LinphoneAccount *account = core ? linphone_core_get_default_account(core) : NULL;
    if (account) {
        LinphoneAccountParams *params = linphone_account_params_clone(linphone_account_get_params(account));
        linphone_account_params_set_register_enabled(params, FALSE);
        linphone_account_set_params(account, params);
        linphone_account_params_unref(params);
    }
}

/** App 展示版本号（CFBundleShortVersionString），读取失败返回空串 */
- (NSString *)appShortVersion {
    NSString *version = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    return version ?: @"";
}

/** 拆出 name/version 并设置到 Core，作为所有外发 SIP 请求（REGISTER/MESSAGE/INVITE 等）的 User-Agent 头 */
- (void)applyUserAgent:(NSString *)userAgent {
    if (self.core == NULL || userAgent.length == 0) {
        return;
    }
    NSRange index = [userAgent rangeOfString:@"/"];
    NSString *name = index.location == NSNotFound ? userAgent : [userAgent substringToIndex:index.location];
    NSString *version = index.location == NSNotFound ? @"" : [userAgent substringFromIndex:index.location + index.length];
    NSLog(@"[YzmLinphoneModule] SIP User-Agent: %@", userAgent);
    linphone_core_set_user_agent(self.core, name.UTF8String, version.UTF8String);
}

/** 删除全部账号与认证信息 */
- (void)deleteHandle {
    LinphoneCore *core = self.core;
    if (core) {
        LinphoneAccount *account = linphone_core_get_default_account(core);
        if (account) {
            linphone_core_remove_account(core, account);
        }
        linphone_core_clear_accounts(core);
        linphone_core_clear_all_auth_info(core);
    }
}

/** B10：停止并释放 Core，重置注册状态 */
- (void)destroyCore {
    if (self.core) {
        @try {
            linphone_core_stop(self.core);
        } @catch (NSException *exception) {
            NSLog(@"[YzmLinphoneModule] core stop 异常: %@", exception);
        }
        linphone_core_unref(self.core);
        self.core = NULL;
    }
    [YzmLinphoneDelegates resetCallbacks];
    self.registrationState = LinphoneRegistrationNone;
    self.lastRegistrationMessage = @"";
    // B6 配套：Core 直接停止后 Cleared 事件可能不发，主动把状态通知刷成"离线"
    [[YzmNotificationManager sharedInstance] updateStatusNotificationForState:LinphoneRegistrationCleared
                                                                          sip:[YzmPrefsUtil getString:@"reg_sip" defaultValue:@""]];
}

/**
 * A1 修复：通话类 JS 方法的统一前置校验。
 * 未登录（Core 未创建或注册未成功）时返回 NO，由模块层回调错误码。
 */
- (BOOL)ensureCoreReady {
    if (self.core == NULL || ![self isLogin]) {
        NSLog(@"[YzmLinphoneModule] 未登录或 SIP 未注册，拒绝本次操作");
        return NO;
    }
    return YES;
}

/**
 * 发起呼叫（参数：{ phone }），目标为 sip:{phone}@{domain}，媒体加密 None。
 * @return YES 表示呼叫已发起；NO 表示参数缺失/未登录/地址无效（A3 修复：逐项判空）
 */
- (BOOL)callHandle:(NSDictionary *)options {
    NSString *phone = [self stringFromOptions:options key:@"phone"];
    if (phone.length == 0 || self.core == NULL) {
        NSLog(@"[YzmLinphoneModule] call 参数缺失（phone 为空）或未登录");
        return NO;
    }
    LinphoneFactory *factory = linphone_factory_get();
    LinphoneAddress *address = linphone_factory_create_address(
        factory, [NSString stringWithFormat:@"sip:%@@%@", phone, self.domain].UTF8String);
    if (!address) {
        NSLog(@"[YzmLinphoneModule] call 创建呼叫地址失败: sip:%@@%@", phone, self.domain);
        return NO;
    }
    LinphoneCallParams *callParams = linphone_core_create_call_params(self.core, NULL);
    if (!callParams) {
        linphone_address_unref(address);
        NSLog(@"[YzmLinphoneModule] call 创建 CallParams 失败（当前无可用通话状态）");
        return NO;
    }
    linphone_call_params_set_media_encryption(callParams, LinphoneMediaEncryptionNone);
    LinphoneCall *newCall = linphone_core_invite_address_with_params(self.core, address, callParams);
    linphone_address_unref(address);
    if (!newCall) {
        NSLog(@"[YzmLinphoneModule] call 发起呼叫失败（Core 拒绝，可能处于不可呼叫状态）");
        return NO;
    }
    return YES;
}

/** 挂断当前通话（无当前通话时取第一个） */
- (void)hangUpHandle {
    LinphoneCore *core = self.core;
    if (core && linphone_core_get_calls_nb(core) != 0) {
        LinphoneCall *call = linphone_core_get_current_call(core);
        if (!call) {
            const bctbx_list_t *calls = linphone_core_get_calls(core);
            if (calls) {
                call = (LinphoneCall *)calls->data;
            }
        }
        if (call) {
            linphone_call_terminate(call);
        }
    }
}

/** 接听来电 */
- (void)answerHandle {
    LinphoneCore *core = self.core;
    LinphoneCall *call = core ? linphone_core_get_current_call(core) : NULL;
    if (call) {
        linphone_call_accept(call);
    }
}

/** 保持通话 */
- (void)pauseHandle {
    LinphoneCore *core = self.core;
    if (core && linphone_core_get_calls_nb(core) != 0) {
        LinphoneCall *call = linphone_core_get_current_call(core);
        if (!call) {
            const bctbx_list_t *calls = linphone_core_get_calls(core);
            if (calls) {
                call = (LinphoneCall *)calls->data;
            }
        }
        if (call) {
            LinphoneCallState state = linphone_call_get_state(call);
            if (state != LinphoneCallPaused && state != LinphoneCallPausing) {
                linphone_call_pause(call);
            }
        }
    }
}

/** 恢复通话 */
- (void)resumeHandle {
    LinphoneCore *core = self.core;
    if (core && linphone_core_get_calls_nb(core) != 0) {
        LinphoneCall *call = linphone_core_get_current_call(core);
        if (!call) {
            const bctbx_list_t *calls = linphone_core_get_calls(core);
            if (calls) {
                call = (LinphoneCall *)calls->data;
            }
        }
        if (call && linphone_call_get_state(call) != LinphoneCallResuming) {
            linphone_call_resume(call);
        }
    }
}

/** 麦克风静音开关（参数：{ enable }，缺省时切换当前状态） */
- (void)muteMicHandle:(NSDictionary *)options {
    LinphoneCore *core = self.core;
    if (!core) {
        return;
    }
    NSObject *value = options[@"enable"];
    BOOL enable;
    if (value == nil) {
        enable = !linphone_core_mic_enabled(core);
    } else if ([value isKindOfClass:[NSNumber class]]) {
        enable = [(NSNumber *)value boolValue];
    } else if ([value isKindOfClass:[NSString class]]) {
        enable = [(NSString *)value boolValue];
    } else {
        enable = NO;
    }
    linphone_core_enable_mic(core, enable ? TRUE : FALSE);
}

// ------------------------------------------------------------------
// 事件派发（对应 Android mUniSDKInstance.fireGlobalEventCallback）
// ------------------------------------------------------------------

- (void)dispatchEvent:(NSString *)event params:(NSDictionary *)params {
    void (^dispatcher)(NSString *, NSDictionary *) = self.eventDispatcher;
    if (dispatcher) {
        dispatcher(event, params ?: @{});
    }
}

- (NSString *)usernameOfAddress:(const LinphoneAddress *)address {
    NSString *username = address ? YzmStr(linphone_address_get_username(address)) : @"";
    return username;
}

- (NSDictionary *)callLogDict:(LinphoneCall *)call {
    LinphoneCallLog *log = call ? linphone_call_get_call_log(call) : NULL;
    if (!log) {
        return @{};
    }
    // C API 的 start_date 为 time_t，格式化为本地时间字符串（对齐 ObjC wrapper 的 NSString 语义）
    static NSDateFormatter *formatter = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [[NSDateFormatter alloc] init];
        formatter.dateFormat = @"yyyy-MM-dd HH:mm:ss";
    });
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:(NSTimeInterval)linphone_call_log_get_start_date(log)];
    return @{
        @"callId": YzmStr(linphone_call_log_get_call_id(log)),
        @"duration": @(linphone_call_log_get_duration(log)),
        @"remoteAddress": [self usernameOfAddress:linphone_call_log_get_remote_address(log)],
        @"localAddress": [self usernameOfAddress:linphone_call_log_get_local_address(log)],
        @"startDate": date ? [formatter stringFromDate:date] : @"",
        @"direction": @(linphone_call_log_get_dir(log))
    };
}

/** 事件入口：呼叫状态变化（对应 Android CoreListenerStub.onCallStateChanged） */
- (void)handleCallStateChanged:(LinphoneCall *)call
                          state:(LinphoneCallState)state
                        message:(NSString *)message {
    NSDictionary *params = @{
        @"state": @(state),
        @"message": message ?: @"",
        @"data": [self callLogDict:call]
    };
    NSLog(@"[YzmLinphoneModule] %@", message ?: @"");
    [self dispatchEvent:@"callStateChanged" params:params];
    id<YzmLinphoneListener> listener = self.listener;
    if (listener && [listener respondsToSelector:@selector(onCallStateChanged:call:state:message:)]) {
        [listener onCallStateChanged:self.core call:call state:state message:message ?: @""];
    }
}

/** 事件入口：全局状态变化（对应 Android CoreListenerStub.onGlobalStateChanged） */
- (void)handleGlobalStateChanged:(LinphoneGlobalState)state message:(NSString *)message {
    NSDictionary *params = @{
        @"state": @(state),
        @"message": message ?: @""
    };
    NSLog(@"[YzmLinphoneModule] %@", message ?: @"");
    [self dispatchEvent:@"globalStateChanged" params:params];
    id<YzmLinphoneListener> listener = self.listener;
    if (listener && [listener respondsToSelector:@selector(onGlobalStateChanged:state:message:)]) {
        [listener onGlobalStateChanged:self.core state:state message:message ?: @""];
    }
}

/** 事件入口：注册状态变化（对应 Android AccountListener.onRegistrationStateChanged） */
- (void)handleRegistrationStateChanged:(LinphoneAccount *)account
                                 state:(LinphoneRegistrationState)state
                               message:(NSString *)message {
    self.registrationState = state;
    // B9：记录最近一次注册消息，登录超时/失败时透传给 JS
    self.lastRegistrationMessage = message ?: @"";
    NSDictionary *params = @{
        @"state": @(state),
        @"message": message ?: @""
    };
    NSLog(@"[YzmLinphoneModule] %@", message ?: @"");
    [self dispatchEvent:@"registrationStateChanged" params:params];
    id<YzmLinphoneListener> listener = self.listener;
    if (listener && [listener respondsToSelector:@selector(onRegistrationStateChanged:state:message:)]) {
        [listener onRegistrationStateChanged:account state:state message:message ?: @""];
    }
}

// ------------------------------------------------------------------
// B9：轮询注册结果（与 Android waitRegistrationResult 行为一致）
// ------------------------------------------------------------------

- (void)waitRegistrationResult:(YzmJSCallback)callback {
    if (!callback) {
        return;
    }
    __block BOOL done = NO;
    __weak typeof(self) weakSelf = self;
    CFAbsoluteTime deadline = CFAbsoluteTimeGetCurrent() + 10.0;
    __block void (^pollBlock)(void);
    void (^pollHolder)(void) = [^{
        if (done) {
            return;
        }
        typeof(weakSelf) strongSelf = weakSelf;
        LinphoneRegistrationState state = strongSelf ? strongSelf.registrationState : LinphoneRegistrationNone;
        if (state == LinphoneRegistrationOk) {
            done = YES;
            callback(@{ @"code": @(0), @"msg": @"success" });
            return;
        }
        if (state == LinphoneRegistrationFailed) {
            done = YES;
            NSString *msg = strongSelf.lastRegistrationMessage;
            callback(@{ @"code": @(-2), @"msg": msg.length == 0 ? @"registration failed" : msg });
            return;
        }
        if (CFAbsoluteTimeGetCurrent() >= deadline) {
            done = YES;
            NSString *msg = strongSelf.lastRegistrationMessage;
            NSString *suffix = msg.length == 0 ? @"" : [NSString stringWithFormat:@": %@", msg];
            callback(@{ @"code": @(-3), @"msg": [NSString stringWithFormat:@"register timeout%@", suffix] });
            return;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), pollBlock);
    } copy];
    pollBlock = pollHolder;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), pollBlock);
}

// ------------------------------------------------------------------
// B8：网络可达性（对应 Android YzmLinphoneModule.onNetworkAvailable/onNetworkLost）
// ------------------------------------------------------------------

+ (void)onNetworkAvailable {
    [[YzmLinphoneManager sharedInstance] triggerReRegister];
}

+ (void)onNetworkLost {
    LinphoneCore *core = [YzmLinphoneManager sharedInstance].core;
    if (!core) {
        return;
    }
    NSLog(@"[YzmLinphoneModule] 网络断开，已标记网络不可达");
    linphone_core_set_network_reachable(core, FALSE);
}

/** 网络恢复：强制 Core 立即重建连接并重新注册 */
- (void)triggerReRegister {
    LinphoneCore *core = self.core;
    if (!core) {
        return;
    }
    NSLog(@"[YzmLinphoneModule] 网络恢复，已触发重新注册");
    linphone_core_set_network_reachable(core, FALSE);
    linphone_core_set_network_reachable(core, TRUE);
    linphone_core_refresh_registers(core);
}

@end
