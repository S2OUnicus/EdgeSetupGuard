[English](Readme.md) | [日本語](Readme.ja.md) | [中文](Readme.zh.md) | [한국어](Readme.kr.md) | [Español](Readme.sp.md)

# Edge Setup Guard

**日文名称：** Edge 自動セットアップ監視ガード  
**版本：** 1.0.0  
**作者：** [@S2OUnicus](https://github.com/S2OUnicus)

这是一个面向Windows 11的PowerShell工具，通过多个独立层阻止Edge浏览器被自动重新设置，并通过Watchdog持续重新应用用户选择的状态。项目还集成初始化、状态检查、单独解除、紧急修复以及无需浏览器的Chromium引导安装。

## 适用环境

- Windows 11
- Windows PowerShell 5.1或更高版本
- 修改系统设置时需要管理员权限
- 仅在选择AppLocker层时需要AppLocker cmdlet
- Firewall层使用Windows Defender Firewall cmdlet
- 仅Chromium下载功能需要互联网连接

主脚本以UTF-8 BOM和CRLF保存，以提高Windows PowerShell 5.1兼容性。

## 使用方法

### 首次运行前：`.ps1`执行策略

部分系统会在本项目启动之前阻止PowerShell脚本运行。这属于操作系统的脚本执行策略，并不代表本项目发生故障。

仅在当前PowerShell进程中临时允许：

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

解除下载文件的来源阻止标记：

```powershell
Unblock-File -LiteralPath ".\Edge-Install-Blocker.ps1"
```

仅本次以Bypass启动：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\Edge-Install-Blocker.ps1"
```

若`MachinePolicy`或`UserPolicy`由组织强制设置，Process范围可能无法覆盖。

主脚本在没有管理员权限时会显示正常UAC确认窗口，并在用户同意后以管理员权限重新启动自身。不会绕过UAC。

### 正常启动

```powershell
.\Edge-Install-Blocker.ps1
```

不带参数时打开交互式索引界面。

## 索引界面

1. 语言选择
2. 初始化
3. 一键阻止（最大配置）
4. 检查状态
5. 应用阻止规则
6. 解除阻止规则
7. 规则说明
8. 命令帮助
9. 安装Chromium
0. 退出

操作完成后会返回索引界面，除非选择退出。

### 语言

脚本菜单支持日语、英语、中文、韩语、法语、德语、西班牙语和僧伽罗语。初次运行时根据系统UI语言选择，无法识别时使用英语。选择结果会保存。

## 阻止结构

### 基础保护

执行“应用阻止规则”或“最大配置”时总会先应用基础层：

- 禁止Edge Updater的Stable安装策略
- 禁止Stable更新策略
- 对检测到的`msedge.exe`创建出站Firewall阻止规则
- 停止正在运行的Edge浏览器进程

### 四个可选规则

#### 1. AppLocker执行阻止（`EnableAppLockerBlock`）

使用AppLocker阻止Edge可执行文件路径。

v1.0.0安全措施：

- 检测到与本项目无关的既有AppLocker规则时拒绝自动修改
- 仅将本项目当前规则名和已知旧版规则名识别为项目规则
- 同时建立允许全部已签名打包应用的兼容规则
- 应用前检查打包应用兼容规则
- 应用前验证`cmd.exe`、传统PowerShell、`reg.exe`和Explorer等紧急恢复程序不会被拒绝
- 尽可能保存应用前的本地AppLocker基线

#### 2. 共享Updater严格阻止（`StrictSharedUpdaterBlock`）

停止并禁用检测到的Updater服务／计划任务，阻止Updater网络访问和更新端点，并停止定期更新检查。

**影响：** 也可能影响WebView2 Runtime及使用相同更新机制的应用。

#### 3. 接受共享Updater影响（`AcceptSharedUpdaterImpact`）

保存用户已接受上述影响的状态。没有该状态时不会启用严格阻止。该选项本身不执行阻止。

#### 4. 删除现有Edge（`AutoRemoveEdge`）

寻找本地`setup.exe`并尝试系统级删除。不同Windows配置下不保证成功。Watchdog会在该状态保持启用时继续尝试。

### 最大配置

最大配置启用基础保护、四项规则以及Watchdog。由于共享Updater严格阻止影响范围较大，请先阅读规则说明。

## Watchdog

除非指定`-NoWatchdog`，脚本会复制到：

```text
C:\ProgramData\S2O\EdgeInstallBlocker\
```

并以SYSTEM权限建立启动时和每小时执行的两个计划任务，只重新应用配置文件中已启用的状态。

## 解除规则

子界面支持多选：

1. `DisableAppLockerBlock`
2. `DisableStrictSharedUpdaterBlock`
3. `ForbidAcceptSharedUpdaterImpact`
4. `InstallEdge` — 打开Store中的Edge搜索／安装界面

撤回影响接受时，如果严格阻止仍处于启用状态，也会同时解除严格阻止。打开Store界面不会自动安装Edge。

## 初始化

初始化会解除项目规则，依据保存的基线尽可能恢复到阻止前状态，并移除Watchdog与当前配置。

**初始化不会自动安装Edge。**

若原始基线保存后出现新的Updater服务／任务，项目也会避免将其留在由本项目造成的禁用状态：新服务恢复为Manual，新任务重新启用。

## 状态检查

```powershell
.\Edge-Install-Blocker.ps1 -Mode Status
```

显示基础保护、AppLocker、严格阻止、影响接受、自动删除及Watchdog保存状态。

## Chromium引导安装

“安装Chromium”用于系统当前没有可用浏览器的情况。

来源：

```text
https://download-chromium.appspot.com/
```

脚本不打开系统浏览器，直接下载。

子菜单：

1. 下载、解压、创建快捷方式并运行
2. 仅下载
3. 指定路径
0. 返回

默认下载位置为当前用户Downloads，安装基础位置为Documents，最终放入`Documents\Chromium`并在桌面创建`Chromium.lnk`。已有`Chromium`目录会先移动到带时间戳的备份目录。

该来源提供开发前沿的原始Chromium快照，可能不稳定。Chromium本体不包含在本仓库或发布ZIP中，下载内容遵循其自身许可。

## 命令

### Mode

```text
-Mode Menu|Apply|Remove|Max|Initialize|Status|Explain|Help|Enforce
```

### Language

```text
-Language auto|en|ja|zh|ko|fr|de|es|si
```

### 应用参数

```text
-EnableAppLockerBlock
-StrictSharedUpdaterBlock
-AcceptSharedUpdaterImpact
-AutoRemoveEdge
-NoWatchdog
```

### 解除参数

```text
-DisableAppLockerBlock
-DisableStrictSharedUpdaterBlock
-ForbidAcceptSharedUpdaterImpact
-InstallEdge
```

### 常用示例

```powershell
.\Edge-Install-Blocker.ps1
.\Edge-Install-Blocker.ps1 -Mode Status
.\Edge-Install-Blocker.ps1 -Mode Max
.\Edge-Install-Blocker.ps1 -Mode Apply -EnableAppLockerBlock
.\Edge-Install-Blocker.ps1 -Mode Apply -StrictSharedUpdaterBlock -AcceptSharedUpdaterImpact
.\Edge-Install-Blocker.ps1 -Mode Remove -DisableAppLockerBlock
.\Edge-Install-Blocker.ps1 -Mode Initialize
```

## 运行数据

```text
C:\ProgramData\S2O\EdgeInstallBlocker\
```

包含基线、AppLocker基线、当前配置、Watchdog脚本副本及日志。

## 紧急处理

- **旧版使用AppLocker最大配置后，记事本、Store、计算器或部分PowerShell启动路径提示被系统管理员阻止：** [紧急处理0x01](Doc/Emergence/0x01.zh.md) — [自动修复BAT](Doc/Emergence/0x01-Fix.bat)

v1.0.0重新设计了AppLocker部分以防止该故障再次发生。

## 变更记录

[Changelog.md](Changelog.md) | [Changelog.ja.md](Changelog.ja.md)

## 许可证

本项目自制文件以**CC BY-SA 4.0**发布。参阅[LICENSE](LICENSE)和[LICENSE.ja](LICENSE.ja)。

下载的Chromium不属于本项目发布内容，也不适用本项目许可证。

## 作者

[@S2OUnicus](https://github.com/S2OUnicus)
