# iOS 端插件产物目录

此目录存放编译产物，随 `nativeplugins/yzm-linphonesdk/` 一起提交给 uni-app 云打包：

| 文件 | 来源 | 必需 |
|---|---|---|
| `YzmLinphone.framework` | 本工程 `YzmLinphone/` 源码编译所得（`scripts/build_ios_framework.sh`，可在 GitHub Actions macOS runner 上编译） | 是 |
| `linphone.framework` | linphone-sdk 5.1.73 Apple 二进制发行包（C API，小写目录名，与 Android 端 5.1.73 版本对应） | 是 |
| `ring.caf` | 可选来电铃声资源（caf/mp3/wav/aiff，文件名固定为 ring） | 否 |

注意：
- `linphone.framework` 为动态库，已在 `package.json` 的 `embedFrameworks` 中声明；
- 真机包需使用 arm64 架构产物（5.1.73 包内真机 slice 位于
  `linphone-sdk/apple-darwin/Frameworks/linphone.framework`）；
- linphone-sdk 5.x 无 ObjC wrapper，`linphone.framework` 内为 C API（`linphonecore.h` 等）。
