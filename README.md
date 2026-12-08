# yzm-linphonesdk iOS 插件源码工程

> 本工程为 `yzm-linphonesdk` uni-app 原生插件的 **iOS 端源码**，与 Android 端源码工程
> （`yzm-linphonesdk-src`，linphone SDK 5.1.73）功能完全对等：JS API、回调码、全局事件名
> 保持一致，JS 业务层（SipUtil.js）无需按平台区分调用。
> linphone SDK：iOS 端使用 **5.1.73** 的 `linphone-sdk` Apple 二进制发行包。
> 注意：linphone-sdk 5.x 已移除 Objective-C wrapper（`LinphoneCore/LinphoneFactory` 等类），
> 因此 iOS 端源码直接使用 **C API**（`linphone.framework`），与 Android 端
> `linphone-sdk-android-5.1.73.aar` 的 JNI/C 层同源，枚举值与行为完全一致。

## 与 Android 插件的对应关系

| Android 组件 | iOS 组件 | 说明 |
|---|---|---|
| `YzmLinphoneModule` | `YzmLinphoneModule`（DCUniModule 子类） | JS API 入口，方法/参数/回调码一致 |
| `registerHandle` 等内部逻辑 | `YzmLinphoneManager` | Core 生命周期与呼叫控制 |
| `CoreListenerStub / AccountListener / CallListenerStub` | `YzmLinphoneDelegates`（LinphoneCoreCbs / LinphoneAccountCbs C 回调接线） | linphone 回调适配 |
| `SampleService` | `YzmNotificationManager` + `YzmNetworkMonitor` | 状态/来电通知、写 Prefs、网络监听触发重注册 |
| `KeepAliveManager`（静音 mp3 + 看门狗） | `YzmKeepAliveManager`（内存生成静音 WAV + 后台任务 + 看门狗） | 静音音频保活 |
| `PrefsUtil`（sample_data） | `YzmPrefsUtil`（NSUserDefaults suiteName=sample_data） | key 完全一致 |
| `YzmLinphoneListener` | `YzmLinphoneListener`（协议） | 服务层监听接口 |
| `YzmAppHooks`（空实现） | 无（iOS hooksClass 留空） | — |

### 全局事件（uni.$on 监听，与 Android 一致）

- `callStateChanged`：`{ state, message, data }`（`data` 为通话日志字典：callId/duration/remoteAddress/localAddress/startDate/direction）
- `registrationStateChanged`：`{ state, message }`
- `globalStateChanged`：`{ state, message }`

枚举数值与 Android `toInt()` 一致（linphone C 枚举原值），如注册状态 `None=0/Progressing=1/Ok=2/Cleared=3/Failed=4`。

## 工程结构

```
yzm-linphonesdk-ios-src/
├── README.md
├── YzmLinphone/                          # 插件源码（编译产物：YzmLinphone.framework）
│   ├── Info.plist
│   ├── YzmLinphone.h                     # umbrella header
│   ├── YzmLinphoneModule.h/.m            # uni-app 模块（JS API 入口）
│   ├── YzmLinphoneManager.h/.m           # Linphone Core 管理器
│   ├── YzmLinphoneDelegates.h/.m         # linphone C API 回调接线（CoreCbs/AccountCbs）
│   ├── YzmLinphoneListener.h             # 服务层监听协议
│   ├── YzmKeepAliveManager.h/.m          # 静音音频保活 + 看门狗
│   ├── YzmNotificationManager.h/.m       # 状态/来电本地通知 + 来电铃声
│   ├── YzmNetworkMonitor.h/.m            # NWPathMonitor 网络监听 → 触发重注册
│   └── YzmPrefsUtil.h/.m                 # NSUserDefaults 工具
└── nativeplugins/yzm-linphonesdk/
    ├── package.json                      # 插件包配置（android + ios 双端）
    ├── android/                          # 放置 Android 端 aar（与现有一致）
    │   ├── yzmlinphonesdk-release.aar
    │   └── linphone-sdk-android-5.1.73.aar
    └── ios/                              # 放置 iOS 端编译产物（见下文"插件包"）
```

## 编译前准备（必须在 Mac 上进行）

1. **linphone-sdk iOS**：下载 **5.1.73** 版本的 Apple 二进制包（C API，含小写 `linphone.framework`）。
   官方直链（已验证可用）：
   `https://download.linphone.org/releases/ios/linphone-sdk-ios-5.1.73.zip`
   > 注意：linphone-sdk 5.0 起移除了 ObjC wrapper（`LinphoneCore/LinphoneFactory` 等类），
   > **任何 5.x 的 Apple 包里都没有 ObjC 封装框架**；本插件源码已改用 C API，
   > 务必使用 5.1.x（与 Android 端 5.1.73 对齐）。
2. **DCloud iOS 离线 SDK**：下载对应 HBuilderX 版本的 **App 离线 SDK（iOS）**，
   取其中的 `DCUniMP`（或 DCUniPluginDemo 工程模板），插件依赖其中的
   `DCUniModule.h / DCUniMPDefinition.h / UniJSCallback / UNI_EXPORT_METHOD` 等定义。

