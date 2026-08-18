#requires -Version 5.1
<#
Edge Setup Guard
Version: 1.0.1
Author: @S2OUnicus
License: CC BY-SA 4.0

This file intentionally keeps system/product identifiers only where they are
required for functional commands, paths, policies, or protocol URIs.
#>

[CmdletBinding()]
param(
    [ValidateSet('Menu','Apply','Remove','Max','Initialize','Status','Explain','Help','Enforce')]
    [string]$Mode = 'Menu',

    [ValidateSet('auto','en','ja','zh','ko','fr','de','es','si')]
    [string]$Language = 'auto',

    [switch]$EnableAppLockerBlock,
    [switch]$StrictSharedUpdaterBlock,
    [switch]$AcceptSharedUpdaterImpact,
    [switch]$AutoRemoveEdge,

    [switch]$DisableAppLockerBlock,
    [switch]$DisableStrictSharedUpdaterBlock,
    [switch]$ForbidAcceptSharedUpdaterImpact,
    [switch]$InstallEdge,

    [switch]$NoWatchdog
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

# Preserve the script-level command arguments before entering any function.
# Inside a function, $PSBoundParameters would otherwise refer to that function only.
$Script:OriginalBoundParameters = @{}
foreach ($boundName in $PSBoundParameters.Keys) {
    $Script:OriginalBoundParameters[$boundName] = $PSBoundParameters[$boundName]
}

$ProjectTitle = 'Edge Setup Guard'
$ProjectTitleJa = 'Edge 自動セットアップ監視ガード'
$ProjectVersion = '1.0.1'
$RulePrefix = 'S2O Edge Setup Guard'
$LegacyRuleNames = @(
    'S2O Allow all EXE except explicit denies',
    'S2O Allow all EXE except explicit Edge deny',
    'S2O Block Microsoft Edge stable executable',
    'S2O Block Microsoft Edge',
    'S2O Block versioned Microsoft Edge executable',
    'S2O Allow all signed packaged apps'
)

$StableGuid = '{56EB18F8-B008-4CBD-B6D2-8C97FE7E9062}'
$PolicyPath = 'HKLM:\SOFTWARE\Policies\Microsoft\EdgeUpdate'
$InstallPolicyName = 'Install' + $StableGuid
$UpdatePolicyName = 'Update' + $StableGuid
$StrictPolicyNames = @(
    'AutoUpdateCheckPeriodMinutes',
    'UpdaterExperimentationAndConfigurationServiceControl'
)

$DataRoot = Join-Path $env:ProgramData 'S2O\EdgeInstallBlocker'
$BaselinePath = Join-Path $DataRoot 'baseline.json'
$AppLockerBaselinePath = Join-Path $DataRoot 'applocker-baseline.xml'
$ConfigPath = Join-Path $DataRoot 'config.json'
$DeployedScriptPath = Join-Path $DataRoot 'Edge-Install-Blocker.ps1'
$LogPath = Join-Path $DataRoot 'Edge-Install-Blocker.log'

$BrowserFirewallGroup = 'S2O Edge Browser Block'
$UpdaterFirewallGroup = 'S2O Edge Shared Updater Block'
$WatchdogStartupTask = 'S2O Edge Blocker Startup'
$WatchdogHourlyTask = 'S2O Edge Blocker Hourly'
$HostsBegin = '# BEGIN S2O EDGE UPDATE BLOCK'
$HostsEnd = '# END S2O EDGE UPDATE BLOCK'

$ChromiumSourceBase = 'https://download-chromium.appspot.com/'
$ChromiumDownloadX64 = 'https://download-chromium.appspot.com/dl/Win_x64?type=snapshots'
$ChromiumDownloadX86 = 'https://download-chromium.appspot.com/dl/Win?type=snapshots'

$Script:CurrentLanguage = 'en'

function Test-IsAdministrator {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }
    catch {
        return $false
    }
}

function Convert-ToQuotedArgument {
    param([Parameter(Mandatory=$true)][string]$Value)
    return '"' + ($Value -replace '"','\"') + '"'
}

function Invoke-SelfElevation {
    if (Test-IsAdministrator) {
        return
    }

    $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (-not (Test-Path -LiteralPath $psExe)) {
        throw 'Windows PowerShell executable was not found.'
    }

    $parts = @(
        '-NoProfile',
        '-ExecutionPolicy', 'Bypass',
        '-File', (Convert-ToQuotedArgument -Value $PSCommandPath)
    )

    foreach ($name in $Script:OriginalBoundParameters.Keys) {
        $value = $Script:OriginalBoundParameters[$name]

        if ($value -is [System.Management.Automation.SwitchParameter]) {
            if ($value.IsPresent) {
                $parts += '-' + $name
            }
        }
        elseif ($null -ne $value) {
            $parts += '-' + $name
            $parts += Convert-ToQuotedArgument -Value ([string]$value)
        }
    }

    $argumentLine = $parts -join ' '

    try {
        Start-Process `
            -FilePath $psExe `
            -Verb RunAs `
            -ArgumentList $argumentLine `
            -WorkingDirectory (Get-Location).Path | Out-Null
        exit 0
    }
    catch {
        Write-Host 'Administrator permission was not granted.' -ForegroundColor Red
        exit 5
    }
}

# UAC elevation is requested before any system-changing or menu logic runs.
Invoke-SelfElevation

function Ensure-DataRoot {
    if (-not (Test-Path -LiteralPath $DataRoot)) {
        New-Item -ItemType Directory -Path $DataRoot -Force | Out-Null
    }
}

function Get-SystemLanguage {
    try {
        $name = [System.Globalization.CultureInfo]::CurrentUICulture.Name.ToLowerInvariant()
    }
    catch {
        return 'en'
    }

    if ($name.StartsWith('ja')) { return 'ja' }
    if ($name.StartsWith('zh')) { return 'zh' }
    if ($name.StartsWith('ko')) { return 'ko' }
    if ($name.StartsWith('fr')) { return 'fr' }
    if ($name.StartsWith('de')) { return 'de' }
    if ($name.StartsWith('es')) { return 'es' }
    if ($name.StartsWith('si')) { return 'si' }
    return 'en'
}

