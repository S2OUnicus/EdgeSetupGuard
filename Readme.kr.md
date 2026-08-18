[English](Readme.md) | [日本語](Readme.ja.md) | [中文](Readme.zh.md) | [한국어](Readme.kr.md) | [Español](Readme.sp.md)

# Edge Setup Guard

**일본어 이름:** Edge 自動セットアップ監視ガード  
**버전:** 1.0.1  
**작성자:** [@S2OUnicus](https://github.com/S2OUnicus)

Windows 11에서 원치 않는 Edge 브라우저 자동 설정을 여러 독립 계층으로 차단하고, 선택한 상태를 Watchdog가 지속적으로 다시 적용하는 PowerShell 도구입니다. 초기화, 상태 확인, 개별 해제, 긴급 복구 및 브라우저 없이 Chromium을 내려받는 기능도 포함합니다.

## 지원 환경

- Windows 11
- Windows PowerShell 5.1 이상
- 시스템 변경에는 관리자 권한 필요
- AppLocker 계층 선택 시 AppLocker cmdlet 필요
- Firewall 계층은 Windows Defender Firewall cmdlet 사용
- Chromium 다운로드 기능에만 인터넷 연결 필요

본체 스크립트는 Windows PowerShell 5.1 호환성을 위해 UTF-8 BOM 및 CRLF로 저장됩니다.

## 사용 방법

### 첫 실행 전: `.ps1` 실행 정책

일부 시스템에서는 프로젝트가 시작되기 전에 PowerShell 스크립트 실행 자체가 차단될 수 있습니다. 이는 운영 체제의 실행 정책이며 프로젝트 고장이 아닙니다.

현재 PowerShell 프로세스에서만 임시 허용:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

다운로드 파일의 출처 차단 표시 해제:

```powershell
Unblock-File -LiteralPath ".\Edge-Install-Blocker.ps1"
```

한 번만 Bypass로 실행:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\Edge-Install-Blocker.ps1"
```

`MachinePolicy` 또는 `UserPolicy`가 조직 정책으로 강제되면 Process 범위가 이를 덮어쓰지 못할 수 있습니다.

관리자 권한 없이 본체를 실행하면 정상 UAC 확인 창을 요청하고, 사용자가 승인하면 관리자 권한으로 자신을 다시 시작합니다. UAC를 우회하지 않습니다.

### 일반 실행

```powershell
.\Edge-Install-Blocker.ps1
```

매개변수 없이 실행하면 대화형 인덱스 화면이 열립니다.

## 인덱스 화면

1. 언어 선택
2. 초기화
3. 일괄 차단(최대 구성)
4. 상태 확인
5. 차단 규칙 적용
6. 차단 규칙 해제
7. 규칙 설명
8. 명령 도움말
9. Chromium 설치
0. 종료

작업이 끝나면 종료를 선택하지 않은 경우 인덱스로 돌아갑니다.

### 언어

일본어, 영어, 중국어, 한국어, 프랑스어, 독일어, 스페인어, 싱할라어를 지원합니다. 시스템 UI 언어를 인식하지 못하면 영어를 사용하며 선택한 언어는 저장됩니다.

## 차단 설계

### 기본 보호

“차단 규칙 적용” 또는 “최대 구성”은 항상 먼저 다음 기본 계층을 적용합니다.

- Stable 설치 정책 차단
- Stable 업데이트 정책 차단
- 감지된 `msedge.exe`에 대한 아웃바운드 Firewall 차단
- 실행 중인 Edge 프로세스 종료

### 선택 규칙

#### 1. AppLocker 실행 차단 (`EnableAppLockerBlock`)

Edge 실행 경로를 AppLocker로 거부합니다.

v1.0.1 안전 설계:

- 프로젝트와 무관한 기존 AppLocker 규칙이 있으면 자동 적용 거부
- 현재 프로젝트 규칙과 알려진 레거시 규칙 이름만 프로젝트 소유로 판정
- 모든 서명된 패키지 앱을 허용하는 호환 규칙 포함
- 적용 전 패키지 앱 허용 규칙 검사
- `cmd.exe`, 기존 PowerShell, `reg.exe`, Explorer 같은 복구용 실행 파일이 거부되지 않는지 사전 검사
- 가능한 경우 적용 전 AppLocker 상태를 기준선으로 저장

#### 2. 공유 Updater 엄격 차단 (`StrictSharedUpdaterBlock`)

Updater 서비스/작업을 중지·비활성화하고, Firewall과 hosts를 통해 통신을 차단하며 정기 업데이트 확인을 중지합니다.

**영향:** WebView2 Runtime 및 같은 업데이트 메커니즘을 사용하는 앱의 업데이트에도 영향을 줄 수 있습니다.

#### 3. 공유 Updater 영향 동의 (`AcceptSharedUpdaterImpact`)

위 영향을 동의한 상태를 저장합니다. 이 상태가 없으면 엄격 차단을 적용하지 않습니다. 자체적으로는 차단 동작을 하지 않습니다.

#### 4. 기존 Edge 제거 (`AutoRemoveEdge`)

감지된 로컬`setup.exe`를 이용해 시스템 수준 제거를 시도합니다. 모든 환경에서 성공이 보장되지는 않습니다.

### 최대 구성

기본 보호, 네 가지 선택 규칙, Watchdog를 모두 활성화합니다. 엄격 차단의 영향 범위를 먼저 확인하십시오.

## Watchdog

`-NoWatchdog`를 사용하지 않으면 다음 위치에 본체 복사본을 저장합니다.

```text
C:\ProgramData\S2O\EdgeInstallBlocker\
```

SYSTEM 권한으로 시작 시 및 매시간 실행되는 두 작업을 만들며, 저장된 활성 상태만 다시 적용합니다.

## 규칙 해제

1. `DisableAppLockerBlock`
2. `DisableStrictSharedUpdaterBlock`
3. `ForbidAcceptSharedUpdaterImpact`
4. `InstallEdge` — Store의 Edge 검색/설치 화면 열기

영향 동의를 철회하면 활성화된 엄격 차단도 제거합니다. Store 화면을 여는 동작은 Edge를 자동 설치하지 않습니다.

## 초기화

프로젝트 차단을 제거하고 저장된 기준선을 이용해 가능한 범위에서 적용 전 상태로 복원하며 Watchdog와 현재 설정을 삭제합니다.

**초기화는 Edge를 자동 설치하지 않습니다.**

기준선 이후 새로 생성된 Updater 서비스/작업도 프로젝트에 의해 비활성 상태로 남지 않도록 새 서비스는 Manual, 새 작업은 활성화 상태로 복구합니다.

## 상태 확인

```powershell
.\Edge-Install-Blocker.ps1 -Mode Status
```

기본 보호, AppLocker, 엄격 차단, 영향 동의, 자동 제거, Watchdog 상태를 표시합니다.

## Chromium 부트스트랩

브라우저가 없는 환경을 위해 “Chromium 설치” 메뉴를 제공합니다.

```text
https://download-chromium.appspot.com/
```

시스템 브라우저를 열지 않고 직접 내려받습니다.

1. 다운로드 후 실행
2. 다운로드만
3. 경로 지정
0. 돌아가기

기본 다운로드 위치는 Downloads, 설치 기준 위치는 Documents이며 최종적으로`Documents\Chromium`에 배치하고 바탕 화면에`Chromium.lnk`를 생성합니다. 기존 폴더는 시간 표시가 붙은 백업으로 이동합니다.

다운로드 대상은 안정판이 아닌 개발 최전선의 원시 Chromium 스냅샷이므로 불안정할 수 있습니다. Chromium 본체는 저장소나 배포 ZIP에 포함되지 않으며 별도 라이선스를 따릅니다.

## 명령

```text
-Mode Menu|Apply|Remove|Max|Initialize|Status|Explain|Help|Enforce
-Language auto|en|ja|zh|ko|fr|de|es|si
```

적용:

```text
-EnableAppLockerBlock
-StrictSharedUpdaterBlock
-AcceptSharedUpdaterImpact
-AutoRemoveEdge
-NoWatchdog
```

해제:

```text
-DisableAppLockerBlock
-DisableStrictSharedUpdaterBlock
-ForbidAcceptSharedUpdaterImpact
-InstallEdge
```

예:

```powershell
.\Edge-Install-Blocker.ps1
.\Edge-Install-Blocker.ps1 -Mode Status
.\Edge-Install-Blocker.ps1 -Mode Max
.\Edge-Install-Blocker.ps1 -Mode Apply -EnableAppLockerBlock
.\Edge-Install-Blocker.ps1 -Mode Apply -StrictSharedUpdaterBlock -AcceptSharedUpdaterImpact
.\Edge-Install-Blocker.ps1 -Mode Remove -DisableAppLockerBlock
.\Edge-Install-Blocker.ps1 -Mode Initialize
```

## 런타임 데이터

```text
C:\ProgramData\S2O\EdgeInstallBlocker\
```

기준선, AppLocker 기준선, 현재 설정, Watchdog 스크립트 복사본 및 로그를 저장합니다.

## 긴급 조치

- **이전 빌드의 AppLocker 최대 구성 후 메모장, Store, 계산기 또는 일부 PowerShell 실행 경로가 시스템 관리자에 의해 차단됨:** [긴급 조치 0x01](Doc/Emergence/0x01.kr.md) — [자동 복구 BAT](Doc/Emergence/0x01-Fix.bat)

v1.0.1에서는 이 문제를 방지하도록 AppLocker 부분을 다시 설계했습니다.

## 변경 기록

[Changelog.md](Changelog.md) | [Changelog.ja.md](Changelog.ja.md)

## 라이선스

프로젝트에서 작성한 파일은 **CC BY-SA 4.0**으로 배포됩니다. [LICENSE](LICENSE), [LICENSE.ja](LICENSE.ja)를 참조하십시오.

다운로드한 Chromium은 프로젝트 배포물에 포함되지 않으며 프로젝트 라이선스 대상이 아닙니다.

## 작성자

[@S2OUnicus](https://github.com/S2OUnicus)
