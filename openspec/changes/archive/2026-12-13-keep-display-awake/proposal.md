# Proposal

## Why

演示或阅读时，用户可能长时间不操作鼠标和键盘。Invoker 需要提供一个随手可关的开关，让 Mac 在这段时间内保持桌面可见。

## What Changes

- 在 Invoker 菜单栏右键菜单中加入「屏幕常亮」，开启时显示勾选。通过键盘或辅助功能打开的菜单提供同一个开关。
- 开启后防止空闲熄屏和屏保触发的自动锁屏，主动锁屏仍可正常使用。
- 每次启动默认关闭。手动关闭或退出 Invoker 时，交还空闲行为给 macOS。

## Capabilities

### New Capabilities

- `display-awake` 管理当前 Invoker 会话内的屏幕常亮及其空闲锁屏行为。

### Modified Capabilities

## Impact

- 涉及 `Sources/Shell/StatusBar/` 的菜单、macOS 电源管理接口和 `AppDelegate` 已有的退出清理路径。
- 通过 macOS 实机的空闲超时和主动锁屏场景验收。
