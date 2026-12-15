# Coopanion-qq
Coopanion × QQ Bridge 是一个 Windows 轻量守护工具，用于让 Coopanion 桌宠启动后自动接通 QQ。它由计划任务每分钟静默检查：检测到 Coopanion 在运行且 SnowLuma 协议端未启动时自动拉起进程，并通过 WebUI 接口注入已登录的 QQNT，使 OneBot v11 WebSocket 就绪；Coopanion 关闭两分钟后自动回收，不常驻不闪窗。项目包含密钥分离配置、无窗口 VBS 启动器和完整 README，记录了低完整性进程、计划任务重复触发、PowerShell 5.1 编码、VBS 引号转义等实战踩坑，适合作为 Windows 自动化与进程守护的参考项目。