$Strings = @{
    en = @{
        Title = 'Edge Setup Guard'
        Subtitle = 'Automatic setup blocking and persistent monitoring'
        MenuLanguage = 'Language'
        MenuInitialize = 'Initialize (remove all project blocking rules and restore the pre-block state)'
        MenuMax = 'Block all (maximum profile)'
        MenuStatus = 'Check status'
        MenuApply = 'Apply blocking rules'
        MenuRemove = 'Remove blocking rules'
        MenuExplain = 'Rule descriptions'
        MenuHelp = 'Command help'
        MenuChromium = 'Install Chromium'
        MenuExit = 'Exit'
        PromptSelect = 'Select'
        PromptMulti = 'Enter one or more numbers separated by commas, then press Enter'
        PromptContinue = 'Press Enter to return to the main menu'
        LanguageSaved = 'Language changed.'
        Initialized = 'Initialization completed. Edge was not installed automatically.'
        Applied = 'Selected blocking state was applied.'
        Removed = 'Selected blocking state was removed.'
        MaxApplied = 'Maximum profile was applied.'
        MaxPartial = 'The maximum profile could not be fully applied. Check Status and the warnings above.'
        AppLockerPreflightFailed = 'AppLocker safety preflight failed. The policy was not applied.'
        NeedImpact = 'Shared updater blocking requires impact acceptance. Select option 3 as well, or accept it beforehand.'
        ForeignAppLocker = 'Existing AppLocker rules not owned by this project were detected. AppLocker blocking was not changed.'
        AppLockerSafe = 'Safe AppLocker Edge execution block was applied.'
        AppLockerRemoved = 'Project AppLocker rules were removed.'
        Rule1 = 'AppLocker execution block (EnableAppLockerBlock)'
        Rule2 = 'Shared updater strict block (StrictSharedUpdaterBlock)'
        Rule3 = 'Accept shared-updater impact (AcceptSharedUpdaterImpact)'
        Rule4 = 'Automatic Edge removal attempt (AutoRemoveEdge)'
        Disable1 = 'Remove AppLocker execution block (DisableAppLockerBlock)'
        Disable2 = 'Remove shared updater strict block (DisableStrictSharedUpdaterBlock)'
        Disable3 = 'Withdraw shared-updater impact acceptance (ForbidAcceptSharedUpdaterImpact)'
        Disable4 = 'Open Store Edge install/search page (InstallEdge)'
        Desc1 = 'Blocks msedge.exe execution with AppLocker. The safe profile also allows all signed packaged apps so built-in packaged apps are not unintentionally blocked. Existing unrelated AppLocker policies are preserved and cause this option to refuse automatic application.'
        Desc2 = 'Disables the shared updater services/tasks and blocks its update traffic. This can affect other components that use the same updater.'
        Desc3 = 'Records explicit acknowledgement that the shared updater block can affect other components. Strict blocking cannot be enabled without this acknowledgement.'
        Desc4 = 'When Edge setup files are detected, attempts removal. The watchdog can repeat the attempt while this option stays enabled.'
        StatusHeader = 'Current status'
        BaseStatus = 'Base Edge blocking'
        AppLockerStatus = 'AppLocker block'
        StrictStatus = 'Shared updater strict block'
        AcceptStatus = 'Impact accepted'
        AutoRemoveStatus = 'Auto removal'
        WatchdogStatus = 'Watchdog'
        Enabled = 'Enabled'
        Disabled = 'Disabled'
        HelpIntro = 'Command-line mode can be used instead of the interactive menu.'
        Invalid = 'Invalid selection.'
        Error = 'Error'
        RestartRecommended = 'A Windows restart is recommended after AppLocker recovery or initialization.'
        ChromiumTitle = 'Chromium download / portable install'
        ChromiumRun = 'Download, extract, create shortcut, and run'
        ChromiumDownloadOnly = 'Download only'
        ChromiumPaths = 'Specify paths'
        ChromiumBack = 'Back'
        ChromiumCurrentDownload = 'Download folder'
        ChromiumCurrentInstall = 'Install base folder'
        ChromiumPromptDownload = 'Download folder (Enter keeps current value)'
        ChromiumPromptInstall = 'Install base folder (Enter keeps current value)'
        ChromiumPathsSaved = 'Chromium paths were updated.'
        ChromiumSource = 'Source'
        ChromiumWarning = 'This source provides the latest raw snapshot build and may be unstable.'
        ChromiumDownloading = 'Downloading the latest Chromium snapshot...'
        ChromiumDownloaded = 'Download completed'
        ChromiumExtracting = 'Extracting Chromium...'
        ChromiumInstalled = 'Chromium was installed as a portable folder'
        ChromiumShortcut = 'Desktop shortcut was created'
        ChromiumLaunching = 'Starting Chromium...'
        ChromiumArchitecture = 'Download platform'
        ChromiumInvalidZip = 'The downloaded file is not a valid ZIP archive.'
        ChromiumChromeMissing = 'chrome.exe was not found in the extracted archive.'
        ChromiumPathInvalid = 'The specified path could not be prepared.'
        ChromiumOldBackup = 'Existing Chromium folder was moved to backup'
        ChromiumDownloadError = 'Chromium download failed'

        StoreOpened = 'Store Edge install/search page was opened.'
    }
    ja = @{
        Title = 'Edge 自動セットアップ監視ガード'
        Subtitle = '自動セットアップ禁止・継続監視システム'
        MenuLanguage = '言語選択'
        MenuInitialize = '初期化（すべての禁止を解除して、禁止適用前の状態に戻す）'
        MenuMax = '一括禁止（最大構成）'
        MenuStatus = '状態調べ'
        MenuApply = '禁止ルールを適用'
        MenuRemove = '禁止ルールを解除'
        MenuExplain = 'ルール説明'
        MenuHelp = 'コマンドヘルプ'
        MenuChromium = 'Chromiumをインストール'
        MenuExit = '退出'
        PromptSelect = '選択'
        PromptMulti = '複数選択する場合は番号をカンマ区切りで入力してEnter'
        PromptContinue = 'Enterを押すと最初の画面に戻ります'
        LanguageSaved = '言語を変更しました。'
        Initialized = '初期化が完了しました。Edgeは自動インストールしていません。'
        Applied = '選択した禁止状態を適用しました。'
        Removed = '選択した禁止状態を解除しました。'
        MaxApplied = '最大構成を適用しました。'
        MaxPartial = '最大構成の一部を適用できませんでした。上の警告と状態調べを確認してください。'
        AppLockerPreflightFailed = 'AppLocker安全事前検査に失敗したため、ポリシーを適用しませんでした。'
        NeedImpact = '共用Updaterの厳格遮断には影響承認が必要です。3も同時選択するか、先に承認してください。'
        ForeignAppLocker = 'このプロジェクト以外のAppLockerルールを検出しました。既存設定保護のためAppLocker禁止は変更しません。'
        AppLockerSafe = '安全構成のAppLockerによるEdge実行拒否を適用しました。'
        AppLockerRemoved = 'このプロジェクトのAppLockerルールを解除しました。'
        Rule1 = 'AppLocker実行拒否（EnableAppLockerBlock）'
        Rule2 = '共用Updater厳格遮断（StrictSharedUpdaterBlock）'
        Rule3 = '共用Updater影響承認（AcceptSharedUpdaterImpact）'
        Rule4 = 'Edge自動削除試行（AutoRemoveEdge）'
        Disable1 = 'AppLocker実行拒否を解除（DisableAppLockerBlock）'
        Disable2 = '共用Updater厳格遮断を解除（DisableStrictSharedUpdaterBlock）'
        Disable3 = '共用Updater影響承認を取り消す（ForbidAcceptSharedUpdaterImpact）'
        Disable4 = 'StoreのEdgeインストール／検索画面を開く（InstallEdge）'
        Desc1 = 'AppLockerでmsedge.exeの実行を拒否します。安全構成では署名済みパッケージアプリをすべて許可するルールも同時に作成し、標準パッケージアプリの巻き込みを防止します。既存の無関係なAppLockerルールがある場合は自動適用を拒否します。'
        Desc2 = '共用Updaterのサービス・タスクと更新通信を厳格に遮断します。同じUpdaterを利用する別コンポーネントにも影響する可能性があります。'
        Desc3 = '共用Updater遮断が別コンポーネントへ影響する可能性を理解したことを保存します。この承認なしでは厳格遮断を有効化できません。'
        Desc4 = 'Edgeのsetup.exeを検出した場合に削除を試みます。この設定が有効な間はWatchdogでも再試行できます。'
        StatusHeader = '現在の状態'
        BaseStatus = '基本Edge禁止'
        AppLockerStatus = 'AppLocker禁止'
        StrictStatus = '共用Updater厳格遮断'
        AcceptStatus = '影響承認'
        AutoRemoveStatus = '自動削除'
        WatchdogStatus = 'Watchdog'
        Enabled = '有効'
        Disabled = '無効'
        HelpIntro = '対話メニューに入らず、コマンドラインから直接実行できます。'
        Invalid = '無効な選択です。'
        Error = 'エラー'
        RestartRecommended = 'AppLocker修復または初期化後はWindowsの再起動を推奨します。'
        ChromiumTitle = 'Chromium ダウンロード／ポータブル導入'
        ChromiumRun = 'ダウンロードして実行'
        ChromiumDownloadOnly = 'ダウンロードのみ'
        ChromiumPaths = 'パスを指定'
        ChromiumBack = '戻る'
        ChromiumCurrentDownload = 'ダウンロードフォルダ'
        ChromiumCurrentInstall = 'インストール基準フォルダ'
        ChromiumPromptDownload = 'ダウンロードフォルダ（Enterで現在値を維持）'
        ChromiumPromptInstall = 'インストール基準フォルダ（Enterで現在値を維持）'
        ChromiumPathsSaved = 'Chromiumのパス設定を更新しました。'
        ChromiumSource = '取得元'
        ChromiumWarning = 'この取得元は最新の生スナップショットビルドを提供するため、不安定な場合があります。'
        ChromiumDownloading = '最新版Chromiumスナップショットをダウンロードしています...'
        ChromiumDownloaded = 'ダウンロードが完了しました'
        ChromiumExtracting = 'Chromiumを解凍しています...'
        ChromiumInstalled = 'Chromiumをポータブルフォルダとして配置しました'
        ChromiumShortcut = 'デスクトップにショートカットを作成しました'
        ChromiumLaunching = 'Chromiumを起動します...'
        ChromiumArchitecture = 'ダウンロード対象'
        ChromiumInvalidZip = 'ダウンロードしたファイルは有効なZIPではありません。'
        ChromiumChromeMissing = '解凍したアーカイブ内にchrome.exeが見つかりません。'
        ChromiumPathInvalid = '指定したパスを準備できませんでした。'
        ChromiumOldBackup = '既存のChromiumフォルダをバックアップへ移動しました'
        ChromiumDownloadError = 'Chromiumのダウンロードに失敗しました'

        StoreOpened = 'StoreのEdgeインストール／検索画面を開きました。'
    }
    zh = @{
        Title = 'Edge 自动设置监控防护'
        Subtitle = '自动设置阻止与持续监控系统'
        MenuLanguage = '语言选择'
        MenuInitialize = '初始化（解除全部阻止并恢复到应用前状态）'
        MenuMax = '一键阻止（最大配置）'
        MenuStatus = '检查状态'
        MenuApply = '应用阻止规则'
        MenuRemove = '解除阻止规则'
        MenuExplain = '规则说明'
        MenuHelp = '命令帮助'
        MenuChromium = '安装 Chromium'
        MenuExit = '退出'
        PromptSelect = '请选择'
        PromptMulti = '多选时请用逗号分隔编号，然后按Enter'
        PromptContinue = '按Enter返回主菜单'
        LanguageSaved = '语言已切换。'
        Initialized = '初始化完成。没有自动安装Edge。'
        Applied = '已应用所选阻止状态。'
        Removed = '已解除所选阻止状态。'
        MaxApplied = '已应用最大配置。'
        MaxPartial = '最大配置未能完整应用。请检查上方警告与状态。'
        AppLockerPreflightFailed = 'AppLocker安全预检查失败，未应用该策略。'
        NeedImpact = '严格阻止共享Updater前必须接受影响。请同时选择3，或先完成接受。'
        ForeignAppLocker = '检测到不属于本项目的AppLocker规则。为保护现有配置，没有修改AppLocker。'
        AppLockerSafe = '已应用安全配置的AppLocker Edge执行阻止。'
        AppLockerRemoved = '已移除本项目的AppLocker规则。'
        Rule1 = 'AppLocker执行阻止（EnableAppLockerBlock）'
        Rule2 = '共享Updater严格阻止（StrictSharedUpdaterBlock）'
        Rule3 = '接受共享Updater影响（AcceptSharedUpdaterImpact）'
        Rule4 = '自动尝试移除Edge（AutoRemoveEdge）'
        Disable1 = '解除AppLocker执行阻止（DisableAppLockerBlock）'
        Disable2 = '解除共享Updater严格阻止（DisableStrictSharedUpdaterBlock）'
        Disable3 = '撤销共享Updater影响接受（ForbidAcceptSharedUpdaterImpact）'
        Disable4 = '打开Store中的Edge安装／搜索页面（InstallEdge）'
        Desc1 = '使用AppLocker阻止msedge.exe运行。安全配置同时允许所有已签名的打包应用，避免误伤系统打包应用。如检测到其他现有AppLocker规则，本项目会拒绝自动修改。'
        Desc2 = '停止共享Updater服务和任务并阻止其更新通信，可能影响使用相同Updater的其他组件。'
        Desc3 = '记录你已理解共享Updater阻止可能影响其他组件。未接受时不能启用严格阻止。'
        Desc4 = '检测到Edge setup.exe时尝试移除。此选项保持启用时Watchdog也可重复尝试。'
        StatusHeader = '当前状态'
        BaseStatus = '基础Edge阻止'
        AppLockerStatus = 'AppLocker阻止'
        StrictStatus = '共享Updater严格阻止'
        AcceptStatus = '已接受影响'
        AutoRemoveStatus = '自动移除'
        WatchdogStatus = 'Watchdog'
        Enabled = '启用'
        Disabled = '停用'
        HelpIntro = '也可以不进入交互菜单，直接使用命令行模式。'
        Invalid = '选择无效。'
        Error = '错误'
        RestartRecommended = 'AppLocker恢复或初始化后建议重新启动Windows。'
        ChromiumTitle = 'Chromium 下载／便携式安装'
        ChromiumRun = '下载、解压、创建快捷方式并运行'
        ChromiumDownloadOnly = '仅下载'
        ChromiumPaths = '指定路径'
        ChromiumBack = '返回'
        ChromiumCurrentDownload = '下载文件夹'
        ChromiumCurrentInstall = '安装基础文件夹'
        ChromiumPromptDownload = '下载文件夹（按Enter保持当前值）'
        ChromiumPromptInstall = '安装基础文件夹（按Enter保持当前值）'
        ChromiumPathsSaved = '已更新Chromium路径设置。'
        ChromiumSource = '下载来源'
        ChromiumWarning = '该来源提供最新原始快照版本，可能存在不稳定情况。'
        ChromiumDownloading = '正在下载最新Chromium快照...'
        ChromiumDownloaded = '下载完成'
        ChromiumExtracting = '正在解压Chromium...'
        ChromiumInstalled = 'Chromium已作为便携式文件夹安装'
        ChromiumShortcut = '已在桌面创建快捷方式'
        ChromiumLaunching = '正在启动Chromium...'
        ChromiumArchitecture = '下载平台'
        ChromiumInvalidZip = '下载的文件不是有效的ZIP压缩包。'
        ChromiumChromeMissing = '解压后的文件中没有找到chrome.exe。'
        ChromiumPathInvalid = '无法准备指定路径。'
        ChromiumOldBackup = '现有Chromium文件夹已移动到备份'
        ChromiumDownloadError = 'Chromium下载失败'

        StoreOpened = '已打开Store中的Edge安装／搜索页面。'
    }
    ko = @{
        Title = 'Edge 자동 설정 감시 가드'
        Subtitle = '자동 설정 차단 및 지속 감시 시스템'
        MenuLanguage = '언어 선택'
        MenuInitialize = '초기화(모든 차단 해제 및 적용 전 상태 복원)'
        MenuMax = '일괄 차단(최대 구성)'
        MenuStatus = '상태 확인'
        MenuApply = '차단 규칙 적용'
        MenuRemove = '차단 규칙 해제'
        MenuExplain = '규칙 설명'
        MenuHelp = '명령 도움말'
        MenuChromium = 'Chromium 설치'
        MenuExit = '종료'
        PromptSelect = '선택'
        PromptMulti = '여러 항목은 쉼표로 구분하여 입력한 뒤 Enter'
        PromptContinue = 'Enter를 누르면 주 메뉴로 돌아갑니다'
        LanguageSaved = '언어를 변경했습니다.'
        Initialized = '초기화가 완료되었습니다. Edge는 자동 설치하지 않았습니다.'
        Applied = '선택한 차단 상태를 적용했습니다.'
        Removed = '선택한 차단 상태를 해제했습니다.'
        MaxApplied = '최대 구성을 적용했습니다.'
        MaxPartial = '최대 구성을 완전히 적용하지 못했습니다. 위 경고와 상태를 확인하십시오.'
        AppLockerPreflightFailed = 'AppLocker 안전 사전 검사가 실패하여 정책을 적용하지 않았습니다.'
        NeedImpact = '공유 Updater 엄격 차단에는 영향 동의가 필요합니다. 3도 함께 선택하거나 먼저 동의하십시오.'
        ForeignAppLocker = '이 프로젝트 소유가 아닌 AppLocker 규칙을 발견했습니다. 기존 설정 보호를 위해 AppLocker를 변경하지 않았습니다.'
        AppLockerSafe = '안전 구성의 AppLocker Edge 실행 차단을 적용했습니다.'
        AppLockerRemoved = '프로젝트 AppLocker 규칙을 제거했습니다.'
        Rule1 = 'AppLocker 실행 차단 (EnableAppLockerBlock)'
        Rule2 = '공유 Updater 엄격 차단 (StrictSharedUpdaterBlock)'
        Rule3 = '공유 Updater 영향 동의 (AcceptSharedUpdaterImpact)'
        Rule4 = 'Edge 자동 제거 시도 (AutoRemoveEdge)'
        Disable1 = 'AppLocker 실행 차단 해제 (DisableAppLockerBlock)'
        Disable2 = '공유 Updater 엄격 차단 해제 (DisableStrictSharedUpdaterBlock)'
        Disable3 = '공유 Updater 영향 동의 철회 (ForbidAcceptSharedUpdaterImpact)'
        Disable4 = 'Store의 Edge 설치/검색 화면 열기 (InstallEdge)'
        Desc1 = 'AppLocker로 msedge.exe 실행을 차단합니다. 안전 구성은 모든 서명된 패키지 앱을 허용하여 기본 패키지 앱이 함께 차단되는 것을 방지합니다. 기존의 관련 없는 AppLocker 규칙이 있으면 자동 적용하지 않습니다.'
        Desc2 = '공유 Updater 서비스/작업 및 업데이트 통신을 차단합니다. 같은 Updater를 사용하는 다른 구성 요소에 영향을 줄 수 있습니다.'
        Desc3 = '공유 Updater 차단이 다른 구성 요소에 영향을 줄 수 있음을 이해했다는 상태를 저장합니다. 동의 없이는 엄격 차단을 활성화할 수 없습니다.'
        Desc4 = 'Edge setup.exe를 찾으면 제거를 시도합니다. 활성화된 동안 Watchdog도 반복 시도할 수 있습니다.'
        StatusHeader = '현재 상태'
        BaseStatus = '기본 Edge 차단'
        AppLockerStatus = 'AppLocker 차단'
        StrictStatus = '공유 Updater 엄격 차단'
        AcceptStatus = '영향 동의'
        AutoRemoveStatus = '자동 제거'
        WatchdogStatus = 'Watchdog'
        Enabled = '활성'
        Disabled = '비활성'
        HelpIntro = '대화형 메뉴 없이 명령줄 모드로 직접 실행할 수도 있습니다.'
        Invalid = '잘못된 선택입니다.'
        Error = '오류'
        RestartRecommended = 'AppLocker 복구 또는 초기화 후 Windows 재시작을 권장합니다.'
        ChromiumTitle = 'Chromium 다운로드 / 포터블 설치'
        ChromiumRun = '다운로드, 압축 해제, 바로가기 생성 후 실행'
        ChromiumDownloadOnly = '다운로드만'
        ChromiumPaths = '경로 지정'
        ChromiumBack = '뒤로'
        ChromiumCurrentDownload = '다운로드 폴더'
        ChromiumCurrentInstall = '설치 기준 폴더'
        ChromiumPromptDownload = '다운로드 폴더(Enter는 현재 값 유지)'
        ChromiumPromptInstall = '설치 기준 폴더(Enter는 현재 값 유지)'
        ChromiumPathsSaved = 'Chromium 경로 설정을 업데이트했습니다.'
        ChromiumSource = '다운로드 원본'
        ChromiumWarning = '이 원본은 최신 원시 스냅샷 빌드를 제공하므로 불안정할 수 있습니다.'
        ChromiumDownloading = '최신 Chromium 스냅샷을 다운로드하는 중...'
        ChromiumDownloaded = '다운로드 완료'
        ChromiumExtracting = 'Chromium 압축을 해제하는 중...'
        ChromiumInstalled = 'Chromium을 포터블 폴더로 설치했습니다'
        ChromiumShortcut = '바탕 화면 바로가기를 만들었습니다'
        ChromiumLaunching = 'Chromium을 시작합니다...'
        ChromiumArchitecture = '다운로드 플랫폼'
        ChromiumInvalidZip = '다운로드한 파일이 올바른 ZIP 압축 파일이 아닙니다.'
        ChromiumChromeMissing = '압축 해제된 파일에서 chrome.exe를 찾을 수 없습니다.'
        ChromiumPathInvalid = '지정한 경로를 준비할 수 없습니다.'
        ChromiumOldBackup = '기존 Chromium 폴더를 백업으로 이동했습니다'
        ChromiumDownloadError = 'Chromium 다운로드 실패'

        StoreOpened = 'Store의 Edge 설치/검색 화면을 열었습니다.'
    }
    fr = @{
        Title = 'Edge Setup Guard'
        Subtitle = 'Blocage de la configuration automatique et surveillance persistante'
        MenuLanguage = 'Langue'
        MenuInitialize = 'Initialiser (retirer tous les blocages et restaurer l''état antérieur)'
        MenuMax = 'Tout bloquer (profil maximal)'
        MenuStatus = 'Vérifier l''état'
        MenuApply = 'Appliquer des règles de blocage'
        MenuRemove = 'Retirer des règles de blocage'
        MenuExplain = 'Description des règles'
        MenuHelp = 'Aide des commandes'
        MenuChromium = 'Installer Chromium'
        MenuExit = 'Quitter'
        PromptSelect = 'Choix'
        PromptMulti = 'Saisissez plusieurs numéros séparés par des virgules puis Entrée'
        PromptContinue = 'Appuyez sur Entrée pour revenir au menu principal'
        LanguageSaved = 'Langue modifiée.'
        Initialized = 'Initialisation terminée. Edge n''a pas été installé automatiquement.'
        Applied = 'Les règles sélectionnées ont été appliquées.'
        Removed = 'Les règles sélectionnées ont été retirées.'
        MaxApplied = 'Le profil maximal a été appliqué.'
        MaxPartial = 'Le profil maximal n''a pas pu être appliqué complètement. Vérifiez les avertissements et l''état.'
        AppLockerPreflightFailed = 'Le contrôle de sécurité AppLocker a échoué. La stratégie n''a pas été appliquée.'
        NeedImpact = 'Le blocage strict du Updater partagé nécessite l''acceptation de son impact. Sélectionnez aussi 3.'
        ForeignAppLocker = 'Des règles AppLocker étrangères au projet ont été détectées. AppLocker n''a pas été modifié.'
        AppLockerSafe = 'Le blocage AppLocker sûr de Edge a été appliqué.'
        AppLockerRemoved = 'Les règles AppLocker du projet ont été retirées.'
        Rule1 = 'Blocage d''exécution AppLocker (EnableAppLockerBlock)'
        Rule2 = 'Blocage strict du Updater partagé (StrictSharedUpdaterBlock)'
        Rule3 = 'Accepter l''impact du Updater partagé (AcceptSharedUpdaterImpact)'
        Rule4 = 'Tentative de suppression automatique de Edge (AutoRemoveEdge)'
        Disable1 = 'Retirer le blocage AppLocker (DisableAppLockerBlock)'
        Disable2 = 'Retirer le blocage strict du Updater (DisableStrictSharedUpdaterBlock)'
        Disable3 = 'Retirer l''acceptation de l''impact (ForbidAcceptSharedUpdaterImpact)'
        Disable4 = 'Ouvrir la page Store de recherche/installation Edge (InstallEdge)'
        Desc1 = 'Bloque msedge.exe avec AppLocker. Le profil sûr autorise aussi toutes les applications empaquetées signées afin de ne pas bloquer les applications système. Une stratégie AppLocker existante étrangère au projet empêche l''application automatique.'
        Desc2 = 'Désactive les services/tâches du Updater partagé et bloque son trafic de mise à jour. D''autres composants utilisant le même Updater peuvent être affectés.'
        Desc3 = 'Enregistre l''acceptation explicite de cet impact. Le blocage strict ne peut pas être activé sans cette acceptation.'
        Desc4 = 'Tente de supprimer Edge lorsqu''un setup.exe est détecté. Le Watchdog peut répéter cette tentative.'
        StatusHeader = 'État actuel'
        BaseStatus = 'Blocage de base Edge'
        AppLockerStatus = 'Blocage AppLocker'
        StrictStatus = 'Blocage strict du Updater'
        AcceptStatus = 'Impact accepté'
        AutoRemoveStatus = 'Suppression automatique'
        WatchdogStatus = 'Watchdog'
        Enabled = 'Activé'
        Disabled = 'Désactivé'
        HelpIntro = 'Le mode ligne de commande peut être utilisé sans ouvrir le menu interactif.'
        Invalid = 'Choix invalide.'
        Error = 'Erreur'
        RestartRecommended = 'Un redémarrage de Windows est recommandé après récupération AppLocker ou initialisation.'
        ChromiumTitle = 'Téléchargement / installation portable de Chromium'
        ChromiumRun = 'Télécharger, extraire, créer le raccourci et exécuter'
        ChromiumDownloadOnly = 'Télécharger uniquement'
        ChromiumPaths = 'Définir les chemins'
        ChromiumBack = 'Retour'
        ChromiumCurrentDownload = 'Dossier de téléchargement'
        ChromiumCurrentInstall = 'Dossier de base d''installation'
        ChromiumPromptDownload = 'Dossier de téléchargement (Entrée conserve la valeur actuelle)'
        ChromiumPromptInstall = 'Dossier de base d''installation (Entrée conserve la valeur actuelle)'
        ChromiumPathsSaved = 'Les chemins Chromium ont été mis à jour.'
        ChromiumSource = 'Source'
        ChromiumWarning = 'Cette source fournit le dernier instantané brut et peut être instable.'
        ChromiumDownloading = 'Téléchargement du dernier instantané Chromium...'
        ChromiumDownloaded = 'Téléchargement terminé'
        ChromiumExtracting = 'Extraction de Chromium...'
        ChromiumInstalled = 'Chromium a été installé comme dossier portable'
        ChromiumShortcut = 'Le raccourci Bureau a été créé'
        ChromiumLaunching = 'Démarrage de Chromium...'
        ChromiumArchitecture = 'Plateforme téléchargée'
        ChromiumInvalidZip = 'Le fichier téléchargé n''est pas une archive ZIP valide.'
        ChromiumChromeMissing = 'chrome.exe est introuvable dans l''archive extraite.'
        ChromiumPathInvalid = 'Impossible de préparer le chemin indiqué.'
        ChromiumOldBackup = 'Le dossier Chromium existant a été déplacé vers une sauvegarde'
        ChromiumDownloadError = 'Échec du téléchargement de Chromium'

        StoreOpened = 'La page Store de recherche/installation Edge a été ouverte.'
    }
    de = @{
        Title = 'Edge Setup Guard'
        Subtitle = 'Blockierung automatischer Einrichtung und dauerhafte Überwachung'
        MenuLanguage = 'Sprache'
        MenuInitialize = 'Initialisieren (alle Sperren entfernen und Ausgangszustand wiederherstellen)'
        MenuMax = 'Alles sperren (Maximalprofil)'
        MenuStatus = 'Status prüfen'
        MenuApply = 'Sperrregeln anwenden'
        MenuRemove = 'Sperrregeln entfernen'
        MenuExplain = 'Regelerklärung'
        MenuHelp = 'Befehls-Hilfe'
        MenuChromium = 'Chromium installieren'
        MenuExit = 'Beenden'
        PromptSelect = 'Auswahl'
        PromptMulti = 'Mehrere Nummern mit Kommas eingeben und Enter drücken'
        PromptContinue = 'Enter drücken, um zum Hauptmenü zurückzukehren'
        LanguageSaved = 'Sprache geändert.'
        Initialized = 'Initialisierung abgeschlossen. Edge wurde nicht automatisch installiert.'
        Applied = 'Ausgewählte Sperren wurden angewendet.'
        Removed = 'Ausgewählte Sperren wurden entfernt.'
        MaxApplied = 'Maximalprofil wurde angewendet.'
        MaxPartial = 'Das Maximalprofil konnte nicht vollständig angewendet werden. Prüfen Sie Warnungen und Status.'
        AppLockerPreflightFailed = 'Die AppLocker-Sicherheitsprüfung ist fehlgeschlagen. Die Richtlinie wurde nicht angewendet.'
        NeedImpact = 'Die strikte Sperre des gemeinsamen Updaters benötigt eine Auswirkungsbestätigung. Wählen Sie auch 3.'
        ForeignAppLocker = 'Fremde AppLocker-Regeln wurden erkannt. AppLocker wurde zum Schutz bestehender Richtlinien nicht verändert.'
        AppLockerSafe = 'Die sichere AppLocker-Ausführungssperre für Edge wurde angewendet.'
        AppLockerRemoved = 'Projekt-AppLocker-Regeln wurden entfernt.'
        Rule1 = 'AppLocker-Ausführungssperre (EnableAppLockerBlock)'
        Rule2 = 'Strikte gemeinsame Updater-Sperre (StrictSharedUpdaterBlock)'
        Rule3 = 'Updater-Auswirkungen akzeptieren (AcceptSharedUpdaterImpact)'
        Rule4 = 'Automatische Edge-Entfernung versuchen (AutoRemoveEdge)'
        Disable1 = 'AppLocker-Sperre entfernen (DisableAppLockerBlock)'
        Disable2 = 'Strikte Updater-Sperre entfernen (DisableStrictSharedUpdaterBlock)'
        Disable3 = 'Auswirkungsbestätigung zurückziehen (ForbidAcceptSharedUpdaterImpact)'
        Disable4 = 'Store-Seite für Edge-Installation/Suche öffnen (InstallEdge)'
        Desc1 = 'Sperrt msedge.exe mit AppLocker. Das sichere Profil erlaubt zugleich alle signierten paketierten Apps, damit System-Apps nicht unbeabsichtigt gesperrt werden. Fremde bestehende AppLocker-Regeln führen zur Ablehnung der automatischen Anwendung.'
        Desc2 = 'Deaktiviert Dienste/Aufgaben des gemeinsamen Updaters und blockiert Update-Verkehr. Andere Komponenten mit demselben Updater können betroffen sein.'
        Desc3 = 'Speichert die ausdrückliche Bestätigung dieser möglichen Auswirkungen. Ohne Bestätigung ist die strikte Sperre nicht möglich.'
        Desc4 = 'Versucht Edge zu entfernen, wenn setup.exe gefunden wird. Der Watchdog kann den Versuch wiederholen.'
        StatusHeader = 'Aktueller Status'
        BaseStatus = 'Basis-Edge-Sperre'
        AppLockerStatus = 'AppLocker-Sperre'
        StrictStatus = 'Strikte Updater-Sperre'
        AcceptStatus = 'Auswirkung akzeptiert'
        AutoRemoveStatus = 'Automatische Entfernung'
        WatchdogStatus = 'Watchdog'
        Enabled = 'Aktiv'
        Disabled = 'Inaktiv'
        HelpIntro = 'Der Befehlszeilenmodus kann ohne interaktives Menü verwendet werden.'
        Invalid = 'Ungültige Auswahl.'
        Error = 'Fehler'
        RestartRecommended = 'Nach AppLocker-Wiederherstellung oder Initialisierung wird ein Windows-Neustart empfohlen.'
        ChromiumTitle = 'Chromium-Download / portable Installation'
        ChromiumRun = 'Herunterladen, entpacken, Verknüpfung erstellen und starten'
        ChromiumDownloadOnly = 'Nur herunterladen'
        ChromiumPaths = 'Pfade festlegen'
        ChromiumBack = 'Zurück'
        ChromiumCurrentDownload = 'Download-Ordner'
        ChromiumCurrentInstall = 'Installationsbasisordner'
        ChromiumPromptDownload = 'Download-Ordner (Enter behält den aktuellen Wert)'
        ChromiumPromptInstall = 'Installationsbasisordner (Enter behält den aktuellen Wert)'
        ChromiumPathsSaved = 'Chromium-Pfade wurden aktualisiert.'
        ChromiumSource = 'Quelle'
        ChromiumWarning = 'Diese Quelle liefert den neuesten Roh-Snapshot und kann instabil sein.'
        ChromiumDownloading = 'Neuester Chromium-Snapshot wird heruntergeladen...'
        ChromiumDownloaded = 'Download abgeschlossen'
        ChromiumExtracting = 'Chromium wird entpackt...'
        ChromiumInstalled = 'Chromium wurde als portabler Ordner installiert'
        ChromiumShortcut = 'Desktop-Verknüpfung wurde erstellt'
        ChromiumLaunching = 'Chromium wird gestartet...'
        ChromiumArchitecture = 'Download-Plattform'
        ChromiumInvalidZip = 'Die heruntergeladene Datei ist kein gültiges ZIP-Archiv.'
        ChromiumChromeMissing = 'chrome.exe wurde im entpackten Archiv nicht gefunden.'
        ChromiumPathInvalid = 'Der angegebene Pfad konnte nicht vorbereitet werden.'
        ChromiumOldBackup = 'Der vorhandene Chromium-Ordner wurde in eine Sicherung verschoben'
        ChromiumDownloadError = 'Chromium-Download fehlgeschlagen'

        StoreOpened = 'Store-Seite für Edge-Installation/Suche wurde geöffnet.'
    }
    es = @{
        Title = 'Edge Setup Guard'
        Subtitle = 'Bloqueo de configuración automática y vigilancia persistente'
        MenuLanguage = 'Idioma'
        MenuInitialize = 'Inicializar (retirar todos los bloqueos y restaurar el estado anterior)'
        MenuMax = 'Bloquear todo (perfil máximo)'
        MenuStatus = 'Comprobar estado'
        MenuApply = 'Aplicar reglas de bloqueo'
        MenuRemove = 'Retirar reglas de bloqueo'
        MenuExplain = 'Descripción de reglas'
        MenuHelp = 'Ayuda de comandos'
        MenuChromium = 'Instalar Chromium'
        MenuExit = 'Salir'
        PromptSelect = 'Selección'
        PromptMulti = 'Introduzca varios números separados por comas y pulse Enter'
        PromptContinue = 'Pulse Enter para volver al menú principal'
        LanguageSaved = 'Idioma cambiado.'
        Initialized = 'Inicialización completada. Edge no se instaló automáticamente.'
        Applied = 'Se aplicaron las reglas seleccionadas.'
        Removed = 'Se retiraron las reglas seleccionadas.'
        MaxApplied = 'Se aplicó el perfil máximo.'
        MaxPartial = 'El perfil máximo no pudo aplicarse por completo. Revise las advertencias y el estado.'
        AppLockerPreflightFailed = 'Falló la comprobación de seguridad de AppLocker. No se aplicó la directiva.'
        NeedImpact = 'El bloqueo estricto del Updater compartido requiere aceptar el impacto. Seleccione también 3.'
        ForeignAppLocker = 'Se detectaron reglas AppLocker ajenas al proyecto. AppLocker no fue modificado.'
        AppLockerSafe = 'Se aplicó el bloqueo seguro de ejecución de Edge con AppLocker.'
        AppLockerRemoved = 'Se retiraron las reglas AppLocker del proyecto.'
        Rule1 = 'Bloqueo de ejecución AppLocker (EnableAppLockerBlock)'
        Rule2 = 'Bloqueo estricto del Updater compartido (StrictSharedUpdaterBlock)'
        Rule3 = 'Aceptar impacto del Updater compartido (AcceptSharedUpdaterImpact)'
        Rule4 = 'Intento automático de eliminar Edge (AutoRemoveEdge)'
        Disable1 = 'Retirar bloqueo AppLocker (DisableAppLockerBlock)'
        Disable2 = 'Retirar bloqueo estricto del Updater (DisableStrictSharedUpdaterBlock)'
        Disable3 = 'Retirar aceptación del impacto (ForbidAcceptSharedUpdaterImpact)'
        Disable4 = 'Abrir página Store de instalación/búsqueda de Edge (InstallEdge)'
        Desc1 = 'Bloquea msedge.exe con AppLocker. El perfil seguro también permite todas las aplicaciones empaquetadas firmadas para no bloquear aplicaciones del sistema. Si existen reglas AppLocker ajenas, no se aplica automáticamente.'
        Desc2 = 'Desactiva servicios/tareas del Updater compartido y bloquea su tráfico de actualización. Puede afectar a otros componentes que usan el mismo Updater.'
        Desc3 = 'Guarda la aceptación explícita de dicho impacto. El bloqueo estricto no puede activarse sin esta aceptación.'
        Desc4 = 'Intenta eliminar Edge cuando detecta setup.exe. El Watchdog puede repetir el intento.'
        StatusHeader = 'Estado actual'
        BaseStatus = 'Bloqueo base de Edge'
        AppLockerStatus = 'Bloqueo AppLocker'
        StrictStatus = 'Bloqueo estricto del Updater'
        AcceptStatus = 'Impacto aceptado'
        AutoRemoveStatus = 'Eliminación automática'
        WatchdogStatus = 'Watchdog'
        Enabled = 'Activado'
        Disabled = 'Desactivado'
        HelpIntro = 'Puede usarse el modo de línea de comandos sin abrir el menú interactivo.'
        Invalid = 'Selección no válida.'
        Error = 'Error'
        RestartRecommended = 'Se recomienda reiniciar Windows tras recuperar AppLocker o inicializar.'
        ChromiumTitle = 'Descarga / instalación portátil de Chromium'
        ChromiumRun = 'Descargar, extraer, crear acceso directo y ejecutar'
        ChromiumDownloadOnly = 'Solo descargar'
        ChromiumPaths = 'Especificar rutas'
        ChromiumBack = 'Volver'
        ChromiumCurrentDownload = 'Carpeta de descargas'
        ChromiumCurrentInstall = 'Carpeta base de instalación'
        ChromiumPromptDownload = 'Carpeta de descargas (Enter conserva el valor actual)'
        ChromiumPromptInstall = 'Carpeta base de instalación (Enter conserva el valor actual)'
        ChromiumPathsSaved = 'Se actualizaron las rutas de Chromium.'
        ChromiumSource = 'Fuente'
        ChromiumWarning = 'Esta fuente proporciona la instantánea bruta más reciente y puede ser inestable.'
        ChromiumDownloading = 'Descargando la última instantánea de Chromium...'
        ChromiumDownloaded = 'Descarga completada'
        ChromiumExtracting = 'Extrayendo Chromium...'
        ChromiumInstalled = 'Chromium se instaló como carpeta portátil'
        ChromiumShortcut = 'Se creó el acceso directo en el escritorio'
        ChromiumLaunching = 'Iniciando Chromium...'
        ChromiumArchitecture = 'Plataforma de descarga'
        ChromiumInvalidZip = 'El archivo descargado no es un ZIP válido.'
        ChromiumChromeMissing = 'No se encontró chrome.exe en el archivo extraído.'
        ChromiumPathInvalid = 'No se pudo preparar la ruta indicada.'
        ChromiumOldBackup = 'La carpeta Chromium existente se movió a una copia de seguridad'
        ChromiumDownloadError = 'Falló la descarga de Chromium'

        StoreOpened = 'Se abrió la página Store de instalación/búsqueda de Edge.'
    }
    si = @{
        Title = 'Edge Setup Guard'
        Subtitle = 'ස්වයංක්‍රීය සැකසුම් අවහිර කිරීම සහ අඛණ්ඩ නිරීක්ෂණය'
        MenuLanguage = 'භාෂාව'
        MenuInitialize = 'ආරම්භක තත්ත්වයට ගෙන යන්න (සියලු අවහිර කිරීම් ඉවත් කරන්න)'
        MenuMax = 'සියල්ල අවහිර කරන්න (උපරිම සැකසුම)'
        MenuStatus = 'තත්ත්වය පරීක්ෂා කරන්න'
        MenuApply = 'අවහිර කිරීමේ නීති යොදන්න'
        MenuRemove = 'අවහිර කිරීමේ නීති ඉවත් කරන්න'
        MenuExplain = 'නීති විස්තර'
        MenuHelp = 'විධාන උපකාර'
        MenuChromium = 'Chromium ස්ථාපනය කරන්න'
        MenuExit = 'පිටවීම'
        PromptSelect = 'තෝරන්න'
        PromptMulti = 'බහු තේරීම් කොමා මඟින් වෙන් කර Enter ඔබන්න'
        PromptContinue = 'ප්‍රධාන මෙනුවට ආපසු යාමට Enter ඔබන්න'
        LanguageSaved = 'භාෂාව වෙනස් කරන ලදී.'
        Initialized = 'ආරම්භක තත්ත්වයට ගෙන යාම අවසන්. Edge ස්වයංක්‍රීයව ස්ථාපනය කර නැත.'
        Applied = 'තෝරාගත් අවහිර කිරීම් යොදන ලදී.'
        Removed = 'තෝරාගත් අවහිර කිරීම් ඉවත් කරන ලදී.'
        MaxApplied = 'උපරිම සැකසුම යොදන ලදී.'
        MaxPartial = 'උපරිම සැකසුම සම්පූර්ණයෙන් යෙදිය නොහැකි විය. ඉහත අනතුරු ඇඟවීම් සහ තත්ත්වය පරීක්ෂා කරන්න.'
        AppLockerPreflightFailed = 'AppLocker ආරක්ෂිත පූර්ව පරීක්ෂාව අසාර්ථක විය. policy එක යොදන ලද්දේ නැත.'
        NeedImpact = 'හවුල් Updater දැඩි අවහිර කිරීමට බලපෑම පිළිගත යුතුය. 3 ද තෝරන්න.'
        ForeignAppLocker = 'මෙම ව්‍යාපෘතියට අයත් නොවන AppLocker නීති හමු විය. AppLocker වෙනස් නොකළේය.'
        AppLockerSafe = 'ආරක්ෂිත AppLocker Edge ක්‍රියාත්මක කිරීමේ අවහිරය යොදන ලදී.'
        AppLockerRemoved = 'ව්‍යාපෘතියේ AppLocker නීති ඉවත් කරන ලදී.'
        Rule1 = 'AppLocker ක්‍රියාත්මක කිරීමේ අවහිරය (EnableAppLockerBlock)'
        Rule2 = 'හවුල් Updater දැඩි අවහිරය (StrictSharedUpdaterBlock)'
        Rule3 = 'හවුල් Updater බලපෑම පිළිගැනීම (AcceptSharedUpdaterImpact)'
        Rule4 = 'Edge ස්වයංක්‍රීය ඉවත් කිරීමේ උත්සාහය (AutoRemoveEdge)'
        Disable1 = 'AppLocker අවහිරය ඉවත් කරන්න (DisableAppLockerBlock)'
        Disable2 = 'හවුල් Updater දැඩි අවහිරය ඉවත් කරන්න (DisableStrictSharedUpdaterBlock)'
        Disable3 = 'බලපෑම පිළිගැනීම ඉවත් කරන්න (ForbidAcceptSharedUpdaterImpact)'
        Disable4 = 'Store Edge ස්ථාපන/සෙවුම් පිටුව විවෘත කරන්න (InstallEdge)'
        Desc1 = 'AppLocker මඟින් msedge.exe අවහිර කරයි. ආරක්ෂිත සැකසුම සියලු signed packaged apps සඳහා අවසර ලබා දෙන බැවින් පද්ධති packaged apps අහම්බෙන් අවහිර නොවේ. වෙනත් AppLocker නීති තිබේ නම් ස්වයංක්‍රීය යෙදීම ප්‍රතික්ෂේප කරයි.'
        Desc2 = 'හවුල් Updater සේවා/කාර්ය සහ update සන්නිවේදනය අවහිර කරයි. එම Updater භාවිතා කරන වෙනත් කොටස් වලට බලපෑ හැක.'
        Desc3 = 'එම බලපෑම තේරුම් ගත් බව සුරකියි. මෙම පිළිගැනීම නොමැතිව දැඩි අවහිරය සක්‍රීය කළ නොහැක.'
        Desc4 = 'Edge setup.exe හමු වූ විට ඉවත් කිරීමට උත්සාහ කරයි. Watchdog නැවත උත්සාහ කළ හැක.'
        StatusHeader = 'වත්මන් තත්ත්වය'
        BaseStatus = 'මූලික Edge අවහිරය'
        AppLockerStatus = 'AppLocker අවහිරය'
        StrictStatus = 'හවුල් Updater දැඩි අවහිරය'
        AcceptStatus = 'බලපෑම පිළිගෙන ඇත'
        AutoRemoveStatus = 'ස්වයංක්‍රීය ඉවත් කිරීම'
        WatchdogStatus = 'Watchdog'
        Enabled = 'සක්‍රීය'
        Disabled = 'අක්‍රීය'
        HelpIntro = 'Interactive menu එක නොවිවෘත කර command-line mode භාවිතා කළ හැක.'
        Invalid = 'වලංගු නොවන තේරීමකි.'
        Error = 'දෝෂය'
        RestartRecommended = 'AppLocker recovery හෝ initialization පසු Windows නැවත ආරම්භ කිරීම නිර්දේශ කරයි.'
        ChromiumTitle = 'Chromium බාගැනීම / portable ස්ථාපනය'
        ChromiumRun = 'බාගන්න, extract කරන්න, shortcut සාදා ක්‍රියාත්මක කරන්න'
        ChromiumDownloadOnly = 'බාගැනීම පමණක්'
        ChromiumPaths = 'Path සඳහන් කරන්න'
        ChromiumBack = 'ආපසු'
        ChromiumCurrentDownload = 'බාගැනීම් ෆෝල්ඩරය'
        ChromiumCurrentInstall = 'ස්ථාපන මූලික ෆෝල්ඩරය'
        ChromiumPromptDownload = 'බාගැනීම් ෆෝල්ඩරය (Enter දුන්නොත් වත්මන් අගය තබා ගනී)'
        ChromiumPromptInstall = 'ස්ථාපන මූලික ෆෝල්ඩරය (Enter දුන්නොත් වත්මන් අගය තබා ගනී)'
        ChromiumPathsSaved = 'Chromium path සැකසුම් යාවත්කාලීන කරන ලදී.'
        ChromiumSource = 'මූලාශ්‍රය'
        ChromiumWarning = 'මෙම මූලාශ්‍රය නවතම raw snapshot build ලබා දෙන බැවින් අස්ථාවර විය හැක.'
        ChromiumDownloading = 'නවතම Chromium snapshot එක බාගනිමින්...'
        ChromiumDownloaded = 'බාගැනීම අවසන්'
        ChromiumExtracting = 'Chromium extract කරමින්...'
        ChromiumInstalled = 'Chromium portable ෆෝල්ඩරයක් ලෙස ස්ථාපනය කරන ලදී'
        ChromiumShortcut = 'Desktop shortcut එක සාදන ලදී'
        ChromiumLaunching = 'Chromium ආරම්භ කරමින්...'
        ChromiumArchitecture = 'බාගැනීම් platform'
        ChromiumInvalidZip = 'බාගත් ගොනුව වලංගු ZIP archive එකක් නොවේ.'
        ChromiumChromeMissing = 'Extract කළ archive එක තුළ chrome.exe හමු නොවීය.'
        ChromiumPathInvalid = 'සඳහන් කළ path එක සකස් කළ නොහැක.'
        ChromiumOldBackup = 'පවතින Chromium ෆෝල්ඩරය backup එකකට ගෙන යන ලදී'
        ChromiumDownloadError = 'Chromium බාගැනීම අසාර්ථක විය'

        StoreOpened = 'Store Edge ස්ථාපන/සෙවුම් පිටුව විවෘත කරන ලදී.'
    }
}

