' Abre la herramienta sin consola. Un .bat siempre muestra una ventana de cmd.
Option Explicit

Dim fso, shell, carpeta, raiz, powershell, script, argumentos, i

Set fso = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("Wscript.Shell")
carpeta = fso.GetParentFolderName(WScript.ScriptFullName)
raiz = shell.ExpandEnvironmentStrings("%SystemRoot%")
powershell = raiz & "\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
If Not fso.FileExists(powershell) Then
    powershell = raiz & "\System32\WindowsPowerShell\v1.0\powershell.exe"
End If
script = carpeta & "\MigracionPerfiles.ps1"
argumentos = "-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & script & """"

If WScript.Arguments.Count = 0 Then
    shell.Run """" & powershell & """ " & argumentos, 0, False
Else
    For i = 0 To WScript.Arguments.Count - 1
        argumentos = argumentos & " " & ArgSeguro(WScript.Arguments(i))
    Next
    shell.Run """" & powershell & """ " & argumentos, 1, False
End If

Function ArgSeguro(texto)
    ArgSeguro = """" & Replace(texto, """", """""") & """"
End Function