## 编译步骤

1. 用 Xcode 打开 DCloud 的 **DCUniPluginDemo** 工程（uni-app iOS 插件标准开发模板）；
2. 将本工程 `YzmLinphone/` 下所有源文件添加进工程，新建 target
   `YzmLinphone.framework`（Framework，Objective-C）；
3. 将 `linphone.framework`（5.1.73 包内 `linphone-sdk/apple-darwin/Frameworks/` 下的真机 slice）拖入并 Embed & Sign，Framework Search Paths 指向其所在目录；
4. 链接系统框架：`AVFoundation / AudioToolbox / CoreTelephony / Network / UIKit / UserNotifications`；
5. Deployment Target ≥ 12.0，Build Settings → Mach-O Type 为动态库（framework）；
6. 编译得到 `YzmLinphone.framework`（真机 Release/Debug 均可，注意使用真机架构 arm64）。

## 插件包（提供给 uni-app 云打包）

```
nativeplugins/yzm-linphonesdk/
├── package.json                  # 已就绪（android + ios 双端配置）
├── android/
│   ├── yzmlinphonesdk-release.aar      # Android 端产物（已有）
│   └── linphone-sdk-android-5.1.73.aar
└── ios/
    ├── YzmLinphone.framework     # 【编译产物】插件 framework
    ├── linphone.framework        # 【需放置】linphone 5.1.73 iOS SDK（C API，小写目录名）
    └── ring.caf                  # 可选：来电铃声资源（无则仅通知声音提醒）
```

- 将编译好的 `YzmLinphone.framework` 与 `linphone.framework` 放入 `ios/` 目录；
- `ring.caf` 为可选铃声资源，同时需在 HBuilderX 工程对应插件目录下生效；
- 把整个 `nativeplugins/yzm-linphonesdk/` 目录放入 uni-app 工程
  （HBuilderX 自定义基座 / 云打包即会集成）。

### package.json ios 关键配置说明

| 字段 | 值 | 说明 |
|---|---|---|
| `plugins[].class` | `YzmLinphoneModule` | 模块类名 |
| `integrateType` | `framework` | framework 方式集成 |
| `frameworks` | YzmLinphone/Linphone + 系统框架 | 需链接的库 |
| `embedFrameworks` | linphone.framework | 动态库需 Embed |
| `privileges.backgroundModes` | `audio`, `voip` | 后台保活（静音音频）与 VoIP |
| `deploymentTarget` | 12.0 | NWPathMonitor / linphone 5.1 最低要求 |

## JS 层 API（与原 Android 插件 1.0.1 一致）

| 方法 | 参数 | 说明 |
|---|---|---|
| login | `{username, password, host, port}` | 注册 SIP 账号（UDP，expires 300s）并启动保活；code=0 成功 / -2 失败 / -3 超时 |
| logout | - | 注销并清理账号、停止保活 |
| call | `{phone}` | 呼叫 `sip:{phone}@{host}:{port}`，媒体加密 None |
| hangUp / answer / pause / resume | - | 挂断/接听/保持/恢复 |
| muteMic | `{enable?}` | 静音开关，缺省时切换 |
| callPermissions | - | 申请麦克风 + 本地通知权限 |
| checkOp | - | iOS 无悬浮窗权限概念，恒返回 true（同步导出） |

## iOS 与 Android 的平台差异（务必知悉）

1. **无前台服务/通知栏常驻**：iOS 无法常驻通知栏，改为"本地通知 + 后台任务"近似模拟；
   状态"在线/离线"通知只在状态切换瞬间弹出，不会常驻。
2. **后台保活上限**：仅靠 `UIBackgroundModes: audio` 的静音播放可延长后台时间，
   但 iOS 不保证无限后台。**生产环境强烈建议接入 PushKit VoIP Push + CallKit**：
   服务器向来电时发 VoIP Push 唤起 App（package.json 中 `voip` 后台模式已声明）。
3. **来电拉起**：Android 有亮屏/解锁/全屏 Intent 拉起应用；iOS 无法自行把 App 拉到前台，
   改为本地通知（横幅+声音+TimeSensitive）提醒，用户点击通知后由 JS 层
   `callStateChanged` 事件接管通话 UI。
4. **checkOp**：iOS 无悬浮窗权限，恒返回 true，保持 JS 兼容。
5. **宿主 App 必须配置**（云打包自定义基座 / 离线打包 manifest）：
   - `NSMicrophoneUsageDescription`（麦克风权限文案，缺失会直接崩溃）；
   - `UIBackgroundModes` 由插件 `privileges` 自动注入（audio/voip）。
6. **网络重注册**：`YzmNetworkMonitor` 监听网络变化后调用
   `setNetworkReachable(false→true) + refreshRegisters()`，与 Android B8 修复逻辑一致。

## 版本

- 1.0.1：与 Android 插件 1.0.1 对齐的首个 iOS 版本。