function Set-CurrentLanguage {
    param([string]$Code)

    if ([string]::IsNullOrWhiteSpace($Code) -or $Code -eq 'auto') {
        $Code = Get-SystemLanguage
    }

    if (-not $Strings.ContainsKey($Code)) {
        $Code = 'en'
    }

    $Script:CurrentLanguage = $Code
}

function T {
    param([Parameter(Mandatory=$true)][string]$Key)

    if ($Strings[$Script:CurrentLanguage].ContainsKey($Key)) {
        return [string]$Strings[$Script:CurrentLanguage][$Key]
    }

    if ($Strings['en'].ContainsKey($Key)) {
        return [string]$Strings['en'][$Key]
    }

    return $Key
}

Set-CurrentLanguage -Code $Language

function Write-Log {
    param(
        [Parameter(Mandatory=$true)][string]$Message,
        [ValidateSet('INFO','WARN','ERROR','OK')][string]$Level = 'INFO'
    )

    Ensure-DataRoot
    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    Add-Content -LiteralPath $LogPath -Value $line -Encoding UTF8

    if ($Level -eq 'WARN') { Write-Host $Message -ForegroundColor Yellow }
    elseif ($Level -eq 'ERROR') { Write-Host $Message -ForegroundColor Red }
    elseif ($Level -eq 'OK') { Write-Host $Message -ForegroundColor Green }
    else { Write-Host $Message }
}

