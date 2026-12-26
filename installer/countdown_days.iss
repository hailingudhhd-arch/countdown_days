; Inno Setup 6 script for the Windows release package.
#define MyAppName "倒数日"
#ifndef MyAppVersion
#define MyAppVersion "0.1.2"
#endif
#define MyAppPublisher "倒数日"
#define MyAppExeName "countdown_days.exe"

[Setup]
AppId={{6A4A4EAB-5E61-4BFD-80E6-56C3B9ED2F87}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\倒数日
DefaultGroupName=倒数日
DisableProgramGroupPage=yes
OutputDir=..\outputs\installer
OutputBaseFilename=倒数日-安装包
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
; OGG resources are already compressed. max avoids ultra64's excessive
; installer memory usage on 8 GB Windows systems with negligible size loss.
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "chinesesimplified"; MessagesFile: ".\ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式"; GroupDescription: "附加图标："; Flags: unchecked

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\倒数日"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\倒数日"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "安装完成后启动倒数日"; Flags: nowait postinstall skipifsilent
