#ifndef PayloadList
  #error Build this installer with scripts/package-windows-installer.py.
#endif

#if Flavor == "Universal"
  #define DisplayName "Lumivo"
#else
  #define DisplayName "Lumivo (" + Flavor + ")"
#endif
; AppVersion stays numeric (X.Y.Z, also used for folders); AppVersionLabel may add a
; pre-release tag such as 0.1.0-alpha for display.
#ifndef AppVersionLabel
  #define AppVersionLabel AppVersion
#endif
#define InstallId "Lumivo.Win64." + Flavor

[Setup]
AppId={#InstallId}
AppName={#DisplayName}
AppVersion={#AppVersionLabel}
AppPublisher=Lumivo contributors
AppPublisherURL=https://github.com/ro1h/Lumivo
AppSupportURL=https://github.com/ro1h/Lumivo/issues
AppUpdatesURL=https://github.com/ro1h/Lumivo/releases
DefaultDirName={localappdata}\Programs\{#DisplayName}
DefaultGroupName={#DisplayName}
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
#if Ver >= EncodeVer(7,0,0)
; Inno Setup 7+: build a native 64-bit setup program. 6.x builds a 32-bit one.
SetupArchitecture=x64
#endif
MinVersion=10.0.19041
SetupMutex=Lumivo.Windows.Setup
DisableWelcomePage=no
DisableDirPage=no
DisableProgramGroupPage=yes
UsePreviousTasks=yes
AllowRootDirectory=no
CloseApplications=no
RestartApplications=no
UninstallDisplayName={#DisplayName}
UninstallDisplayIcon={app}\Lumivo.exe
UninstallFilesDir={app}
SetupIconFile={#AppIcon}
WizardStyle=modern dark hidebevels
WizardBackImageFile={#BrandBackground}
WizardBackColor=#0B0D14
WizardImageFile={#BrandPanel}
WizardImageBackColor=#12151F
WizardSmallImageFile={#BrandIcon}
WizardSmallImageBackColor=#12151F
WizardSizePercent=118,112
Compression=lzma2/fast
SolidCompression=no
LZMANumBlockThreads=1
OutputDir={#OutputDir}
#ifdef OutputName
OutputBaseFilename={#OutputName}
#else
OutputBaseFilename=Lumivo-{#AppVersion}-{#Flavor}-win64-setup
#endif
VersionInfoVersion={#AppVersion}.0
VersionInfoProductName=Lumivo
VersionInfoDescription=Lumivo Setup
VersionInfoCompany=Lumivo contributors
#ifdef PublisherSigning
SignTool=publisher
SignedUninstaller=yes
SignedUninstallerDir={#OutputDir}
#endif

; Chinese translations are unofficial Inno Setup languages; include them when the
; compiler has them, so the script builds with a stock Inno Setup too.
#define HasZhCN FileExists(CompilerPath + "Languages\ChineseSimplified.isl")
#define HasZhTW FileExists(CompilerPath + "Languages\ChineseTraditional.isl")
[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
#if HasZhCN
Name: "zhcn"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"
#endif
#if HasZhTW
Name: "zhtw"; MessagesFile: "compiler:Languages\ChineseTraditional.isl"
#endif
Name: "ja"; MessagesFile: "compiler:Languages\Japanese.isl"
Name: "ko"; MessagesFile: "compiler:Languages\Korean.isl"
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"
Name: "de"; MessagesFile: "compiler:Languages\German.isl"
Name: "ptbr"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"
Name: "ru"; MessagesFile: "compiler:Languages\Russian.isl"

[CustomMessages]
en.CloseLumivo=Close the Lumivo instance in this folder and try again.
#if HasZhCN
zhcn.CloseLumivo=请先退出此目录中的 Lumivo，再重试。
#endif
en.SeparateFolder=Select a folder without another Lumivo installation or portable copy.
#if HasZhCN
zhcn.SeparateFolder=请选择未安装 Lumivo 且没有便携版的目录。
#endif
en.AlreadyInstalled=This edition is already installed at %1. Use that location, or uninstall it before choosing another.
#if HasZhCN
zhcn.AlreadyInstalled=此版本已安装在 %1。请使用原目录，或卸载后再更换安装位置。
#endif
en.UnsafeFolder=Select a local folder without symbolic links or junctions in its path.
#if HasZhCN
zhcn.UnsafeFolder=请选择路径中没有符号链接或目录连接的本地文件夹。
#endif
en.VersionWriteFailed=Lumivo could not save the active version. Check that the installation folder is writable.
#if HasZhCN
zhcn.VersionWriteFailed=Lumivo 无法保存当前版本。请检查安装目录是否可写。
#endif
en.InstalledVersion=The active installation already has a newer version of Lumivo.
#if HasZhCN
zhcn.InstalledVersion=当前安装目录已使用更新版本的 Lumivo。
#endif
#if HasZhTW
zhtw.CloseLumivo=請先結束此資料夾中的 Lumivo，再試一次。
#endif
#if HasZhTW
zhtw.SeparateFolder=請選擇沒有 Lumivo 安裝或可攜版的資料夾。
#endif
#if HasZhTW
zhtw.AlreadyInstalled=此版本已安裝在 %1。請使用原位置，或解除安裝後再選其他位置。
#endif
#if HasZhTW
zhtw.UnsafeFolder=請選擇路徑中沒有符號連結或目錄接合點的本機資料夾。
#endif
#if HasZhTW
zhtw.VersionWriteFailed=無法儲存目前的 Lumivo 版本。請確認安裝資料夾可寫入。
#endif
#if HasZhTW
zhtw.InstalledVersion=目前安裝的 Lumivo 版本較新。
#endif
ja.CloseLumivo=このフォルダーの Lumivo を終了してから、もう一度お試しください。
ja.SeparateFolder=別の Lumivo やポータブル版が入っていないフォルダーを選んでください。
ja.AlreadyInstalled=このエディションは %1 にインストールされています。同じ場所を使うか、先にアンインストールしてください。
ja.UnsafeFolder=シンボリックリンクやジャンクションを含まないローカルフォルダーを選んでください。
ja.VersionWriteFailed=使用する Lumivo のバージョンを保存できません。インストール先に書き込めるか確認してください。
ja.InstalledVersion=すでに新しいバージョンの Lumivo が使われています。
ko.CloseLumivo=이 폴더의 Lumivo를 종료한 뒤 다시 시도하세요.
ko.SeparateFolder=다른 Lumivo 또는 포터블 버전이 없는 폴더를 선택하세요.
ko.AlreadyInstalled=이 에디션은 %1에 설치되어 있습니다. 같은 위치를 사용하거나 먼저 제거하세요.
ko.UnsafeFolder=심볼릭 링크 또는 정션이 없는 로컬 폴더를 선택하세요.
ko.VersionWriteFailed=활성 Lumivo 버전을 저장할 수 없습니다. 설치 폴더에 쓰기 권한이 있는지 확인하세요.
ko.InstalledVersion=이미 더 새로운 Lumivo 버전이 설치되어 있습니다.
es.CloseLumivo=Cierra la instancia de Lumivo de esta carpeta y vuelve a intentarlo.
es.SeparateFolder=Elige una carpeta sin otra instalación ni una copia portátil de Lumivo.
es.AlreadyInstalled=Esta edición ya está instalada en %1. Usa esa carpeta o desinstálala primero.
es.UnsafeFolder=Elige una carpeta local sin enlaces simbólicos ni uniones de directorio en la ruta.
es.VersionWriteFailed=No se pudo guardar la versión activa de Lumivo. Comprueba que la carpeta permita escritura.
es.InstalledVersion=Ya hay una versión más reciente de Lumivo activa.
fr.CloseLumivo=Fermez l’instance de Lumivo de ce dossier, puis réessayez.
fr.SeparateFolder=Choisissez un dossier sans autre installation ni copie portable de Lumivo.
fr.AlreadyInstalled=Cette édition est déjà installée dans %1. Utilisez ce dossier ou désinstallez-la d’abord.
fr.UnsafeFolder=Choisissez un dossier local sans lien symbolique ni jonction dans le chemin.
fr.VersionWriteFailed=Impossible d’enregistrer la version active de Lumivo. Vérifiez les droits d’écriture du dossier.
fr.InstalledVersion=Une version plus récente de Lumivo est déjà active.
de.CloseLumivo=Beenden Sie die Lumivo-Instanz in diesem Ordner und versuchen Sie es erneut.
de.SeparateFolder=Wählen Sie einen Ordner ohne andere Lumivo-Installation oder portable Kopie.
de.AlreadyInstalled=Diese Edition ist bereits unter %1 installiert. Verwenden Sie diesen Ordner oder deinstallieren Sie sie zuerst.
de.UnsafeFolder=Wählen Sie einen lokalen Ordner ohne symbolische Links oder Verzeichnisknoten im Pfad.
de.VersionWriteFailed=Die aktive Lumivo-Version konnte nicht gespeichert werden. Prüfen Sie die Schreibrechte im Installationsordner.
de.InstalledVersion=Eine neuere Lumivo-Version ist bereits aktiv.
ptbr.CloseLumivo=Feche a instância do Lumivo nesta pasta e tente novamente.
ptbr.SeparateFolder=Selecione uma pasta sem outra instalação ou cópia portátil do Lumivo.
ptbr.AlreadyInstalled=Esta edição já está instalada em %1. Use essa pasta ou desinstale a edição antes de mudar.
ptbr.UnsafeFolder=Selecione uma pasta local sem links simbólicos ou junções no caminho.
ptbr.VersionWriteFailed=Não foi possível salvar a versão ativa do Lumivo. Verifique as permissões de gravação da pasta.
ptbr.InstalledVersion=Uma versão mais recente do Lumivo já está ativa.
ru.CloseLumivo=Закройте Lumivo из этой папки и попробуйте снова.
ru.SeparateFolder=Выберите папку без другой установки или переносной копии Lumivo.
ru.AlreadyInstalled=Эта редакция уже установлена в %1. Используйте эту папку или сначала удалите программу.
ru.UnsafeFolder=Выберите локальную папку без символических ссылок и точек соединения в пути.
ru.VersionWriteFailed=Не удалось сохранить активную версию Lumivo. Проверьте права на запись в папку установки.
ru.InstalledVersion=Уже используется более новая версия Lumivo.

[Messages]
en.WelcomeLabel2=This will install Lumivo {#AppVersionLabel} for your Windows account.%n%nYou can choose an installation folder and whether to add a desktop shortcut.
#if HasZhCN
zhcn.WelcomeLabel2=此向导将为当前 Windows 用户安装 Lumivo {#AppVersion}。%n%n你可以选择安装位置，以及是否创建桌面快捷方式。
#endif
#if HasZhTW
zhtw.WelcomeLabel2=此精靈將為目前的 Windows 使用者安裝 Lumivo {#AppVersion}。%n%n你可以選擇安裝位置，以及是否建立桌面捷徑。
#endif

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
#include PayloadList

[Icons]
Name: "{group}\Lumivo"; Filename: "{app}\Lumivo.exe"; WorkingDir: "{app}"
Name: "{group}\{cm:UninstallProgram,Lumivo}"; Filename: "{uninstallexe}"
Name: "{userdesktop}\{#DisplayName}"; Filename: "{app}\Lumivo.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\Lumivo.exe"; Description: "{cm:LaunchProgram,Lumivo}"; WorkingDir: "{app}"; Flags: nowait postinstall skipifsilent unchecked

[Code]
const
  UninstallKey = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{#InstallId}_is1';
  LoginRunKey = 'Software\Microsoft\Windows\CurrentVersion\Run';
  ReparsePoint = $400;
  MoveReplaceExisting = $1;
  MoveWriteThrough = $8;
  InstalledMarker = 'lumivo-installation.txt';
var
  PreviousVersion: String;
  ManagedInstall: Boolean;

function GetFileAttributes(Name: String): LongWord;
  external 'GetFileAttributesW@kernel32.dll stdcall';
function MoveFileEx(ExistingFile, NewFile: String; Flags: LongWord): Boolean;
  external 'MoveFileExW@kernel32.dll stdcall';

function LocalPath(const Path: String): String;
begin
  Result := Path;
  if Copy(Path, 1, 4) = '\\?\' then
    Delete(Result, 1, 4);
end;

function PlainPath(Path: String): Boolean;
var
  Parent: String;
  Attributes: LongWord;
begin
  Result := False;
  Path := LocalPath(Path);
  if Length(Path) < 3 then
    Exit;
  if (Path[2] <> ':') or (Path[3] <> '\') then
    Exit;
  repeat
    Attributes := GetFileAttributes(Path);
    if (Attributes <> $FFFFFFFF) and ((Attributes and ReparsePoint) <> 0) then
      Exit;
    Parent := ExtractFileDir(Path);
    if (Parent = '') or (CompareText(Parent, Path) = 0) then
      Break;
    Path := Parent;
  until False;
  Result := True;
end;

function SameFolder(Left, Right: String): Boolean;
begin
  Result := CompareText(RemoveBackslashUnlessRoot(LocalPath(Left)),
                        RemoveBackslashUnlessRoot(LocalPath(Right))) = 0;
end;

function HasOwnedMarker(const Root: String): Boolean;
var
  Data: AnsiString;
begin
  Result := LoadStringFromFile(AddBackslash(Root) + InstalledMarker, Data) and
            (Data = '{#InstallId}');
end;

function LumivoIsRunning(const Root: String): Boolean;
var
  LockFile: String;
  Data: AnsiString;
begin
  LockFile := AddBackslash(Root) + '.lumivo-running.lock';
  Result := FileExists(LockFile) and not LoadStringFromFile(LockFile, Data);
end;

function DestinationError(const Root: String): String;
var
  Registered, Folder: String;
  OwnsFolder: Boolean;
begin
  Result := CustomMessage('UnsafeFolder');
  if not (PlainPath(Root) and PlainPath(AddBackslash(Root) + 'app') and
     PlainPath(AddBackslash(Root) + 'rollback') and
     PlainPath(AddBackslash(Root) + 'versions') and
     PlainPath(AddBackslash(Root) + 'versions\{#AppVersion}') and
     PlainPath(AddBackslash(Root) + '.lumivo-update') and
     PlainPath(AddBackslash(Root) + 'current-version.txt') and
     PlainPath(AddBackslash(Root) + 'current-version.txt.new')) then
    Exit;
  OwnsFolder := RegQueryStringValue(HKCU64, UninstallKey, 'InstallLocation', Registered) and
                (Registered <> '') and DirExists(Registered);
  if OwnsFolder and not SameFolder(Root, Registered) then begin
    Result := FmtMessage(CustomMessage('AlreadyInstalled'), [Registered]);
    Exit;
  end;
  Folder := AddBackslash(Root);
  if (not OwnsFolder or not HasOwnedMarker(Root)) and
     (FileExists(Folder + 'Lumivo.exe') or FileExists(Folder + 'lumivo_qml_ui.exe') or
      FileExists(Folder + 'portable-package.txt') or FileExists(Folder + 'current-version.txt') or
      FileExists(Folder + InstalledMarker) or DirExists(Folder + 'app') or
      DirExists(Folder + 'rollback') or DirExists(Folder + 'versions') or
      DirExists(Folder + '.lumivo-update')) then begin
    Result := CustomMessage('SeparateFolder');
    Exit;
  end;
  if LumivoIsRunning(Root) then begin
    Result := CustomMessage('CloseLumivo');
    Exit;
  end;
  Result := '';
end;

function NextButtonClick(CurPageID: Integer): Boolean;
var
  Problem: String;
begin
  Result := True;
  if CurPageID <> wpSelectDir then
    Exit;
  Problem := DestinationError(WizardDirValue);
  if Problem <> '' then begin
    SuppressibleMsgBox(Problem, mbError, MB_OK, IDOK);
    Result := False;
  end;
end;

function PreviousInstalledVersion(const Root: String; var FolderName: String): String;
var
  Data: AnsiString;
  FirstLineEnd, Dash, I: Integer;
  BuildNumber: Int64;
begin
  Result := '';
  FolderName := '';
  if not LoadStringFromFile(AddBackslash(Root) + 'current-version.txt', Data) then
    Exit;
  FirstLineEnd := Pos(#10, Data);
  if (FirstLineEnd <= 1) or (FirstLineEnd > 32) then
    Exit;
  FolderName := Copy(Data, 1, FirstLineEnd - 1);
  for I := 1 to Length(FolderName) do
    if Pos(FolderName[I], '0123456789.-abcdef') = 0 then begin
      FolderName := '';
      Exit;
    end;
  Dash := Pos('-', FolderName);
  if Dash = 0 then
    Result := FolderName
  else
    Result := Copy(FolderName, 1, Dash - 1);
  if not StrToVersion(Result + '.0', BuildNumber) or
     not (FileExists(AddBackslash(Root) + 'app\lumivo_qml_ui.exe') or
          FileExists(AddBackslash(Root) + 'versions\' + FolderName + '\lumivo_qml_ui.exe')) then begin
    Result := '';
    FolderName := '';
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  VersionText: String;
  Current, Incoming: Int64;
begin
  Result := DestinationError(WizardDirValue);
  if Result <> '' then
    Exit;
  VersionText := PreviousInstalledVersion(WizardDirValue, PreviousVersion);
  if (VersionText <> '') and StrToVersion(VersionText + '.0', Current) and
     StrToVersion('{#AppVersion}.0', Incoming) and (ComparePackedVersion(Current, Incoming) > 0) then
    Result := CustomMessage('InstalledVersion');
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Root, ShadowDir, RollbackDir, StateFile, NewFile: String;
begin
  if CurStep <> ssPostInstall then
    Exit;
  Root := LocalPath(ExpandConstant('{app}'));
  { PortableLayout::activeVersionDirectory checks versions\<current>\ before app\.
    Remove any same-version legacy directory so it cannot shadow the new app\ install. }
  ShadowDir := Root + '\versions\{#AppVersion}';
  if DirExists(ShadowDir) and PlainPath(ShadowDir) then begin
    Log('Removing legacy versioned directory that would shadow app\: ' + ShadowDir);
    DelTree(ShadowDir, True, True, True);
  end;
  RollbackDir := Root + '\rollback';
  if DirExists(RollbackDir) and PlainPath(RollbackDir) then begin
    Log('Removing stale rollback directory after installer update: ' + RollbackDir);
    DelTree(RollbackDir, True, True, True);
  end;
  if PreviousVersion = '{#AppVersion}' then
    Exit;
  StateFile := ExpandConstant('{app}\current-version.txt');
  NewFile := StateFile + '.new';
  if not SaveStringToFile(NewFile, '{#AppVersion}' + #10 + PreviousVersion + #10, False) or
     not MoveFileEx(NewFile, StateFile, MoveReplaceExisting or MoveWriteThrough) then
    RaiseException(CustomMessage('VersionWriteFailed'));
end;

function InitializeUninstall: Boolean;
var
  Root, Registered: String;
begin
  Root := LocalPath(ExpandConstant('{app}'));
  Result := PlainPath(Root) and PlainPath(Root + '\app') and PlainPath(Root + '\rollback') and
            PlainPath(Root + '\versions') and PlainPath(Root + '\versions\{#AppVersion}');
  if not Result then begin
    SuppressibleMsgBox(CustomMessage('UnsafeFolder'), mbError, MB_OK, IDOK);
    Exit;
  end;
  ManagedInstall := HasOwnedMarker(Root) and
    RegQueryStringValue(HKCU64, UninstallKey, 'InstallLocation', Registered) and
    SameFolder(Root, Registered);
  Result := not LumivoIsRunning(Root);
  if not Result then
    SuppressibleMsgBox(CustomMessage('CloseLumivo'), mbError, MB_OK, IDOK);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Root, Command: String;
begin
  if (CurUninstallStep <> usPostUninstall) or not ManagedInstall then
    Exit;
  Root := LocalPath(ExpandConstant('{app}'));
  if not PlainPath(Root) then
    Exit;
  { Match only the startup command created for this folder. }
  if RegQueryStringValue(HKCU64, LoginRunKey, 'Lumivo', Command) and
     (CompareText(Command, '"' + AddBackslash(Root) + 'Lumivo.exe"') = 0) then begin
    if not RegDeleteValue(HKCU64, LoginRunKey, 'Lumivo') then
      Log('Could not remove the Lumivo login startup entry.');
  end;
  Log('Removing managed application versions and update cache.');
  DeleteFile(Root + '\current-version.txt');
  DeleteFile(Root + '\current-version.txt.new');
  DeleteFile(Root + '\.lumivo-running.lock');
  DelTree(Root + '\app', True, True, True);
  DelTree(Root + '\rollback', True, True, True);
  DelTree(Root + '\versions', True, True, True);
  DelTree(Root + '\.lumivo-update', True, True, True);
  RemoveDir(Root);
end;
