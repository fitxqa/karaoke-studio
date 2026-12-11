; Karaoke Studio small update: replaces the app code (and launcher) of an installed copy,
; keeps songs and recordings, and adds the chorus AI library to the built-in Python.
; Build (Linux):  makensis -DSRC=<folder with app\ and KaraokeStudio.exe> update.nsi
Unicode true
!include "MUI2.nsh"
!ifndef VER
  !define VER "2.1.0"
!endif
!ifndef SRC
  !define SRC "."
!endif

Name "Karaoke Studio update ${VER}"
OutFile "KaraokeStudio-Update.exe"
RequestExecutionLevel user
InstallDir "$LOCALAPPDATA\Programs\KaraokeStudio"
SetCompressor /SOLID lzma
Icon "icon.ico"
!define MUI_ICON "icon.ico"
VIProductVersion "${VER}.0"
VIAddVersionKey "ProductName" "Karaoke Studio"
VIAddVersionKey "FileDescription" "Karaoke Studio update"
VIAddVersionKey "FileVersion" "${VER}"
VIAddVersionKey "ProductVersion" "${VER}"

!define MUI_WELCOMEPAGE_TITLE "Update Karaoke Studio to ${VER}"
!define MUI_WELCOMEPAGE_TEXT "This updates Karaoke Studio to version ${VER}:$\r$\n$\r$\n  - NEW: Separate the main singer from the chorus - the chorus keeps singing with you$\r$\n  - NEW: Solo / Sing with singer for one-singer songs, Solo for duets$\r$\n  - Duet mode, white & orange design, party queue, high scores, TV mode$\r$\n$\r$\nYour songs and recordings are kept. Karaoke Studio will be closed during the update.$\r$\nThe chorus AI is downloaded during the update (internet needed, a few minutes)."
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_RUN "$INSTDIR\KaraokeStudio.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Start Karaoke Studio"
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_LANGUAGE "English"

!macro CopyApp DEST
  !define /redef _N ${__COUNTER__}
  IfFileExists "${DEST}\server\*.*" 0 skip_${_N}
    DetailPrint "Updating ${DEST}"
    RMDir /r "${DEST}\server\app"
    SetOutPath "${DEST}\server\app"
    File /r "${SRC}\app\*.*"
  skip_${_N}:
!macroend

Section "Update"
  DetailPrint "Closing Karaoke Studio..."
  nsExec::Exec 'taskkill /F /IM KaraokeStudio.exe'
  nsExec::Exec 'powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-NetTCPConnection -LocalPort 8000 -State Listen -ErrorAction SilentlyContinue | ForEach-Object { Stop-Process -Id $$_.OwningProcess -Force -ErrorAction SilentlyContinue }"'
  nsExec::Exec 'powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-CimInstance Win32_Process -Filter \"Name=''python.exe''\" | Where-Object { $$_.CommandLine -like ''*uvicorn*'' } | ForEach-Object { Stop-Process -Id $$_.ProcessId -Force -ErrorAction SilentlyContinue }"'
  Sleep 1500

  IfFileExists "$INSTDIR\server\*.*" +3 0
    MessageBox MB_ICONEXCLAMATION "Karaoke Studio is not installed on this PC.$\r$\nInstall it first with KaraokeStudio-Setup.exe."
    Abort

  !insertmacro CopyApp "$INSTDIR"
  !insertmacro CopyApp "$PROFILE\karaoke-studio"
  !insertmacro CopyApp "$PROFILE\ksb\KaraokeStudio"

  SetOutPath "$INSTDIR"
  File "${SRC}\KaraokeStudio.exe"

  IfFileExists "$INSTDIR\python\python.exe" 0 nochorus
    DetailPrint "Installing the chorus AI (downloads from the internet, a few minutes)..."
    nsExec::ExecToLog '"$INSTDIR\python\python.exe" -m pip install --no-warn-script-location --retries 5 --timeout 60 "audio-separator[cpu]>=0.40" "torch<2.9" "torchaudio<2.9" "torchvision<0.24"'
    Pop $0
    StrCmp $0 "0" chorusok
      DetailPrint "Could not install the chorus AI now (code $0). Everything else is updated; run this update again later with internet."
      Goto nochorus
    chorusok:
      DetailPrint "Chorus AI installed."
  nochorus:
  DetailPrint "Done. Karaoke Studio ${VER} is ready."
SectionEnd
