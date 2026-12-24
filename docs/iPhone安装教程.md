# 云海记事本 iPhone 版安装教程

不需要懂技术，照着做就行，第一次大约需要 20 分钟。

## 先看这几点

- 这个 App 没有上架 App Store，要用一台电脑（Mac 或 Windows）帮忙安装。安装工具是免费的开源软件 [iloader](https://github.com/nab138/iloader)，它不是本项目开发的。
- 需要 iOS 17 或更高版本。目前只在 iOS 27.3 上测试过。
- 用免费的 Apple ID 安装，**7 天后 App 会打不开**，用同样的方法重新装一次即可。这是苹果的限制，所有这样安装的 App 都一样。
- 用免费的 Apple ID，一台 iPhone 上最多同时有 3 个这样安装的 App。
- iloader 需要登录 Apple ID，用来给 App 签名。如果不放心，可以专门注册一个新的 Apple ID 来用，不必是手机上登录的那个。

## 准备

1. 一台电脑，和一根能传数据的 iPhone 数据线。
2. 在电脑上下载安装 iloader。请只从官方渠道下载：[iloader.app](https://iloader.app) 或它的 [GitHub 下载页](https://github.com/nab138/iloader/releases)。
   - Mac：下载文件名以 `.dmg` 结尾的那个。
   - Windows：下载 Windows 版，并先安装苹果的 [iTunes](https://apple.co/ms)，否则电脑认不出手机。
3. 在[本项目的下载页](https://github.com/silentjiang/yunhai-notepad/releases/latest)下载 `yunhai-notepad-ios.ipa`，保存在电脑上，不用打开它。

## 安装

1. 用数据线把 iPhone 连到电脑，解锁手机。手机问「要信任此电脑吗？」时，点「信任」并输入锁屏密码。
2. 打开 iloader，登录 Apple ID。如果要求输入验证码，填苹果发到你设备上的 6 位数字。
3. 在「iDevice」里选中你的 iPhone。没看到就点「刷新」。
4. 点「导入 IPA」，选刚才下载的 `yunhai-notepad-ios.ipa`，等它显示完成。这期间手机保持解锁、亮屏，不要拔线。

## 第一次打开

第一次打开前，手机上通常还要做两件事：

1. **信任开发者**：打开「设置 → 通用 → VPN 与设备管理」，点你的 Apple ID，再点「信任」。如果出现「允许并重新启动」，就点它。
2. **打开开发者模式**：打开「设置 → 隐私与安全性」，滑到最下面，打开「开发者模式」，按提示重启。重启后解锁手机，再确认一次打开。

然后回到桌面，打开「云海记事本」。

## 7 天后打不开了怎么办

连上电脑，用 iloader 再「导入 IPA」一次，用同一个 Apple ID，直接覆盖安装。**不要先删除 App**，否则没有存成文件的内容会丢失。重要的内容请随时用「文件 → 保存」存成 txt 文件。

## 常见问题

- **iloader 找不到手机**：确认手机已解锁、点过「信任」，换一根数据线或 USB 口再试。Windows 请确认装了 iTunes。
- **提示 App 数量超过限制**：先从手机上删掉一个用同样方法安装的 App。
- **登录失败**：在 iloader 的设置里重置 Anisette 状态，再登录一次。
- **找不到「开发者模式」**：先完成安装，它才会出现在设置里。
- **iloader 的其他问题**：请到 [iloader 的项目页](https://github.com/nab138/iloader/issues)反馈。

iloader 是第三方工具，与本项目无关，使用前请自行判断。