function Get-DefaultConfig {
    return [pscustomobject]@{
        BaseEnabled = $false
        EnableAppLockerBlock = $false
        StrictSharedUpdaterBlock = $false
        AcceptSharedUpdaterImpact = $false
        AutoRemoveEdge = $false
        Language = $Script:CurrentLanguage
        ChromiumDownloadPath = ''
        ChromiumInstallPath = ''
        SavedAt = (Get-Date).ToString('o')
    }
}

function Get-Config {
    if (-not (Test-Path -LiteralPath $ConfigPath)) {
        return Get-DefaultConfig
    }

    try {
        $c = Get-Content -LiteralPath $ConfigPath -Raw | ConvertFrom-Json
        $result = Get-DefaultConfig

        foreach ($p in @(
            'BaseEnabled',
            'EnableAppLockerBlock',
            'StrictSharedUpdaterBlock',
            'AcceptSharedUpdaterImpact',
            'AutoRemoveEdge',
            'Language',
            'ChromiumDownloadPath',
            'ChromiumInstallPath'
        )) {
            if ($null -ne $c.PSObject.Properties[$p]) {
                $result.$p = $c.$p
            }
        }

        return $result
    }
    catch {
        return Get-DefaultConfig
    }
}

function Save-Config {
    param([Parameter(Mandatory=$true)]$Config)

    Ensure-DataRoot
    $Config.Language = $Script:CurrentLanguage
    $Config.SavedAt = (Get-Date).ToString('o')
    $Config | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $ConfigPath -Encoding UTF8
}

