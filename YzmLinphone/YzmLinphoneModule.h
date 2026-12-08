//
//  YzmLinphoneModule.h
//  YzmLinphone
//
//  uni-app 原生模块（iOS 版，与 Android 插件 com.yzm.linphone.YzmLinphoneModule 对等）。
//
//  对 JS 层导出的方法（与 ycm-agent-app/src/services/sip/SipUtil.js 调用一致）：
//  login / logout / call / hangUp / answer / pause / resume / muteMic /
//  callPermissions / checkOp
//
//  全局事件（uni.$on 监听）：
//  callStateChanged / registrationStateChanged / globalStateChanged
//
//  login 参数：{ username, password, host, port }，SIP 传输固定 UDP，
//  注册有效期 300 秒。code=0 成功，code=-2 注册失败，code=-3 超时。
//

#import <Foundation/Foundation.h>
#import <DCUniMP/DCUniModule.h>

NS_ASSUME_NONNULL_BEGIN

@interface YzmLinphoneModule : DCUniModule

@end

NS_ASSUME_NONNULL_END
