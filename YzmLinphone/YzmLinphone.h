//
//  YzmLinphone.h
//  YzmLinphone
//
//  插件 umbrella header（编译为 YzmLinphone.framework 后供宿主集成）。
//

#import <Foundation/Foundation.h>

//! Project version number for YzmLinphone.
FOUNDATION_EXPORT double YzmLinphoneVersionNumber;

//! Project version string for YzmLinphone.
FOUNDATION_EXPORT const unsigned char YzmLinphoneVersionString[];

#import "YzmLinphoneModule.h"
#import "YzmLinphoneManager.h"
#import "YzmLinphoneDelegates.h"
#import "YzmLinphoneListener.h"
#import "YzmKeepAliveManager.h"
#import "YzmNotificationManager.h"
#import "YzmNetworkMonitor.h"
#import "YzmPrefsUtil.h"