function Get-RegistrySnapshot {
    $names = @(
        $InstallPolicyName,
        $UpdatePolicyName,
        'AutoUpdateCheckPeriodMinutes',
        'UpdaterExperimentationAndConfigurationServiceControl'
    )

    $items = @()

    foreach ($name in $names) {
        $exists = $false
        $value = $null

        if (Test-Path -LiteralPath $PolicyPath) {
            try {
                $value = Get-ItemPropertyValue -Path $PolicyPath -Name $name -ErrorAction Stop
                $exists = $true
            }
            catch {
            }
        }

        $items += [pscustomobject]@{
            Name = $name
            Exists = $exists
            Value = $value
        }
    }

    return $items
}

function Get-EdgeUpdateServices {
    try {
        return @(Get-CimInstance Win32_Service -ErrorAction Stop | Where-Object {
            ($_.Name -match 'edgeupdate') -or
            ($_.PathName -match 'MicrosoftEdgeUpdate')
        })
    }
    catch {
        return @()
    }
}

function Get-EdgeUpdateTasks {
    try {
        return @(Get-ScheduledTask -ErrorAction Stop | Where-Object {
            ($_.TaskName -match 'MicrosoftEdgeUpdate|EdgeUpdate') -or
            ($_.TaskPath -match 'MicrosoftEdgeUpdate|EdgeUpdate')
        })
    }
    catch {
        return @()
    }
}

function Save-BaselineIfNeeded {
    Ensure-DataRoot

    if (-not (Test-Path -LiteralPath $BaselinePath)) {
        $services = @()
        foreach ($svc in (Get-EdgeUpdateServices)) {
            $services += [pscustomobject]@{
                Name = [string]$svc.Name
                StartMode = [string]$svc.StartMode
                State = [string]$svc.State
            }
        }

        $tasks = @()
        foreach ($task in (Get-EdgeUpdateTasks)) {
            $tasks += [pscustomobject]@{
                TaskName = [string]$task.TaskName
                TaskPath = [string]$task.TaskPath
                State = [string]$task.State
            }
        }

        $appId = @()
        try {
            $svc = Get-CimInstance Win32_Service -Filter "Name='AppIDSvc'" -ErrorAction Stop
            if ($null -ne $svc) {
                $appId += [pscustomobject]@{
                    Name = 'AppIDSvc'
                    StartMode = [string]$svc.StartMode
                    State = [string]$svc.State
                }
            }
        }
        catch {
        }

        $baseline = [pscustomobject]@{
            CreatedAt = (Get-Date).ToString('o')
            Registry = @(Get-RegistrySnapshot)
            Services = $services
            Tasks = $tasks
            AppIDSvc = $appId
        }

        $baseline | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $BaselinePath -Encoding UTF8
    }

    if ((Get-Command Get-AppLockerPolicy -ErrorAction SilentlyContinue) -and
        (-not (Test-Path -LiteralPath $AppLockerBaselinePath))) {
        try {
            Get-AppLockerPolicy -Local -Xml |
                Set-Content -LiteralPath $AppLockerBaselinePath -Encoding UTF8
        }
        catch {
        }
    }
}

function Set-DwordPolicy {
    param([string]$Name, [int]$Value)

    if (-not (Test-Path -LiteralPath $PolicyPath)) {
        New-Item -Path $PolicyPath -Force | Out-Null
    }

    New-ItemProperty `
        -Path $PolicyPath `
        -Name $Name `
        -PropertyType DWord `
        -Value $Value `
        -Force | Out-Null
}

function Set-BasePolicies {
    Set-DwordPolicy -Name $InstallPolicyName -Value 0
    Set-DwordPolicy -Name $UpdatePolicyName -Value 0
}

function Restore-PolicyNames {
    param([string[]]$Names)

    if (-not (Test-Path -LiteralPath $BaselinePath)) {
        if (Test-Path -LiteralPath $PolicyPath) {
            foreach ($name in $Names) {
                Remove-ItemProperty -Path $PolicyPath -Name $name -ErrorAction SilentlyContinue
            }
        }
        return
    }

    $baseline = Get-Content -LiteralPath $BaselinePath -Raw | ConvertFrom-Json

    if (-not (Test-Path -LiteralPath $PolicyPath)) {
        New-Item -Path $PolicyPath -Force | Out-Null
    }

    foreach ($name in $Names) {
        $item = @($baseline.Registry | Where-Object { [string]$_.Name -eq $name } | Select-Object -First 1)

        if ($item.Count -gt 0 -and [bool]$item[0].Exists) {
            New-ItemProperty `
                -Path $PolicyPath `
                -Name $name `
                -PropertyType DWord `
                -Value ([int]$item[0].Value) `
                -Force | Out-Null
        }
        else {
            Remove-ItemProperty -Path $PolicyPath -Name $name -ErrorAction SilentlyContinue
        }
    }
}

function Remove-FirewallGroup {
    param([string]$GroupName)

    if (Get-Command Get-NetFirewallRule -ErrorAction SilentlyContinue) {
        Get-NetFirewallRule -Group $GroupName -ErrorAction SilentlyContinue |
            Remove-NetFirewallRule -ErrorAction SilentlyContinue
    }
}

function Add-ProgramFirewallBlock {
    param(
        [string]$DisplayName,
        [string]$ProgramPath,
        [string]$GroupName
    )

    $params = @{
        DisplayName = $DisplayName
        Group = $GroupName
        Direction = 'Outbound'
        Action = 'Block'
        Program = $ProgramPath
        Profile = 'Any'
        Enabled = 'True'
    }

    try {
        New-NetFirewallRule @params | Out-Null
    }
    catch {
    }
}

function Get-EdgeBrowserPaths {
    $paths = @()

    if ($env:ProgramFiles) {
        $paths += Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe'
    }

    $pf86 = ${env:ProgramFiles(x86)}
    if ($pf86) {
        $paths += Join-Path $pf86 'Microsoft\Edge\Application\msedge.exe'
    }

    if ($env:LOCALAPPDATA) {
        $paths += Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\Application\msedge.exe'
    }

    $usersRoot = Join-Path $env:SystemDrive 'Users'
    if (Test-Path -LiteralPath $usersRoot) {
        foreach ($dir in @(Get-ChildItem -LiteralPath $usersRoot -Directory -Force -ErrorAction SilentlyContinue)) {
            $paths += Join-Path $dir.FullName 'AppData\Local\Microsoft\Edge\Application\msedge.exe'
        }
    }

    return @($paths | Select-Object -Unique)
}

function Set-BrowserFirewallBlock {
    if (-not (Get-Command New-NetFirewallRule -ErrorAction SilentlyContinue)) {
        return
    }

    Remove-FirewallGroup -GroupName $BrowserFirewallGroup

    $i = 0
    foreach ($path in (Get-EdgeBrowserPaths)) {
        $i++
        Add-ProgramFirewallBlock `
            -DisplayName ('S2O Edge Browser Block {0:D2}' -f $i) `
            -ProgramPath $path `
            -GroupName $BrowserFirewallGroup
    }
}

function Get-EdgeUpdaterPaths {
    $paths = @()

    if ($env:ProgramFiles) {
        $paths += Join-Path $env:ProgramFiles 'Microsoft\EdgeUpdate\MicrosoftEdgeUpdate.exe'
        $paths += Join-Path $env:ProgramFiles 'Microsoft\EdgeUpdate\MicrosoftEdgeUpdateCore.exe'
    }

    $pf86 = ${env:ProgramFiles(x86)}
    if ($pf86) {
        $paths += Join-Path $pf86 'Microsoft\EdgeUpdate\MicrosoftEdgeUpdate.exe'
        $paths += Join-Path $pf86 'Microsoft\EdgeUpdate\MicrosoftEdgeUpdateCore.exe'
    }

    return @($paths | Select-Object -Unique)
}

function Set-StrictFirewallBlock {
    if (-not (Get-Command New-NetFirewallRule -ErrorAction SilentlyContinue)) {
        return
    }

    Remove-FirewallGroup -GroupName $UpdaterFirewallGroup

    $i = 0
    foreach ($path in (Get-EdgeUpdaterPaths)) {
        $i++
        Add-ProgramFirewallBlock `
            -DisplayName ('S2O Edge Shared Updater Block {0:D2}' -f $i) `
            -ProgramPath $path `
            -GroupName $UpdaterFirewallGroup
    }
}

function Get-TextFileEncoding {
    param([Parameter(Mandatory=$true)][string]$Path)

    $bytes = [System.IO.File]::ReadAllBytes($Path)

    if ($bytes.Length -ge 4 -and
        $bytes[0] -eq 0x00 -and $bytes[1] -eq 0x00 -and
        $bytes[2] -eq 0xFE -and $bytes[3] -eq 0xFF) {
        return (New-Object System.Text.UTF32Encoding -ArgumentList $true, $true)
    }

    if ($bytes.Length -ge 4 -and
        $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE -and
        $bytes[2] -eq 0x00 -and $bytes[3] -eq 0x00) {
        return (New-Object System.Text.UTF32Encoding -ArgumentList $false, $true)
    }

    if ($bytes.Length -ge 3 -and
        $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        return (New-Object System.Text.UTF8Encoding -ArgumentList $true)
    }

    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF) {
        return (New-Object System.Text.UnicodeEncoding -ArgumentList $true, $true)
    }

    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
        return (New-Object System.Text.UnicodeEncoding -ArgumentList $false, $true)
    }

    # hosts normally has no BOM; Encoding.Default preserves the active Windows ANSI code page.
    return [System.Text.Encoding]::Default
}

function Set-HostsBlock {
    $hostsPath = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
    if (-not (Test-Path -LiteralPath $hostsPath)) {
        return
    }

    Remove-HostsBlock

    $domains = @(
        'msedge.api.cdp.microsoft.com',
        'config.edge.skype.com',
        'msedge.f.tlu.dl.delivery.mp.microsoft.com',
        'msedge.f.dl.delivery.mp.microsoft.com',
        'msedge.b.tlu.dl.delivery.mp.microsoft.com',
        'msedge.b.dl.delivery.mp.microsoft.com',
        'msedge.sf.tlu.dl.delivery.mp.microsoft.com',
        'msedge.sf.dl.delivery.mp.microsoft.com',
        'msedge.sb.tlu.dl.delivery.mp.microsoft.com',
        'msedge.sb.dl.delivery.mp.microsoft.com'
    )

    $encoding = Get-TextFileEncoding -Path $hostsPath
    $existing = [System.IO.File]::ReadAllText($hostsPath, $encoding)

    if ($existing.Length -gt 0 -and
        -not $existing.EndsWith("`r`n") -and
        -not $existing.EndsWith("`n")) {
        $existing += [Environment]::NewLine
    }

    $lines = @($HostsBegin)

    foreach ($domain in $domains) {
        $lines += '0.0.0.0 ' + $domain
        $lines += '::1 ' + $domain
    }

    $lines += $HostsEnd
    $block = ($lines -join [Environment]::NewLine) + [Environment]::NewLine

    [System.IO.File]::WriteAllText($hostsPath, ($existing + $block), $encoding)
    & ipconfig.exe /flushdns | Out-Null
}

function Remove-HostsBlock {
    $hostsPath = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
    if (-not (Test-Path -LiteralPath $hostsPath)) {
        return
    }

    $encoding = Get-TextFileEncoding -Path $hostsPath
    $text = [System.IO.File]::ReadAllText($hostsPath, $encoding)

    if ([string]::IsNullOrEmpty($text)) {
        return
    }

    $pattern = '(?ms)^\s*' + [regex]::Escape($HostsBegin) +
        '.*?^\s*' + [regex]::Escape($HostsEnd) + '\s*\r?\n?'

    $newText = [regex]::Replace($text, $pattern, '')

    if ($newText -ne $text) {
        [System.IO.File]::WriteAllText($hostsPath, $newText, $encoding)
        & ipconfig.exe /flushdns | Out-Null
    }
}

