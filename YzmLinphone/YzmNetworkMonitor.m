//
//  YzmNetworkMonitor.m
//  YzmLinphone
//

#import "YzmNetworkMonitor.h"

#import "YzmLinphoneManager.h"

#import <Network/Network.h>

static NWPathMonitor *_monitor = nil;
static dispatch_once_t _startOnceToken;

@implementation YzmNetworkMonitor

+ (void)start {
    if (_monitor) {
        return;
    }
    _monitor = [[NWPathMonitor alloc] init];
    _monitor.pathUpdateHandler = ^(NWPath *path) {
        if (path.status == NWPathStatusSatisfied) {
            NSLog(@"[NetworkMonitor] 系统网络恢复");
            [YzmLinphoneManager onNetworkAvailable];
        } else {
            NSLog(@"[NetworkMonitor] 系统网络断开");
            [YzmLinphoneManager onNetworkLost];
        }
    };
    [_monitor start];
    (void)_startOnceToken;
}

+ (void)stop {
    if (_monitor) {
        [_monitor cancel];
        _monitor = nil;
    }
}

@end
