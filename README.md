# Replay

Replay 是 iPhone、iPad 和 Mac 的屏幕回放工具。开始缓冲后，可以切到 Safari、X 或其他 App。回来点 **保存并回看**，Replay 会把最近最多 15 秒的画面保存为 MP4 并打开播放器。

## 源码许可

本仓库公开 Replay v0.3.0 的源码，供个人非商业自用。个人可以下载源码、为自用而修改、编译和安装。商用、向他人分发源码或安装包、重新上架应用商店均需版权方事先书面授权，免费上架也适用。GitHub 站内查看和 Fork 适用 GitHub 的平台条款。详见 [LICENSE](LICENSE)。

## 使用

1. 在 Replay 点 **开始缓冲**，按系统提示选择整个屏幕。Mac 也支持只捕捉一个窗口。
2. 切到要使用的 App。页面刷新或画面消失后，尽快回到 Replay 点 **保存并回看**。在 Mac 上，也可以从菜单栏的 Replay 图标点 **立即回看**，保存后会自动打开播放器。
3. 在播放器拖动进度条找之前的画面。已保存片段留在 Replay 里，可以播放、分享或删除。
4. 批量清理时，在 **已保存** 点 **选择**，勾选要删除的片段或点 **全选**，再点 **删除所选** 并确认。

缓冲由系统保存在内存里。保存片段后会继续缓冲，点 **停止缓冲** 会结束本次捕捉。开始后不足 15 秒时，保存的是已经取得的画面。第一版保存视频画面，片段存放在本机。

## 构建

需要 Xcode 27 或更新版本。打开 `Replay.xcodeproj`，选择 `Replay` scheme。Mac 需要 macOS 27 或更新版本。iPhone 和 iPad 需要 iOS 27 或 iPadOS 27 以上的真机，在 Xcode 的 Signing & Capabilities 里选择自己的开发团队，再选择已配对的设备运行。模拟器可以预览界面。 如果 Xcode 提示 Bundle Identifier 已被占用，可以在 Signing & Capabilities 中改用你自己的标识。

使用 ScreenCaptureKit 系统选取器和 `SCClipBufferingOutput`。iPhone、iPad 的 Info.plist 包含 `screen-capture` 后台模式。iPadOS 27.3 的本机验证使用 Xcode 普通开发签名，实测从 Replay 切到「设置」后，导出的视频包含「设置」画面。

- [Apple 的 iOS 屏幕捕捉示例](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-on-ios)
- [Apple 的滚动缓冲与导出接口](https://developer.apple.com/documentation/screencapturekit/scclipbufferingoutput)
