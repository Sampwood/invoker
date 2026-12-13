# Design

## Context

`StatusBarController` 管理右键打开的 SwiftUI 菜单面板，以及键盘或辅助功能激活时打开的原生 `NSMenu`。右键面板的高度随菜单项数量计算，面板实例会跨多次打开复用。`AppDelegate` 在应用退出时已调用 `StatusBarController.stopMonitoring()`。

## Goals / Non-Goals

**Goals**

- 让两个菜单根据同一个进程内状态显示勾选，并复用一个切换动作。
- 将常亮请求绑定到应用生命周期。关闭开关和退出时使用同一清理路径。

**Non-Goals**

- 功能范围限于常规空闲计时。用户主动锁屏和系统强制休眠由 macOS 处理。

## Decisions

1. 以具名 IOKit 电源断言实现常亮。开启时调用 `IOPMAssertionCreateWithName`，请求 `kIOPMAssertionTypePreventUserIdleDisplaySleep`。`StatusBarController` 保存成功返回的断言 ID，并从该 ID 派生开关状态。关闭时调用 `IOPMAssertionRelease`，成功后清除 ID。退出清理也调用同一释放逻辑。用具名断言可读取系统返回的结果，并通过 `pmset -g assertions` 确认请求是否仍存在。[Apple IOKit 文档](https://developer.apple.com/documentation/iokit/kiopmassertiontypepreventuseridledisplaysleep)
2. 在现有菜单中添加「屏幕常亮」。右键面板每次展示时读取当前状态，原生菜单每次构建时用同一个状态设置勾选。两个入口委托给同一个切换动作。右键面板沿用按菜单项数量计算的高度。
3. 使用 `NSAlert` 提示切换失败。系统请求成功后再更新勾选，释放失败时保留断言 ID，供用户重试或退出时清理。

## Risks / Trade-offs

- 公共断言文档明确覆盖空闲熄屏。屏保有独立的启动和密码计时，因此实机验收要将屏保时间设得早于熄屏时间，先在关闭常亮时确认能复现锁屏，再在开启时验证桌面保持可见。若屏保仍启动，记录 macOS 版本、实际行为和断言状态，再确认实现方案后继续。[Apple 屏保设置](https://support.apple.com/en-euro/guide/mac-help/mchlp1227/27/mac/27) · [Apple 锁屏设置](https://support.apple.com/guide/mac-help/mh11784/mac)
