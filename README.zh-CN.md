# Coopanion × QQ Bridge

[English](README.md) | 简体中文

一个面向 Windows 的小型守护工具：让 **Coopanion 桌宠自动连上 QQ**——只在 Coopanion 真正运行时工作，不常驻、不打扰。

它解决一个具体问题：Coopanion 的 QQ 世界需要一个 [OneBot v11](https://github.com/botuniverse/onebot-11) 端点（正向 WebSocket，默认 `ws://127.0.0.1:3001`），而它只有在 SnowLuma 协议端启动并注入已登录的 QQNT 客户端后才存在。每次开机后都手动操作一遍太麻烦，而开机就启动协议端在 Coopanion 关闭时又白白占用资源。

## 工作方式

计划任务在登录时启动一次，之后每分钟运行 `bridge-check.vbs`；它**不创建控制台窗口**地调用 `bridge-check.ps1`。脚本按顺序检查：

| 情况 | 动作 |
|---|---|
| Coopanion 没在运行 | 什么都不做。如果已经连续 `idleMinutes`（默认 2 分钟）没运行，停掉 SnowLuma 并清理状态。 |
| Coopanion 在运行，SnowLuma 没起 | 隐藏启动 SnowLuma（`run-hidden.vbs`）。 |
| SnowLuma 起来了，但没有 QQ 账号在线 | 找到已登录的 `QQ.exe` 进程，通过 SnowLuma 的 WebUI API 注入。 |
| 一切正常 | 静默退出。 |

```
计划任务（每 1 分钟）
  └─ wscript.exe bridge-check.vbs        （GUI 子系统：无控制台闪窗）
       └─ powershell.exe -File bridge-check.ps1   （窗口样式 0）
            ├─ Coopanion 没运行？ ── 是 ─▶ 闲置 2 分钟后回收 SnowLuma
            ├─ SnowLuma 在运行？ ── 否 ─▶ wscript run-hidden.vbs
            └─ POST /api/login ─▶ GET /api/qq-list ─▶ POST /api/processes/{pid}/load
```

整个流程是幂等的：每次只处理当前缺失的那一步。

## 环境要求

- Windows 10 / 11
- Windows PowerShell 5.1（系统自带）
- [Coopanion](https://github.com/Pal-AI-Lab/Coopanion) 桌宠
- 已登录的 QQNT 客户端
- [SnowLuma](https://github.com/SnowLuma/SnowLuma) 运行时，解压到同一目录（`node.exe`、`index.mjs`、`client/`、`native/` 及启动文件）。这些是第三方二进制文件，**不提交到仓库**（见 `.gitignore`）。

## 文件说明

| 文件 | 作用 |
|---|---|
| `bridge-check.ps1` | 守护主逻辑。 |
| `bridge-check.vbs` | 无窗口启动器（由计划任务调用）。 |
| `run-hidden.vbs` / `run-snowluma.cmd` | 隐藏启动 SnowLuma 并带上所需环境变量。 |
| `secrets.json` | **你的**密码与配置（已 git 忽略）。参考 `secrets.example.json`。 |
| `secrets.example.json` | 模板，列出所有可选配置及默认值。 |
| `bridge-task.example.xml` | 计划任务模板。改两个占位符后导入。 |
| `bridge.log` | 运行日志（已 git 忽略）。 |

## 安装步骤

1. 把 SnowLuma 解压到本目录，使 `node.exe`、`index.mjs`、`run-snowluma.cmd`、`run-hidden.vbs` 与 `bridge-check.ps1` 同级。
2. 先打开一次 SnowLuma 的 WebUI（`http://127.0.0.1:5099`），用控制台打印的初始密码登录并修改密码，然后把新密码写进 `secrets.json`：

   ```json
   {
     "snowLumaPassword": "你的新密码"
   }
   ```

   同时在该 WebUI 的账号 OneBot 设置里**关闭 `#sl` 状态命令**（`statusCommand.enabled = false`），否则群成员可以触发绕过 Coopanion 起草-确认门的自动回复。再把该账号的 OneBot WS `accessToken` 复制出来——Coopanion 的 QQ「接入门」需要填同一个 token。
3. 在 Coopanion 的 WebUI → QQ → 接入门中设置：
   - WS 地址：`ws://127.0.0.1:3001`
   - Access Token：第 2 步里的 token
4. 导入计划任务：把 `bridge-task.example.xml` 里的 `<DOMAIN\USER>` 和两处路径改成你的，然后执行：

   ```cmd
   schtasks /create /tn "DSH-QQ-Bridge" /xml bridge-task.example.xml /f
   ```

5. 启动 Coopanion（并保持 QQ 已登录）。一分钟内脚本会启动 SnowLuma 并注入 QQ，可在 `bridge.log` 查看结果。

### SnowLuma 完整性说明

如果 SnowLuma 以**低完整性**进程运行，会看不到 QQ 客户端。这通常发生在文件通过受限的浏览器或沙箱下载之后。一次性修复文件完整性标签：

```powershell
icacls "C:\path\to\SnowLuma" /setintegritylevel "(OI)(CI)Medium" /T
```

## 配置（`secrets.json`）

除密码外全部可选，默认值见 `secrets.example.json`。

| 配置项 | 默认值 | 说明 |
|---|---|---|
| `snowLumaPassword` | —（必填） | SnowLuma WebUI 登录接口的密码。 |
| `snowLumaUrl` | `http://127.0.0.1:5099` | SnowLuma WebUI 基础地址。 |
| `triggerProcess` | `Coopanion` | 触发桥接的进程名。 |
| `snowLumaCommandLineHint` | `*SnowLuma*index.mjs*` | 用于在 `node.exe` 命令行中匹配 SnowLuma 的通配符。 |
| `startScript` | `run-hidden.vbs` | 启动 SnowLuma 使用的启动器。 |
| `idleMinutes` | `2` | Coopanion 关闭多少分钟后停掉 SnowLuma。 |
| `startTimeoutSeconds` | `60` | 等待 SnowLuma 出现的秒数。 |
| `loginTimeoutSeconds` | `60` | 等待 WebUI 登录的秒数。 |

## 设计笔记（开发中踩过的真实坑）

- **控制台闪窗**：直接把 `powershell.exe` 配进计划任务，即使加 `-WindowStyle Hidden` 也会先创建窗口再隐藏，屏幕上会闪一下。因此任务改为启动 `wscript.exe`（GUI 子系统程序），由它用窗口样式 `0` 调用 PowerShell。
- **计划任务的重复触发需要过去的起始时间**：`TimeTrigger` 的 `StartBoundary` 若在未来，重复规则要到那个时间后才开始。这里固定为 `2020-01-01`，使每分钟重复立即生效。
- **PowerShell 5.1 编码**：PS 5.1 会把无 BOM 的脚本按系统 ANSI 代码页读取，非 ASCII 注释可能吞掉下一行代码。本项目脚本保持纯 ASCII（或 UTF-8 带 BOM）。
- **`PSScriptRoot` 与工作目录**：脚本所有路径都从自身所在目录解析，不依赖计划任务的工作目录。
- **VBS 引号转义**：经 `cmd /c` 传递带引号路径时只需要一层引号；写成 `""""path""""` 会导致路径解析失败。
- **通配符开头的 `*`**：`node.exe` 的命令行以带引号的可执行路径开头，所以匹配要用 `*SnowLuma*index.mjs*`，而不是 `SnowLuma*index.mjs*`。
- **幂等与防重入**：每次只补缺失的环节；任务的 `MultipleInstancesPolicy` 设为 `IgnoreNew`，避免重叠运行导致重复启动 SnowLuma。

## 安全

- `secrets.json`、所有日志以及第三方 SnowLuma 运行时都已加入 git 忽略。
- 提交的脚本里没有任何密码、token、QQ 号或作者本机的路径。
- SnowLuma 是第三方项目，有其自己的许可（源码可见、非商业）；本仓库不再分发它。
