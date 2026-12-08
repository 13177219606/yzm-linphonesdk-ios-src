//
//  DCUniMPDefinition.h
//  YzmLinphone
//
//  兼容头文件：旧版 DCloud iOS 离线 SDK 通过 DCUniMP.xcframework 提供
//  DCUniMPDefinition.h；5.x 的 pod 化 SDK 已移除该头文件，但保留了
//  inc/DCUni 下的基础定义。本文件补齐插件源码依赖的类型定义。
//

#ifndef DCUniMPDefinition_h
#define DCUniMPDefinition_h

/**
 * JS 层异步方法回调。与旧版 DCUniMP.xcframework 中的定义保持一致：
 * 单参数 block，调用形式 callback(result)，result 为 NSDictionary。
 */
typedef void (^UniJSCallback)(id result);

#endif /* DCUniMPDefinition_h */
