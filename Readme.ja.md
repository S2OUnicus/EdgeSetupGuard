[English](Readme.md) | [日本語](Readme.ja.md) | [中文](Readme.zh.md) | [한국어](Readme.kr.md) | [Español](Readme.sp.md)

# Edge 自動セットアップ監視ガード

**英語名:** Edge Setup Guard  
**バージョン:** 1.0.0  
**作者:** [@S2OUnicus](https://github.com/S2OUnicus)

EdgeブラウザがWindows 11上で意図せず再セットアップされることを複数のレイヤーで禁止し、選択した禁止状態をWatchdogで継続監視・再適用するPowerShellツールです。初期化、状態確認、個別解除、緊急修復、ブラウザを使わないChromium導入も統合しています。

## 適用環境

- Windows 11
- Windows PowerShell 5.1以降
- システム設定を変更する操作には管理者権限が必要
- AppLockerレイヤーを使用する場合のみAppLocker cmdletが必要
- FirewallレイヤーではWindows Defender Firewall cmdletを使用
- Chromium導入を使用する場合のみインターネット接続が必要

本体スクリプトはWindows PowerShell 5.1との互換性を考慮し、UTF-8 BOM付き・CRLFで保存しています。

## 使用方法

### 最初に確認：`.ps1`実行ポリシー

システム環境によっては、本プロジェクトが起動する前にPowerShellスクリプト自体の実行が禁止されている場合があります。これは本体の故障ではなく、OSのスクリプト実行ポリシーによるものです。

現在開いているPowerShellプロセスだけ一時的に許可する場合：

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

ダウンロードされたファイルにインターネット由来のブロック情報が付いている場合：

```powershell
Unblock-File -LiteralPath ".\Edge-Install-Blocker.ps1"
```

1回だけBypassで起動する場合：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\Edge-Install-Blocker.ps1"
```

`MachinePolicy`または`UserPolicy`が組織側で強制されている場合、Processスコープでは上書きできないことがあります。

本体を管理者権限なしで起動した場合は、通常のUAC確認画面を呼び出し、承認後に管理者権限で自分自身を再起動します。UACを迂回しません。

### 通常起動

```powershell
.\Edge-Install-Blocker.ps1
```

パラメータを付けずに実行するとインデックス画面を開きます。

## インデックス画面

1. 言語選択
2. 初期化
3. 一括禁止（最大構成）
4. 状態調べ
5. 禁止ルールを適用
6. 禁止ルールを解除
7. ルール説明
8. コマンドヘルプ
9. Chromiumをインストール
0. 退出

各操作またはサブ画面の処理が完了すると、退出を選択した場合を除きインデックス画面へ戻ります。

### 対応言語

メニューは以下の8言語に対応します。

- 日本語
- 英語
- 中国語
- 韓国語
- フランス語
- ドイツ語
- スペイン語
- シンハラ語

初回はシステムUI言語を判定して適用し、判定できない場合は英語を使用します。選択した言語は設定へ保存します。

## 禁止構成

### 基本構成

「禁止ルールを適用」または「一括禁止」を実行すると、まず基本レイヤーを適用します。

- Edge UpdaterのStable用インストールポリシーを禁止
- Stable用更新ポリシーを禁止
- 検出した`msedge.exe`の外向き通信をFirewallで遮断
- 実行中のEdgeブラウザプロセスを停止

4つの追加ルールを選択しなくても、この基本構成は適用されます。

### 追加ルール

#### 1. AppLocker実行拒否（`EnableAppLockerBlock`）

AppLockerでEdge実行ファイルの標準パスを拒否します。

v1.0.0の安全対策：

- 本プロジェクトと無関係な既存AppLockerルールを検出した場合、自動変更を拒否
- 自分のルールと判断する対象を、本版のルール名と既知の旧版ルール名だけに限定
- 署名済みパッケージアプリを許可する互換ルールを同時に構成
- 適用前にパッケージアプリ互換ルールを検査
- 適用前に`cmd.exe`、従来PowerShell、`reg.exe`、Explorerなどの緊急復旧に必要な実行ファイルが拒否されないことを事前検査
- 可能な場合、禁止適用前のローカルAppLockerポリシーをベースラインとして保存

#### 2. 共用Updater厳格遮断（`StrictSharedUpdaterBlock`）

Edgeと他コンポーネントが共用するUpdaterに追加遮断を行います。

- 検出したUpdaterサービスを停止・無効化
- 検出したUpdaterタスクを無効化
- Updater実行ファイルをFirewallで遮断
- 更新配信先をhostsで遮断
- 定期更新確認をポリシーで停止

**影響:** WebView2 Runtimeなど、同じ更新機構を使用するコンポーネントや依存アプリの更新にも影響する可能性があります。

#### 3. 共用Updater影響承認（`AcceptSharedUpdaterImpact`）

上記の影響を理解・承認した状態を保存します。厳格遮断はこの承認が有効でない限り適用しません。

この項目自体はソフトウェアを遮断するルールではありません。

#### 4. 既存Edgeを削除（`AutoRemoveEdge`）

検出したEdgeアプリケーションディレクトリからローカル`setup.exe`を探し、システムレベルの削除を試行します。Windowsの構成によっては成功しない場合があります。

この状態を有効にしている場合、Watchdog実行時にも削除を再試行します。

### 最大構成

「一括禁止（最大構成）」では以下をまとめて有効にします。

- 基本構成
- AppLocker実行拒否
- 共用Updater厳格遮断
- 共用Updater影響承認
- 既存Edge削除
- Watchdog

共用Updater厳格遮断は影響範囲が広いため、使用前にルール説明を確認してください。

## Watchdog

`-NoWatchdog`を指定しない限り、現在の本体スクリプトを次へコピーします。

```text
C:\ProgramData\S2O\EdgeInstallBlocker\
```

SYSTEM権限で以下の2つのタスクを登録します。

- Windows起動時
- 1時間ごと

Watchdogは設定ファイルに保存された有効状態だけを再適用します。

## 禁止ルールを解除

サブ画面では複数選択できます。

1. AppLocker実行拒否を解除（`DisableAppLockerBlock`）
2. 共用Updater厳格遮断を解除（`DisableStrictSharedUpdaterBlock`）
3. 共用Updater影響承認を撤回（`ForbidAcceptSharedUpdaterImpact`）
4. StoreのEdge検索／インストール画面を開く（`InstallEdge`）

影響承認を撤回すると、厳格遮断が有効な場合は厳格遮断も解除します。

Store画面を開くだけで、Edgeを自動インストールしません。

## 初期化

「初期化」は本プロジェクトが適用した禁止ルールを解除し、保存済みベースラインがある項目は可能な範囲で禁止適用前の状態へ戻します。Watchdogと現在の設定ファイルも削除します。

**初期化はEdgeを自動インストールしません。**

初回ベースライン保存後に新規作成されたUpdaterサービス／タスクについても、本プロジェクトの厳格遮断によって無効のまま残らないよう、新規サービスはManual、新規タスクは有効状態へ戻します。

## 状態調べ

メニューから「状態調べ」を選ぶか、次を実行します。

```powershell
.\Edge-Install-Blocker.ps1 -Mode Status
```

以下の保存状態を表示します。

- 基本構成
- AppLocker禁止
- 共用Updater厳格遮断
- 影響承認
- 自動削除
- Watchdog

## Chromium導入

システムに利用できるブラウザがない場合を想定し、インデックスに「Chromiumをインストール」を用意しています。

取得元：

```text
https://download-chromium.appspot.com/
```

システムブラウザを開かず、PowerShellのネットワーク機能で直接取得します。

サブ画面：

1. ダウンロードして実行
2. ダウンロードのみ
3. パスを指定
0. 戻る

初期パス：

- ダウンロード先：現在ユーザーのDownloadsフォルダ
- インストール基準先：現在ユーザーのDocumentsフォルダ
- 実際の配置先：`Documents\Chromium`
- ショートカット：現在ユーザーのデスクトップの`Chromium.lnk`

既存の`Chromium`フォルダがある場合は、上書き前に日時付きバックアップフォルダへ移動します。

取得されるものは安定版ではなく開発先端の生Chromiumスナップショットであり、不安定な場合があります。

Chromium本体は本リポジトリおよび発表用ZIPには同梱しません。ダウンロードしたChromiumにはChromium側のライセンスが適用されます。

## コマンド一覧

### Mode

```text
-Mode Menu
-Mode Apply
-Mode Remove
-Mode Max
-Mode Initialize
-Mode Status
-Mode Explain
-Mode Help
-Mode Enforce
```

`Enforce`は主にWatchdog内部から使用します。

### Language

```text
-Language auto|en|ja|zh|ko|fr|de|es|si
```

### 適用パラメータ

```text
-EnableAppLockerBlock
-StrictSharedUpdaterBlock
-AcceptSharedUpdaterImpact
-AutoRemoveEdge
-NoWatchdog
```

### 解除パラメータ

```text
-DisableAppLockerBlock
-DisableStrictSharedUpdaterBlock
-ForbidAcceptSharedUpdaterImpact
-InstallEdge
```

### 実行例

インデックス画面：

```powershell
.\Edge-Install-Blocker.ps1
```

状態確認：

```powershell
.\Edge-Install-Blocker.ps1 -Mode Status
```

最大構成：

```powershell
.\Edge-Install-Blocker.ps1 -Mode Max
```

基本構成＋AppLocker：

```powershell
.\Edge-Install-Blocker.ps1 -Mode Apply -EnableAppLockerBlock
```

共用Updater厳格遮断＋影響承認：

```powershell
.\Edge-Install-Blocker.ps1 -Mode Apply -StrictSharedUpdaterBlock -AcceptSharedUpdaterImpact
```

AppLocker解除：

```powershell
.\Edge-Install-Blocker.ps1 -Mode Remove -DisableAppLockerBlock
```

初期化：

```powershell
.\Edge-Install-Blocker.ps1 -Mode Initialize
```

## 実行時データ

実行時設定は以下へ保存します。

```text
C:\ProgramData\S2O\EdgeInstallBlocker\
```

主なファイル：

- `baseline.json` — 禁止適用前のレジストリ／サービス／タスク状態
- `applocker-baseline.xml` — 禁止適用前のローカルAppLockerポリシー
- `config.json` — 禁止状態、言語、Chromiumパス
- `Edge-Install-Blocker.ps1` — Watchdog用コピー
- `Edge-Install-Blocker.log` — ログ

## 緊急処置

- **旧版でAppLockerを含む最大構成を適用した後、メモ帳、Store、電卓、一部のPowerShell起動経路などが「システム管理者によってブロックされています」と表示される：** [緊急処置 0x01](Doc/Emergence/0x01.ja.md) — [自動修復BAT](Doc/Emergence/0x01-Fix.bat)

v1.0.0ではこの問題の再発防止を目的にAppLocker部分を再設計しています。

## ファイル構成

```text
Edge-Install-Blocker.ps1
Readme.md
Readme.ja.md
Readme.zh.md
Readme.kr.md
Readme.sp.md
Changelog.md
Changelog.ja.md
LICENSE
LICENSE.ja
Doc/
  Emergence/
    0x01-Fix.bat
    0x01.md
    0x01.ja.md
    0x01.zh.md
    0x01.kr.md
    0x01.fr.md
    0x01.de.md
    0x01.sp.md
    0x01.si.md
```

## 変更履歴

[Changelog.ja.md](Changelog.ja.md)を参照してください。英語版：[Changelog.md](Changelog.md)

## ライセンス

本プロジェクトが作成したファイルは**CC BY-SA 4.0**で公開します。[LICENSE](LICENSE)および[LICENSE.ja](LICENSE.ja)を参照してください。

ダウンロード機能で取得するChromium本体は本プロジェクトの配布物ではなく、本プロジェクトのライセンス対象外です。

## 作者

[@S2OUnicus](https://github.com/S2OUnicus)
