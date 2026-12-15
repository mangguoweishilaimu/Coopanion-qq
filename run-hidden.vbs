Set fso = CreateObject("Scripting.FileSystemObject")
Set sh = CreateObject("WScript.Shell")
scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)
cmdFile = fso.BuildPath(scriptDir, "run-snowluma.cmd")
' Quote the cmd path exactly once for cmd.exe's /c parsing.
sh.Run """cmd.exe"" /c """ & cmdFile & """", 0, False
