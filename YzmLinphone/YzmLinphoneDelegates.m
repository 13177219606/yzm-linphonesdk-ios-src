//
//  YzmLinphoneDelegates.m
//  YzmLinphone
//
//  linphone C API 回调接线实现。
//  回调由 linphone Core 内部线程触发，转交给 YzmLinphoneManager 的
//  事件入口方法（与原 ObjC wrapper 委托行为一致）。
//

#import "YzmLinphoneDelegates.h"
#import "YzmLinphoneManager.h"

/** C 字符串 → NSString（空安全） */
static NSString *YzmStr(const char *cstr) {
    return cstr ? @(cstr) : @"";
}

/** 保持 CoreCbs / AccountCbs 的引用（指针包装），reset 时统一 unref */
static NSMutableArray *g_coreCbsRefs = nil;
static NSMutableArray *g_accountCbsRefs = nil;

// ------------------------------------------------------------------
// C 回调实现（原型已在 5.1.x 头文件中核对）
// ------------------------------------------------------------------

static void yzm_call_state_changed(LinphoneCore *core,
                                   LinphoneCall *call,
                                   LinphoneCallState state,
                                   const char *message) {
    [[YzmLinphoneManager sharedInstance] handleCallStateChanged:call
                                                          state:state
                                                        message:YzmStr(message)];
}

static void yzm_global_state_changed(LinphoneCore *core,
                                     LinphoneGlobalState state,
                                     const char *message) {
    [[YzmLinphoneManager sharedInstance] handleGlobalStateChanged:state
                                                          message:YzmStr(message)];
}

static void yzm_registration_state_changed(LinphoneAccount *account,
                                           LinphoneRegistrationState state,
                                           const char *message) {
    [[YzmLinphoneManager sharedInstance] handleRegistrationStateChanged:account
                                                                  state:state
                                                                message:YzmStr(message)];
}

@implementation YzmLinphoneDelegates

+ (void)ensureStores {
    if (!g_coreCbsRefs) {
        g_coreCbsRefs = [NSMutableArray array];
    }
    if (!g_accountCbsRefs) {
        g_accountCbsRefs = [NSMutableArray array];
    }
}

+ (void)attachCoreCallbacks:(LinphoneCore *)core {
    if (!core) {
        return;
    }
    [self ensureStores];
    LinphoneFactory *factory = linphone_factory_get();
    LinphoneCoreCbs *cbs = linphone_factory_create_core_cbs(factory);
    linphone_core_cbs_set_call_state_changed(cbs, yzm_call_state_changed);
    linphone_core_cbs_set_global_state_changed(cbs, yzm_global_state_changed);
    linphone_core_add_callbacks(core, cbs);
    [g_coreCbsRefs addObject:[NSValue valueWithPointer:cbs]];
}

+ (void)attachAccountCallbacks:(LinphoneAccount *)account {
    if (!account) {
        return;
    }
    [self ensureStores];
    LinphoneFactory *factory = linphone_factory_get();
    LinphoneAccountCbs *cbs = linphone_factory_create_account_cbs(factory);
    linphone_account_cbs_set_registration_state_changed(cbs, yzm_registration_state_changed);
    linphone_account_add_callbacks(account, cbs);
    [g_accountCbsRefs addObject:[NSValue valueWithPointer:cbs]];
}

+ (void)resetCallbacks {
    for (NSValue *v in g_coreCbsRefs) {
        LinphoneCoreCbs *cbs = (LinphoneCoreCbs *)v.pointerValue;
        if (cbs) {
            linphone_core_cbs_unref(cbs);
        }
    }
    [g_coreCbsRefs removeAllObjects];
    for (NSValue *v in g_accountCbsRefs) {
        LinphoneAccountCbs *cbs = (LinphoneAccountCbs *)v.pointerValue;
        if (cbs) {
            linphone_account_cbs_unref(cbs);
        }
    }
    [g_accountCbsRefs removeAllObjects];
}

@end
