# 云海记事本

一个开源、免费、简洁的纯文本编辑器，有 Mac 版和 iPhone 版：打开 txt 时保留原来的编码和换行符，保存后可以在 Windows 上直接打开；新文件默认 UTF-8 + CRLF。

## 下载

到[下载页](https://github.com/silentjiang/yunhai-notepad/releases/latest)选择对应的文件：

| 设备 | 文件 | 系统要求 |
| --- | --- | --- |
| Mac | `yunhai-notepad-mac-arm64.zip` | macOS 14 或更高版本，仅支持 Apple 芯片（M 系列） |
| iPhone | `yunhai-notepad-ios.ipa` | iOS 17 或更高版本（目前只在 iOS 27.3 上测试过） |

## 安装

- **Mac**：解压后双击 `云海记事本.app`。App 没有开发者数字签名，第一次打开如果被系统拦截，请到「系统设置 → 隐私与安全性」点「仍要打开」。
- **iPhone**：没有上架 App Store，需要用电脑上的免费工具 iloader 安装。步骤见 **[iPhone 安装教程](docs/iPhone安装教程.md)**。

## 功能

- 标签页
- 查找、替换、转到指定行
- 插入时间/日期
- 字体、缩放
- 状态栏：行列、字符数、缩放、换行符、编码
- 支持 UTF-8、带有 BOM 的 UTF-8、UTF-16 LE / BE、ANSI；当前编码存不下某个字符时会先询问，不会悄悄丢字
- 打印，可设置页眉页脚
- Mac 版第一次打开时，会把自己设为 txt 的默认打开软件；系统可能会弹出确认，也可以随时在「设置」里恢复原来的软件
- Mac 版退出时会询问是否保存，再次打开是空白窗口，不会显示上次的文档；如果崩溃或被强制关闭，**未保存的内容会直接丢失**，请及时保存
- iPhone 版关闭标签页时会询问是否保存；划掉 App 或 App 在后台被系统关掉后，再次打开是空白页，**未保存的内容会直接丢失**，请先保存
- Mac 版另有多窗口、可关闭的自动换行；iPhone 版固定自动换行，可以直接打开和保存「文件」App 里的 txt

## 隐私

- 不收集任何数据。
- 只有在你点「使用必应搜索」时，才会用浏览器打开必应，搜索选中的文字。
- Mac 版默认不记录最近使用的文件，可以在「设置」里打开。
- 不备份未保存的内容，标签页也不会留到下次；旧版本留下的备份，会在新版第一次打开时清除。

## 自己编译

Mac 版需要 Xcode。如果编译失败，请先运行 `sudo xcode-select -s /Applications/Xcode.app`。在项目文件夹里运行：

```bash
./build.sh
```

会生成 `云海记事本.app`（本地 ad-hoc 签名）。

iPhone 版需要 Xcode 和 iOS 组件，代码在 `ios/`：

```bash
./scripts/package_ios.sh
```

会在项目旁边的 `云海记事本-发布` 文件夹里生成未签名的 `yunhai-notepad-ios.ipa`。

## 免责声明 / Disclaimer

**免责声明**

本软件为免费的开源工具，供个人学习与研究使用。

本软件是独立开发的，与微软公司（Microsoft）没有任何关联，也未获得其授权或认可。Windows、记事本（Notepad）等名称和商标归其各自权利人所有，文中提及仅为说明用途和兼容性。

使用者应自行备份重要文件，并在保存后核对内容。因使用本软件造成的文件损坏、内容丢失或格式变化，由使用者自行承担。

本软件按「现状」提供，不作任何明示或默示的保证。在适用法律允许的最大范围内，开发者不对使用本软件产生的任何直接或间接后果承担责任。使用本软件即表示你已阅读并同意本声明。

**Disclaimer**

This is free, open-source software intended for personal learning and research.

This software is developed independently. It is not affiliated with, authorized by, or endorsed by Microsoft Corporation. Windows, Notepad and other names and trademarks belong to their respective owners and are mentioned only to describe purpose and compatibility.

Users should back up important files and check their contents after saving. Users bear the risk of any file corruption, data loss or formatting changes resulting from the use of this software.

This software is provided "as is", without warranty of any kind, express or implied. To the maximum extent permitted by applicable law, the developer is not liable for any direct or indirect consequences arising from its use. By using this software, you acknowledge that you have read and agree to this disclaimer.

## 许可证

[MIT](LICENSE)