function Disable-EdgeUpdateServicesAndTasks {
    foreach ($svc in (Get-EdgeUpdateServices)) {
        Stop-Service -Name $svc.Name -Force -ErrorAction SilentlyContinue
        Set-Service -Name $svc.Name -StartupType Disabled -ErrorAction SilentlyContinue
    }

    foreach ($task in (Get-EdgeUpdateTasks)) {
        Disable-ScheduledTask `
            -TaskName $task.TaskName `
            -TaskPath $task.TaskPath `
            -ErrorAction SilentlyContinue | Out-Null
    }
}

function Restore-EdgeUpdateServicesAndTasks {
    if (-not (Test-Path -LiteralPath $BaselinePath)) {
        return
    }

    $baseline = Get-Content -LiteralPath $BaselinePath -Raw | ConvertFrom-Json

    foreach ($svc in @($baseline.Services)) {
        if (-not (Get-Service -Name ([string]$svc.Name) -ErrorAction SilentlyContinue)) {
            continue
        }

        $mode = [string]$svc.StartMode
        if ($mode -eq 'Auto') {
            Set-Service -Name ([string]$svc.Name) -StartupType Automatic -ErrorAction SilentlyContinue
        }
        elseif ($mode -eq 'Manual') {
            Set-Service -Name ([string]$svc.Name) -StartupType Manual -ErrorAction SilentlyContinue
        }
        elseif ($mode -eq 'Disabled') {
            Set-Service -Name ([string]$svc.Name) -StartupType Disabled -ErrorAction SilentlyContinue
        }

        if ([string]$svc.State -eq 'Running') {
            Start-Service -Name ([string]$svc.Name) -ErrorAction SilentlyContinue
        }
        else {
            Stop-Service -Name ([string]$svc.Name) -Force -ErrorAction SilentlyContinue
        }
    }

    foreach ($task in @($baseline.Tasks)) {
        if ([string]$task.State -eq 'Disabled') {
            Disable-ScheduledTask `
                -TaskName ([string]$task.TaskName) `
                -TaskPath ([string]$task.TaskPath) `
                -ErrorAction SilentlyContinue | Out-Null
        }
        else {
            Enable-ScheduledTask `
                -TaskName ([string]$task.TaskName) `
                -TaskPath ([string]$task.TaskPath) `
                -ErrorAction SilentlyContinue | Out-Null
        }
    }

    # If the update mechanism created new services/tasks after the first baseline,
    # do not leave objects disabled by this project. New services are returned to
    # Manual and new tasks are enabled because no earlier state exists to restore.
    $baselineServiceNames = @($baseline.Services | ForEach-Object { [string]$_.Name })
    foreach ($svc in (Get-EdgeUpdateServices)) {
        if ($baselineServiceNames -notcontains [string]$svc.Name) {
            Set-Service -Name ([string]$svc.Name) -StartupType Manual -ErrorAction SilentlyContinue
        }
    }

    $baselineTaskKeys = @(
        $baseline.Tasks | ForEach-Object {
            ([string]$_.TaskPath) + ([string]$_.TaskName)
        }
    )
    foreach ($task in (Get-EdgeUpdateTasks)) {
        $key = ([string]$task.TaskPath) + ([string]$task.TaskName)
        if ($baselineTaskKeys -notcontains $key) {
            Enable-ScheduledTask `
                -TaskName $task.TaskName `
                -TaskPath $task.TaskPath `
                -ErrorAction SilentlyContinue | Out-Null
        }
    }
}

function Set-StrictSharedUpdaterBlockInternal {
    Set-DwordPolicy -Name 'AutoUpdateCheckPeriodMinutes' -Value 0
    Set-DwordPolicy -Name 'UpdaterExperimentationAndConfigurationServiceControl' -Value 0
    Disable-EdgeUpdateServicesAndTasks
    Set-StrictFirewallBlock
    Set-HostsBlock
}

function Remove-StrictSharedUpdaterBlockInternal {
    Restore-PolicyNames -Names $StrictPolicyNames
    Restore-EdgeUpdateServicesAndTasks
    Remove-FirewallGroup -GroupName $UpdaterFirewallGroup
    Remove-HostsBlock
}

function Get-LocalAppLockerXmlText {
    if (-not (Get-Command Get-AppLockerPolicy -ErrorAction SilentlyContinue)) {
        return $null
    }

    try {
        return [string](Get-AppLockerPolicy -Local -Xml)
    }
    catch {
        return $null
    }
}

function Test-RuleOwnedByProject {
    param([System.Xml.XmlNode]$Node)

    if ($null -eq $Node.Attributes['Name']) {
        return $false
    }

    $name = [string]$Node.Attributes['Name'].Value

    if ($name.StartsWith($RulePrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        return $true
    }

    # Only exact legacy names created by earlier builds are considered project-owned.
    # Do not treat every "S2O ..." AppLocker rule as ours because other projects may use it.
    foreach ($legacyName in $LegacyRuleNames) {
        if ($name.Equals($legacyName, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }

    return $false
}

function Test-AppLockerHasForeignRules {
    $text = Get-LocalAppLockerXmlText

    if ([string]::IsNullOrWhiteSpace($text)) {
        return $false
    }

    try {
        [xml]$xml = $text
        $nodes = $xml.SelectNodes('/AppLockerPolicy/RuleCollection/*')

        foreach ($node in @($nodes)) {
            if (-not (Test-RuleOwnedByProject -Node $node)) {
                return $true
            }
        }

        return $false
    }
    catch {
        return $true
    }
}

function New-SafeAppLockerXml {
    param([string]$Path)

    $exeAllowId = [guid]::NewGuid().Guid
    $exeDenyId = [guid]::NewGuid().Guid
    $exeDenyVersionedId = [guid]::NewGuid().Guid
    $appxAllowId = [guid]::NewGuid().Guid

    $xml = @"
<AppLockerPolicy Version="1">
  <RuleCollection Type="Exe" EnforcementMode="Enabled">
    <FilePathRule Id="$exeAllowId" Name="$RulePrefix - Allow all EXE except explicit deny" Description="Compatibility allow rule" UserOrGroupSid="S-1-1-0" Action="Allow">
      <Conditions>
        <FilePathCondition Path="*" />
      </Conditions>
    </FilePathRule>
    <FilePathRule Id="$exeDenyId" Name="$RulePrefix - Block Edge executable" Description="Edge execution block" UserOrGroupSid="S-1-1-0" Action="Deny">
      <Conditions>
        <FilePathCondition Path="*\Microsoft\Edge\Application\msedge.exe" />
      </Conditions>
    </FilePathRule>
    <FilePathRule Id="$exeDenyVersionedId" Name="$RulePrefix - Block versioned Edge executable" Description="Backup Edge execution block" UserOrGroupSid="S-1-1-0" Action="Deny">
      <Conditions>
        <FilePathCondition Path="*\Microsoft\Edge\Application\*\msedge.exe" />
      </Conditions>
    </FilePathRule>
  </RuleCollection>
  <RuleCollection Type="Appx" EnforcementMode="Enabled">
    <FilePublisherRule Id="$appxAllowId" Name="$RulePrefix - Allow all signed packaged apps" Description="Compatibility allow rule for signed packaged apps" UserOrGroupSid="S-1-1-0" Action="Allow">
      <Conditions>
        <FilePublisherCondition PublisherName="*" ProductName="*" BinaryName="*">
          <BinaryVersionRange LowSection="0.0.0.0" HighSection="*" />
        </FilePublisherCondition>
      </Conditions>
    </FilePublisherRule>
  </RuleCollection>
</AppLockerPolicy>
"@

    Set-Content -LiteralPath $Path -Value $xml -Encoding UTF8
}

function Test-SafeAppLockerPolicyFile {
    param([Parameter(Mandatory=$true)][string]$Path)

    try {
        [xml]$xml = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop

        $appxAllow = $xml.SelectSingleNode(
            '/AppLockerPolicy/RuleCollection[@Type="Appx" and @EnforcementMode="Enabled"]/' +
            'FilePublisherRule[@Action="Allow"]/Conditions/' +
            'FilePublisherCondition[@PublisherName="*" and @ProductName="*" and @BinaryName="*"]'
        )

        if ($null -eq $appxAllow) {
            return $false
        }

        $corePaths = @(
            (Join-Path $env:SystemRoot 'System32\cmd.exe'),
            (Join-Path $env:SystemRoot 'System32\reg.exe'),
            (Join-Path $env:SystemRoot 'explorer.exe'),
            (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe')
        ) | Where-Object { Test-Path -LiteralPath $_ }

        if ((Get-Command Test-AppLockerPolicy -ErrorAction SilentlyContinue) -and
            $corePaths.Count -gt 0) {
            $blocked = @(
                Test-AppLockerPolicy `
                    -XmlPolicy $Path `
                    -Path $corePaths `
                    -User 'S-1-1-0' `
                    -Filter Denied,DeniedByDefault `
                    -ErrorAction Stop
            )

            if ($blocked.Count -gt 0) {
                return $false
            }
        }

        return $true
    }
    catch {
        return $false
    }
}

function Set-SafeAppLockerBlock {
    if (-not (Get-Command Set-AppLockerPolicy -ErrorAction SilentlyContinue)) {
        Write-Log -Message 'AppLocker cmdlets are unavailable.' -Level 'WARN'
        return $false
    }

    # If only legacy project rules exist, restore the pre-project baseline first.
    if (-not (Test-AppLockerHasForeignRules)) {
        $current = Get-LocalAppLockerXmlText
        if ($current -and $current -match 'S2O ') {
            if (Test-Path -LiteralPath $AppLockerBaselinePath) {
                try {
                    Set-AppLockerPolicy -XmlPolicy $AppLockerBaselinePath
                }
                catch {
                }
            }
        }
    }

    if (Test-AppLockerHasForeignRules) {
        Write-Log -Message (T 'ForeignAppLocker') -Level 'WARN'
        return $false
    }

    $temp = Join-Path $env:TEMP ('S2O-Edge-Setup-Guard-' + [guid]::NewGuid().Guid + '.xml')

    try {
        New-SafeAppLockerXml -Path $temp

        if (-not (Test-SafeAppLockerPolicyFile -Path $temp)) {
            throw (T 'AppLockerPreflightFailed')
        }

        Set-AppLockerPolicy -XmlPolicy $temp

        & sc.exe config AppIDSvc start= auto | Out-Null
        Start-Service -Name AppIDSvc -ErrorAction SilentlyContinue

        Write-Log -Message (T 'AppLockerSafe') -Level 'OK'
        return $true
    }
    catch {
        Write-Log -Message ((T 'Error') + ': ' + $_.Exception.Message) -Level 'ERROR'
        return $false
    }
    finally {
        Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
    }
}

function Remove-ProjectAppLockerRules {
    if (-not (Get-Command Set-AppLockerPolicy -ErrorAction SilentlyContinue)) {
        return
    }

    $text = Get-LocalAppLockerXmlText
    if ([string]::IsNullOrWhiteSpace($text)) {
        return
    }

    try {
        [xml]$xml = $text
        $collections = @($xml.SelectNodes('/AppLockerPolicy/RuleCollection'))

        foreach ($collection in $collections) {
            foreach ($node in @($collection.ChildNodes)) {
                if ($node.NodeType -eq [System.Xml.XmlNodeType]::Element -and
                    (Test-RuleOwnedByProject -Node $node)) {
                    [void]$collection.RemoveChild($node)
                }
            }

            $remaining = @($collection.ChildNodes | Where-Object {
                $_.NodeType -eq [System.Xml.XmlNodeType]::Element
            })

            if ($remaining.Count -eq 0) {
                [void]$collection.ParentNode.RemoveChild($collection)
            }
        }

        $temp = Join-Path $env:TEMP ('S2O-AppLocker-Remove-' + [guid]::NewGuid().Guid + '.xml')
        try {
            $xml.Save($temp)
            Set-AppLockerPolicy -XmlPolicy $temp
        }
        finally {
            Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
        }

        Write-Log -Message (T 'AppLockerRemoved') -Level 'OK'
    }
    catch {
        # Baseline is a safer fallback for the legacy project state.
        if (Test-Path -LiteralPath $AppLockerBaselinePath) {
            try {
                Set-AppLockerPolicy -XmlPolicy $AppLockerBaselinePath
            }
            catch {
            }
        }
    }
}

function Restore-AppIDSvcState {
    if (-not (Test-Path -LiteralPath $BaselinePath)) {
        return
    }

    try {
        $baseline = Get-Content -LiteralPath $BaselinePath -Raw | ConvertFrom-Json

        foreach ($svc in @($baseline.AppIDSvc)) {
            $mode = [string]$svc.StartMode

            if ($mode -eq 'Auto') {
                Set-Service -Name AppIDSvc -StartupType Automatic -ErrorAction SilentlyContinue
            }
            elseif ($mode -eq 'Manual') {
                Set-Service -Name AppIDSvc -StartupType Manual -ErrorAction SilentlyContinue
            }
            elseif ($mode -eq 'Disabled') {
                Set-Service -Name AppIDSvc -StartupType Disabled -ErrorAction SilentlyContinue
            }

            if ([string]$svc.State -eq 'Running') {
                Start-Service -Name AppIDSvc -ErrorAction SilentlyContinue
            }
        }
    }
    catch {
    }
}

function Stop-EdgeBrowser {
    Get-Process -Name msedge -ErrorAction SilentlyContinue |
        Stop-Process -Force -ErrorAction SilentlyContinue
}

function Get-EdgeSetupExecutables {
    $roots = @()

    if ($env:ProgramFiles) {
        $roots += Join-Path $env:ProgramFiles 'Microsoft\Edge\Application'
    }

    $pf86 = ${env:ProgramFiles(x86)}
    if ($pf86) {
        $roots += Join-Path $pf86 'Microsoft\Edge\Application'
    }

    if ($env:LOCALAPPDATA) {
        $roots += Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\Application'
    }

    $result = @()

    foreach ($root in ($roots | Select-Object -Unique)) {
        if (Test-Path -LiteralPath $root) {
            $result += Get-ChildItem `
                -LiteralPath $root `
                -Filter setup.exe `
                -Recurse `
                -Force `
                -ErrorAction SilentlyContinue |
                Where-Object { $_.FullName -match '\\Installer\\setup\.exe$' }
        }
    }

    return @($result | Sort-Object FullName -Descending -Unique)
}

function Try-UninstallEdge {
    Stop-EdgeBrowser

    foreach ($setup in @(Get-EdgeSetupExecutables)) {
        try {
            $args = @(
                '--uninstall',
                '--system-level',
                '--verbose-logging',
                '--force-uninstall'
            )

            Start-Process `
                -FilePath $setup.FullName `
                -ArgumentList $args `
                -Wait `
                -WindowStyle Hidden | Out-Null
        }
        catch {
        }
    }
}

function Remove-WatchdogTasks {
    foreach ($taskName in @($WatchdogStartupTask, $WatchdogHourlyTask)) {
        $task = Get-ScheduledTask `
            -TaskName $taskName `
            -TaskPath '\' `
            -ErrorAction SilentlyContinue

        if ($null -ne $task) {
            Unregister-ScheduledTask `
                -TaskName $taskName `
                -TaskPath '\' `
                -Confirm:$false `
                -ErrorAction SilentlyContinue
        }
    }
}

function Install-Watchdog {
    if ($NoWatchdog) {
        Remove-WatchdogTasks
        Remove-Item -LiteralPath $DeployedScriptPath -Force -ErrorAction SilentlyContinue
        return
    }

    Ensure-DataRoot
    Copy-Item -LiteralPath $PSCommandPath -Destination $DeployedScriptPath -Force

    Remove-WatchdogTasks

    $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $args = '-NoProfile -ExecutionPolicy Bypass -File "' + $DeployedScriptPath + '" -Mode Enforce -Language ' + $Script:CurrentLanguage

    $action = New-ScheduledTaskAction -Execute $psExe -Argument $args
    $principal = New-ScheduledTaskPrincipal `
        -UserId 'SYSTEM' `
        -LogonType ServiceAccount `
        -RunLevel Highest
    $settings = New-ScheduledTaskSettingsSet `
        -StartWhenAvailable `
        -MultipleInstances IgnoreNew

    $startupTrigger = New-ScheduledTaskTrigger -AtStartup
    $hourlyTrigger = New-ScheduledTaskTrigger `
        -Once `
        -At ((Get-Date).AddMinutes(2)) `
        -RepetitionInterval (New-TimeSpan -Hours 1) `
        -RepetitionDuration (New-TimeSpan -Days 3650)

    Register-ScheduledTask `
        -TaskName $WatchdogStartupTask `
        -TaskPath '\' `
        -Action $action `
        -Trigger $startupTrigger `
        -Principal $principal `
        -Settings $settings `
        -Force | Out-Null

    Register-ScheduledTask `
        -TaskName $WatchdogHourlyTask `
        -TaskPath '\' `
        -Action $action `
        -Trigger $hourlyTrigger `
        -Principal $principal `
        -Settings $settings `
        -Force | Out-Null
}

function Apply-BaseBlock {
    Set-BasePolicies
    Set-BrowserFirewallBlock
    Stop-EdgeBrowser
}

function Apply-SelectedRules {
    param(
        [bool]$DoAppLocker,
        [bool]$DoStrict,
        [bool]$DoAccept,
        [bool]$DoAutoRemove
    )

    Save-BaselineIfNeeded
    $config = Get-Config

    Apply-BaseBlock
    $config.BaseEnabled = $true

    if ($DoAccept) {
        $config.AcceptSharedUpdaterImpact = $true
    }

    if ($DoStrict) {
        if (-not $config.AcceptSharedUpdaterImpact) {
            Write-Log -Message (T 'NeedImpact') -Level 'WARN'
        }
        else {
            Set-StrictSharedUpdaterBlockInternal
            $config.StrictSharedUpdaterBlock = $true
        }
    }

    if ($DoAppLocker) {
        if (Set-SafeAppLockerBlock) {
            $config.EnableAppLockerBlock = $true
        }
    }

    if ($DoAutoRemove) {
        $config.AutoRemoveEdge = $true
        Try-UninstallEdge
    }

    Save-Config -Config $config
    Install-Watchdog
    return $config
}

function Remove-SelectedRules {
    param(
        [bool]$RemoveAppLocker,
        [bool]$RemoveStrict,
        [bool]$WithdrawAccept,
        [bool]$OpenInstall
    )

    $config = Get-Config

    if ($RemoveAppLocker) {
        Remove-ProjectAppLockerRules
        Restore-AppIDSvcState
        $config.EnableAppLockerBlock = $false
    }

    if ($RemoveStrict) {
        Remove-StrictSharedUpdaterBlockInternal
        $config.StrictSharedUpdaterBlock = $false
    }

    if ($WithdrawAccept) {
        if ($config.StrictSharedUpdaterBlock) {
            Remove-StrictSharedUpdaterBlockInternal
            $config.StrictSharedUpdaterBlock = $false
        }
        $config.AcceptSharedUpdaterImpact = $false
    }

    if ($OpenInstall) {
        try {
            Start-Process 'ms-windows-store://search/?query=Edge'
            Write-Host (T 'StoreOpened') -ForegroundColor Green
        }
        catch {
            Write-Host ((T 'Error') + ': ' + $_.Exception.Message) -ForegroundColor Red
        }
    }

    Save-Config -Config $config
    Install-Watchdog
}

function Initialize-Project {
    Remove-WatchdogTasks

    Restore-PolicyNames -Names @(
        $InstallPolicyName,
        $UpdatePolicyName,
        'AutoUpdateCheckPeriodMinutes',
        'UpdaterExperimentationAndConfigurationServiceControl'
    )

    Remove-FirewallGroup -GroupName $BrowserFirewallGroup
    Remove-FirewallGroup -GroupName $UpdaterFirewallGroup
    Remove-HostsBlock
    Restore-EdgeUpdateServicesAndTasks
    Remove-ProjectAppLockerRules
    Restore-AppIDSvcState

    Remove-Item -LiteralPath $ConfigPath -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $DeployedScriptPath -Force -ErrorAction SilentlyContinue

    Write-Host (T 'Initialized') -ForegroundColor Green
    Write-Host (T 'RestartRecommended') -ForegroundColor Yellow
}

function Invoke-MaxProfile {
    $result = Apply-SelectedRules `
        -DoAppLocker $true `
        -DoStrict $true `
        -DoAccept $true `
        -DoAutoRemove $true

    $complete = (
        [bool]$result.BaseEnabled -and
        [bool]$result.EnableAppLockerBlock -and
        [bool]$result.StrictSharedUpdaterBlock -and
        [bool]$result.AcceptSharedUpdaterImpact -and
        [bool]$result.AutoRemoveEdge
    )

    if ($complete) {
        Write-Host (T 'MaxApplied') -ForegroundColor Green
    }
    else {
        Write-Host (T 'MaxPartial') -ForegroundColor Yellow
    }
}

function Invoke-Enforce {
    $config = Get-Config

    if ([bool]$config.BaseEnabled) {
        Apply-BaseBlock
    }

    if ([bool]$config.StrictSharedUpdaterBlock -and
        [bool]$config.AcceptSharedUpdaterImpact) {
        Set-StrictSharedUpdaterBlockInternal
    }

    if ([bool]$config.EnableAppLockerBlock) {
        [void](Set-SafeAppLockerBlock)
    }

    if ([bool]$config.AutoRemoveEdge) {
        Try-UninstallEdge
    }
}

function Get-BooleanText {
    param([bool]$Value)
    if ($Value) { return T 'Enabled' }
    return T 'Disabled'
}

function Show-Status {
    $config = Get-Config

    Write-Host ''
    Write-Host ('=== ' + (T 'StatusHeader') + ' / v' + $ProjectVersion + ' ===') -ForegroundColor Cyan
    Write-Host ((T 'BaseStatus') + ' : ' + (Get-BooleanText ([bool]$config.BaseEnabled)))
    Write-Host ((T 'AppLockerStatus') + ' : ' + (Get-BooleanText ([bool]$config.EnableAppLockerBlock)))
    Write-Host ((T 'StrictStatus') + ' : ' + (Get-BooleanText ([bool]$config.StrictSharedUpdaterBlock)))
    Write-Host ((T 'AcceptStatus') + ' : ' + (Get-BooleanText ([bool]$config.AcceptSharedUpdaterImpact)))
    Write-Host ((T 'AutoRemoveStatus') + ' : ' + (Get-BooleanText ([bool]$config.AutoRemoveEdge)))

    $watchdogCount = 0
    foreach ($taskName in @($WatchdogStartupTask, $WatchdogHourlyTask)) {
        if (Get-ScheduledTask -TaskName $taskName -TaskPath '\' -ErrorAction SilentlyContinue) {
            $watchdogCount++
        }
    }

    Write-Host ((T 'WatchdogStatus') + ' : ' + (Get-BooleanText ($watchdogCount -gt 0)))
    Write-Host ''
}

function Show-RuleDescriptions {
    Write-Host ''
    for ($i = 1; $i -le 4; $i++) {
        Write-Host ('[' + $i + '] ' + (T ('Rule' + $i))) -ForegroundColor Cyan
        Write-Host (T ('Desc' + $i))
        Write-Host ''
    }
}

function Show-CommandHelp {
    Write-Host ''
    Write-Host ((T 'HelpIntro') + ' / v' + $ProjectVersion) -ForegroundColor Cyan
    Write-Host ''
    Write-Host '.\Edge-Install-Blocker.ps1'
    Write-Host '  -> Interactive menu'
    Write-Host ''
    Write-Host '-Mode Menu|Apply|Remove|Max|Initialize|Status|Explain|Help|Enforce'
    Write-Host '-Language auto|en|ja|zh|ko|fr|de|es|si'
    Write-Host ''
    Write-Host '-EnableAppLockerBlock'
    Write-Host '  ' (T 'Desc1')
    Write-Host ''
    Write-Host '-StrictSharedUpdaterBlock'
    Write-Host '  ' (T 'Desc2')
    Write-Host ''
    Write-Host '-AcceptSharedUpdaterImpact'
    Write-Host '  ' (T 'Desc3')
    Write-Host ''
    Write-Host '-AutoRemoveEdge'
    Write-Host '  ' (T 'Desc4')
    Write-Host ''
    Write-Host '-DisableAppLockerBlock'
    Write-Host '-DisableStrictSharedUpdaterBlock'
    Write-Host '-ForbidAcceptSharedUpdaterImpact'
    Write-Host '-InstallEdge'
    Write-Host '-NoWatchdog'
    Write-Host ''
    Write-Host 'Examples:'
    Write-Host '.\Edge-Install-Blocker.ps1 -Mode Status'
    Write-Host '.\Edge-Install-Blocker.ps1 -Mode Max'
    Write-Host '.\Edge-Install-Blocker.ps1 -Mode Apply -EnableAppLockerBlock'
    Write-Host '.\Edge-Install-Blocker.ps1 -Mode Apply -StrictSharedUpdaterBlock -AcceptSharedUpdaterImpact'
    Write-Host '.\Edge-Install-Blocker.ps1 -Mode Remove -DisableAppLockerBlock'
    Write-Host '.\Edge-Install-Blocker.ps1 -Mode Initialize'
    Write-Host ''
}

function Read-MultiSelection {
    $raw = Read-Host (T 'PromptMulti')
    $set = @{}

    foreach ($part in ($raw -split '[,，\s]+')) {
        $n = 0
        if ([int]::TryParse($part, [ref]$n)) {
            $set[[string]$n] = $true
        }
    }

    return $set
}

function Show-LanguageMenu {
    Write-Host ''
    Write-Host '[1] 日本語'
    Write-Host '[2] English'
    Write-Host '[3] 中文'
    Write-Host '[4] 한국어'
    Write-Host '[5] Français'
    Write-Host '[6] Deutsch'
    Write-Host '[7] Español'
    Write-Host '[8] සිංහල'

    $choice = Read-Host (T 'PromptSelect')

    $map = @{
        '1' = 'ja'
        '2' = 'en'
        '3' = 'zh'
        '4' = 'ko'
        '5' = 'fr'
        '6' = 'de'
        '7' = 'es'
        '8' = 'si'
    }

    if ($map.ContainsKey($choice)) {
        Set-CurrentLanguage -Code $map[$choice]
        $config = Get-Config
        $config.Language = $Script:CurrentLanguage
        Save-Config -Config $config
        Write-Host (T 'LanguageSaved') -ForegroundColor Green
    }
    else {
        Write-Host (T 'Invalid') -ForegroundColor Yellow
    }
}

function Show-ApplyMenu {
    Write-Host ''
    Write-Host ('[1] ' + (T 'Rule1'))
    Write-Host ('[2] ' + (T 'Rule2'))
    Write-Host ('[3] ' + (T 'Rule3'))
    Write-Host ('[4] ' + (T 'Rule4'))

    $sel = Read-MultiSelection

    Apply-SelectedRules `
        -DoAppLocker $sel.ContainsKey('1') `
        -DoStrict $sel.ContainsKey('2') `
        -DoAccept $sel.ContainsKey('3') `
        -DoAutoRemove $sel.ContainsKey('4') | Out-Null

    Write-Host (T 'Applied') -ForegroundColor Green
}

function Show-RemoveMenu {
    Write-Host ''
    Write-Host ('[1] ' + (T 'Disable1'))
    Write-Host ('[2] ' + (T 'Disable2'))
    Write-Host ('[3] ' + (T 'Disable3'))
    Write-Host ('[4] ' + (T 'Disable4'))

    $sel = Read-MultiSelection

    Remove-SelectedRules `
        -RemoveAppLocker $sel.ContainsKey('1') `
        -RemoveStrict $sel.ContainsKey('2') `
        -WithdrawAccept $sel.ContainsKey('3') `
        -OpenInstall $sel.ContainsKey('4')

    Write-Host (T 'Removed') -ForegroundColor Green
}


function Get-UserDownloadsFolder {
    try {
        $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
        $name = '{374DE290-123F-4565-9164-39C4925E467B}'
        $value = Get-ItemPropertyValue -Path $key -Name $name -ErrorAction Stop

        if (-not [string]::IsNullOrWhiteSpace([string]$value)) {
            return [Environment]::ExpandEnvironmentVariables([string]$value)
        }
    }
    catch {
    }

    $profile = [Environment]::GetFolderPath('UserProfile')
    if ([string]::IsNullOrWhiteSpace($profile)) {
        $profile = $env:USERPROFILE
    }

    return (Join-Path $profile 'Downloads')
}

function Get-UserDocumentsFolder {
    $path = [Environment]::GetFolderPath('MyDocuments')

    if ([string]::IsNullOrWhiteSpace($path)) {
        $profile = [Environment]::GetFolderPath('UserProfile')
        if ([string]::IsNullOrWhiteSpace($profile)) {
            $profile = $env:USERPROFILE
        }
        $path = Join-Path $profile 'Documents'
    }

    return $path
}

function Get-UserDesktopFolder {
    $path = [Environment]::GetFolderPath('Desktop')

    if ([string]::IsNullOrWhiteSpace($path)) {
        $profile = [Environment]::GetFolderPath('UserProfile')
        if ([string]::IsNullOrWhiteSpace($profile)) {
            $profile = $env:USERPROFILE
        }
        $path = Join-Path $profile 'Desktop'
    }

    return $path
}

function Ensure-ChromiumPaths {
    $config = Get-Config

    if ([string]::IsNullOrWhiteSpace([string]$config.ChromiumDownloadPath)) {
        $config.ChromiumDownloadPath = Get-UserDownloadsFolder
    }

    if ([string]::IsNullOrWhiteSpace([string]$config.ChromiumInstallPath)) {
        $config.ChromiumInstallPath = Get-UserDocumentsFolder
    }

    foreach ($path in @([string]$config.ChromiumDownloadPath, [string]$config.ChromiumInstallPath)) {
        try {
            if (-not (Test-Path -LiteralPath $path)) {
                New-Item -ItemType Directory -Path $path -Force | Out-Null
            }
        }
        catch {
            throw (T 'ChromiumPathInvalid')
        }
    }

    Save-Config -Config $config
    return $config
}

function Get-ChromiumDownloadInfo {
    $arch = [string]$env:PROCESSOR_ARCHITECTURE
    $nativeArch = [string]$env:PROCESSOR_ARCHITEW6432
    if (-not [string]::IsNullOrWhiteSpace($nativeArch)) {
        $arch = $nativeArch
    }

    if (-not [Environment]::Is64BitOperatingSystem) {
        return [pscustomobject]@{
            Platform = 'Windows x86'
            Code = 'Win'
            Url = $ChromiumDownloadX86
            FileName = 'Chromium-latest-Win.zip'
        }
    }

    # The specified download service exposes Windows x86 and x64 snapshots.
    # Windows on ARM can run x64 applications through Windows 11 x64 emulation,
    # so ARM64 falls back to the x64 snapshot.
    $platformName = 'Windows x64'
    if ($arch -eq 'ARM64') {
        $platformName = 'Windows ARM64 -> x64 snapshot'
    }

    return [pscustomobject]@{
        Platform = $platformName
        Code = 'Win_x64'
        Url = $ChromiumDownloadX64
        FileName = 'Chromium-latest-Win_x64.zip'
    }
}

function Test-ZipArchive {
    param([Parameter(Mandatory=$true)][string]$Path)

    try {
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
        $archive = [System.IO.Compression.ZipFile]::OpenRead($Path)
        try {
            return ($archive.Entries.Count -gt 0)
        }
        finally {
            $archive.Dispose()
        }
    }
    catch {
        return $false
    }
}

function Invoke-ChromiumDownload {
    param(
        [Parameter(Mandatory=$true)][string]$Url,
        [Parameter(Mandatory=$true)][string]$Destination
    )

    $parent = Split-Path -Parent $Destination
    if (-not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }

    $partial = $Destination + '.partial'
    Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue

    try {
        [Net.ServicePointManager]::SecurityProtocol = `
            [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

        Write-Host (T 'ChromiumDownloading') -ForegroundColor Cyan

        $wc = New-Object System.Net.WebClient
        try {
            $wc.Headers['User-Agent'] = 'Edge Setup Guard Chromium Downloader'
            $wc.DownloadFile($Url, $partial)
        }
        finally {
            $wc.Dispose()
        }

        if (-not (Test-ZipArchive -Path $partial)) {
            Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
            throw (T 'ChromiumInvalidZip')
        }

        Move-Item -LiteralPath $partial -Destination $Destination -Force
        Write-Host ((T 'ChromiumDownloaded') + ': ' + $Destination) -ForegroundColor Green
        return $Destination
    }
    catch {
        Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
        throw ((T 'ChromiumDownloadError') + ': ' + $_.Exception.Message)
    }
}

function Install-ChromiumPortable {
    param(
        [Parameter(Mandatory=$true)][string]$ZipPath,
        [Parameter(Mandatory=$true)][string]$InstallBase
    )

    if (-not (Test-ZipArchive -Path $ZipPath)) {
        throw (T 'ChromiumInvalidZip')
    }

    if (-not (Test-Path -LiteralPath $InstallBase)) {
        New-Item -ItemType Directory -Path $InstallBase -Force | Out-Null
    }

    $destination = Join-Path $InstallBase 'Chromium'
    $extractRoot = Join-Path $InstallBase ('Chromium.__extract_' + [guid]::NewGuid().Guid)

    try {
        Write-Host (T 'ChromiumExtracting') -ForegroundColor Cyan
        Expand-Archive -LiteralPath $ZipPath -DestinationPath $extractRoot -Force

        $chrome = Get-ChildItem -LiteralPath $extractRoot -Filter 'chrome.exe' -File -Recurse -ErrorAction SilentlyContinue |
            Select-Object -First 1

        if ($null -eq $chrome) {
            throw (T 'ChromiumChromeMissing')
        }

        $sourceFolder = $chrome.Directory.FullName

        if (Test-Path -LiteralPath $destination) {
            Get-Process -Name chrome -ErrorAction SilentlyContinue |
                Where-Object {
                    try { $_.Path -like ((Join-Path $destination '*')) } catch { $false }
                } |
                Stop-Process -Force -ErrorAction SilentlyContinue

            $backup = Join-Path $InstallBase ('Chromium.backup-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
            Move-Item -LiteralPath $destination -Destination $backup -Force
            Write-Host ((T 'ChromiumOldBackup') + ': ' + $backup) -ForegroundColor Yellow
        }

        Move-Item -LiteralPath $sourceFolder -Destination $destination -Force

        $targetExe = Join-Path $destination 'chrome.exe'
        if (-not (Test-Path -LiteralPath $targetExe)) {
            throw (T 'ChromiumChromeMissing')
        }

        $desktop = Get-UserDesktopFolder
        if (-not (Test-Path -LiteralPath $desktop)) {
            New-Item -ItemType Directory -Path $desktop -Force | Out-Null
        }

        $shortcutPath = Join-Path $desktop 'Chromium.lnk'
        $shell = New-Object -ComObject WScript.Shell
        try {
            $shortcut = $shell.CreateShortcut($shortcutPath)
            $shortcut.TargetPath = $targetExe
            $shortcut.WorkingDirectory = $destination
            $shortcut.IconLocation = $targetExe + ',0'
            $shortcut.Description = 'Chromium'
            $shortcut.Save()
        }
        finally {
            if ($null -ne $shell) {
                [void][Runtime.InteropServices.Marshal]::ReleaseComObject($shell)
            }
        }

        Write-Host ((T 'ChromiumInstalled') + ': ' + $destination) -ForegroundColor Green
        Write-Host ((T 'ChromiumShortcut') + ': ' + $shortcutPath) -ForegroundColor Green

        return $targetExe
    }
    finally {
        if (Test-Path -LiteralPath $extractRoot) {
            Remove-Item -LiteralPath $extractRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

function Set-ChromiumPathsInteractive {
    $config = Ensure-ChromiumPaths

    Write-Host ''
    Write-Host ((T 'ChromiumCurrentDownload') + ': ' + [string]$config.ChromiumDownloadPath)
    Write-Host ((T 'ChromiumCurrentInstall') + ': ' + [string]$config.ChromiumInstallPath)
    Write-Host ''

    $downloadInput = Read-Host (T 'ChromiumPromptDownload')
    $installInput = Read-Host (T 'ChromiumPromptInstall')

    if (-not [string]::IsNullOrWhiteSpace($downloadInput)) {
        $config.ChromiumDownloadPath = [Environment]::ExpandEnvironmentVariables($downloadInput.Trim().Trim([char]34))
    }

    if (-not [string]::IsNullOrWhiteSpace($installInput)) {
        $config.ChromiumInstallPath = [Environment]::ExpandEnvironmentVariables($installInput.Trim().Trim([char]34))
    }

    foreach ($path in @([string]$config.ChromiumDownloadPath, [string]$config.ChromiumInstallPath)) {
        try {
            if (-not (Test-Path -LiteralPath $path)) {
                New-Item -ItemType Directory -Path $path -Force | Out-Null
            }
        }
        catch {
            throw (T 'ChromiumPathInvalid')
        }
    }

    Save-Config -Config $config
    Write-Host (T 'ChromiumPathsSaved') -ForegroundColor Green
}

function Show-ChromiumMenu {
    while ($true) {
        Clear-Host

        $config = Ensure-ChromiumPaths
        $info = Get-ChromiumDownloadInfo

        Write-Host ('=== ' + (T 'ChromiumTitle') + ' ===') -ForegroundColor Cyan
        Write-Host ((T 'ChromiumSource') + ': ' + $ChromiumSourceBase)
        Write-Host ((T 'ChromiumArchitecture') + ': ' + $info.Platform)
        Write-Host (T 'ChromiumWarning') -ForegroundColor Yellow
        Write-Host ''
        Write-Host ((T 'ChromiumCurrentDownload') + ': ' + [string]$config.ChromiumDownloadPath)
        Write-Host ((T 'ChromiumCurrentInstall') + ': ' + [string]$config.ChromiumInstallPath)
        Write-Host ''
        Write-Host ('[1] ' + (T 'ChromiumRun'))
        Write-Host ('[2] ' + (T 'ChromiumDownloadOnly'))
        Write-Host ('[3] ' + (T 'ChromiumPaths'))
        Write-Host ('[0] ' + (T 'ChromiumBack'))
        Write-Host ''

        $choice = Read-Host (T 'PromptSelect')

        try {
            switch ($choice) {
                '1' {
                    $config = Ensure-ChromiumPaths
                    $info = Get-ChromiumDownloadInfo
                    $zipPath = Join-Path ([string]$config.ChromiumDownloadPath) $info.FileName

                    Invoke-ChromiumDownload -Url $info.Url -Destination $zipPath | Out-Null
                    $chromeExe = Install-ChromiumPortable -ZipPath $zipPath -InstallBase ([string]$config.ChromiumInstallPath)

                    Write-Host (T 'ChromiumLaunching') -ForegroundColor Cyan
                    Start-Process -FilePath $chromeExe -WorkingDirectory (Split-Path -Parent $chromeExe)
                    Pause-Menu
                    return
                }
                '2' {
                    $config = Ensure-ChromiumPaths
                    $info = Get-ChromiumDownloadInfo
                    $zipPath = Join-Path ([string]$config.ChromiumDownloadPath) $info.FileName

                    Invoke-ChromiumDownload -Url $info.Url -Destination $zipPath | Out-Null
                    Pause-Menu
                    return
                }
                '3' {
                    Set-ChromiumPathsInteractive
                    Pause-Menu
                    return
                }
                '0' {
                    return
                }
                default {
                    Write-Host (T 'Invalid') -ForegroundColor Yellow
                    Start-Sleep -Seconds 1
                }
            }
        }
        catch {
            Write-Host ((T 'Error') + ': ' + $_.Exception.Message) -ForegroundColor Red
            Pause-Menu
        }
    }
}


function Pause-Menu {
    [void](Read-Host (T 'PromptContinue'))
}

function Show-MainMenu {
    while ($true) {
        Clear-Host

        Write-Host ('=== ' + (T 'Title') + ' v' + $ProjectVersion + ' ===') -ForegroundColor Cyan
        Write-Host (T 'Subtitle')
        Write-Host ''
        Write-Host ('[1] ' + (T 'MenuLanguage'))
        Write-Host ('[2] ' + (T 'MenuInitialize'))
        Write-Host ('[3] ' + (T 'MenuMax'))
        Write-Host ('[4] ' + (T 'MenuStatus'))
        Write-Host ('[5] ' + (T 'MenuApply'))
        Write-Host ('[6] ' + (T 'MenuRemove'))
        Write-Host ('[7] ' + (T 'MenuExplain'))
        Write-Host ('[8] ' + (T 'MenuHelp'))
        Write-Host ('[9] ' + (T 'MenuChromium'))
        Write-Host ('[0] ' + (T 'MenuExit'))
        Write-Host ''

        $choice = Read-Host (T 'PromptSelect')

        try {
            switch ($choice) {
                '1' { Show-LanguageMenu; Pause-Menu }
                '2' { Initialize-Project; Pause-Menu }
                '3' { Invoke-MaxProfile; Pause-Menu }
                '4' { Show-Status; Pause-Menu }
                '5' { Show-ApplyMenu; Pause-Menu }
                '6' { Show-RemoveMenu; Pause-Menu }
                '7' { Show-RuleDescriptions; Pause-Menu }
                '8' { Show-CommandHelp; Pause-Menu }
                '9' { Show-ChromiumMenu }
                '0' { return }
                default { Write-Host (T 'Invalid') -ForegroundColor Yellow; Start-Sleep -Seconds 1 }
            }
        }
        catch {
            Write-Host ((T 'Error') + ': ' + $_.Exception.Message) -ForegroundColor Red
            Pause-Menu
        }
    }
}

Ensure-DataRoot

# If no explicit language parameter was provided, reuse the saved UI language when available.
if ($Language -eq 'auto' -and (Test-Path -LiteralPath $ConfigPath)) {
    try {
        $saved = Get-Config
        if ($saved.Language -and $Strings.ContainsKey([string]$saved.Language)) {
            Set-CurrentLanguage -Code ([string]$saved.Language)
        }
    }
    catch {
    }
}

switch ($Mode) {
    'Menu' {
        Show-MainMenu
    }

    'Apply' {
        Apply-SelectedRules `
            -DoAppLocker $EnableAppLockerBlock.IsPresent `
            -DoStrict $StrictSharedUpdaterBlock.IsPresent `
            -DoAccept $AcceptSharedUpdaterImpact.IsPresent `
            -DoAutoRemove $AutoRemoveEdge.IsPresent | Out-Null

        Write-Host (T 'Applied') -ForegroundColor Green
    }

    'Remove' {
        Remove-SelectedRules `
            -RemoveAppLocker $DisableAppLockerBlock.IsPresent `
            -RemoveStrict $DisableStrictSharedUpdaterBlock.IsPresent `
            -WithdrawAccept $ForbidAcceptSharedUpdaterImpact.IsPresent `
            -OpenInstall $InstallEdge.IsPresent

        Write-Host (T 'Removed') -ForegroundColor Green
    }

    'Max' {
        Invoke-MaxProfile
    }

    'Initialize' {
        Initialize-Project
    }

    'Status' {
        Show-Status
    }

    'Explain' {
        Show-RuleDescriptions
    }

    'Help' {
        Show-CommandHelp
    }

    'Enforce' {
        Invoke-Enforce
    }
}
