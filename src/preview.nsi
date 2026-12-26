; Native UI fixture. No real app is installed, launched, or uninstalled.
Unicode true
ManifestDPIAware true
ManifestDPIAwareness PerMonitorV2
RequestExecutionLevel user
SetCompressor /SOLID lzma
!ifndef PREVIEW_ICON
!error "PREVIEW_ICON is required; use the application's configured installerIcon."
!endif
!define MUI_ICON "${PREVIEW_ICON}"
Name "@APP@ UI preview"
!ifdef PREVIEW_OUTPUT
OutFile "${PREVIEW_OUTPUT}"
!else
OutFile "preview-only-setup.exe"
!endif
InstallDir "$TEMP\yuxino-installer-preview"
!include "MUI2.nsh"
!include "FileFunc.nsh"
!include "${__FILEDIR__}\theme.nsh"
!ifdef PREVIEW_METRICS
  Var PreviewReport
!endif
!define MUI_WELCOMEFINISHPAGE_BITMAP "${__FILEDIR__}\sidebar.bmp"
!define MUI_PAGE_CUSTOMFUNCTION_PRE PreviewNoop
!define MUI_PAGE_CUSTOMFUNCTION_SHOW PreviewWelcomeShow
!define MUI_PAGE_CUSTOMFUNCTION_LEAVE PreviewNoop
!insertmacro MUI_PAGE_WELCOME
!define MUI_PAGE_CUSTOMFUNCTION_PRE PreviewNoop
!define MUI_PAGE_CUSTOMFUNCTION_SHOW PreviewNoop
!define MUI_PAGE_CUSTOMFUNCTION_LEAVE PreviewNoop
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
; Tauri leaves the progress page available for inspection until Next.
!define MUI_FINISHPAGE_NOAUTOCLOSE
; Match both of Tauri's Finish-page controls. Neither callback changes the system.
!define MUI_FINISHPAGE_SHOWREADME
!define MUI_FINISHPAGE_SHOWREADME_TEXT "$(createDesktop)"
!define MUI_FINISHPAGE_SHOWREADME_FUNCTION PreviewNoop
!define MUI_FINISHPAGE_RUN
!define MUI_FINISHPAGE_RUN_FUNCTION PreviewNoop
!define MUI_PAGE_CUSTOMFUNCTION_PRE PreviewNoop
!define MUI_PAGE_CUSTOMFUNCTION_SHOW PreviewFinishShow
!define MUI_PAGE_CUSTOMFUNCTION_LEAVE PreviewNoop
!insertmacro MUI_PAGE_FINISH
@LANGUAGES@
!define PRODUCTNAME "@APP@"
!define VERSION "0.0.0"
!ifndef PREVIEW_LANGUAGE_DIR
!define PREVIEW_LANGUAGE_DIR "${__FILEDIR__}"
!endif
; Direct previews read plain UTF-8; CI supplies Tauri's BOM-prefixed copies.
@INCLUDES@
Function .onInit
  ${GetParameters} $0
  ${GetOptions} $0 "/LANGID=" $1
  ; The test harness can select only a compiled language. Normal runs use
  ; NSIS system-language selection and do not need a command line.
@SELECT@
  ClearErrors
  ; Only the source CI fixture can emit metrics. No caller-supplied file paths.
  !ifdef PREVIEW_METRICS
    ${GetOptions} $0 "/UIREPORT" $1
    ${IfNot} ${Errors}
      System::Call 'kernel32::GetCurrentProcessId() i.r1'
      StrCpy $PreviewReport "$EXEDIR\preview-$1.ini"
    ${EndIf}
  !endif
  ClearErrors
FunctionEnd
Function PreviewNoop
FunctionEnd
; Optional CI evidence is read in the owning process: GDI bitmap handles cannot
; be inspected with GetObject from an external automation process.
!macro PreviewRecordBitmap PAGE HANDLE
  !ifdef PREVIEW_METRICS
  ${If} $PreviewReport != ""
    System::Store "S"
    SendMessage ${HANDLE} ${STM_GETIMAGE} ${IMAGE_BITMAP} 0 $0
    System::Alloc 32
    Pop $1
    System::Call 'gdi32::GetObjectW(p r0, i 32, p r1) i.r2'
    ${If} $2 > 0
      System::Call '*$1(i, i .R0, i .R1, i, &i2, &i2 .R2)'
      System::Call 'user32::GetClientRect(p ${HANDLE}, p r1)'
      System::Call '*$1(i, i, i .R3, i .R4)'
      WriteINIStr "$PreviewReport" "${PAGE}" "width" "$R0"
      WriteINIStr "$PreviewReport" "${PAGE}" "height" "$R1"
      WriteINIStr "$PreviewReport" "${PAGE}" "bits" "$R2"
      WriteINIStr "$PreviewReport" "${PAGE}" "controlWidth" "$R3"
      WriteINIStr "$PreviewReport" "${PAGE}" "controlHeight" "$R4"
    ${EndIf}
    System::Free $1
    System::Store "L"
  ${EndIf}
  !endif
!macroend
Function PreviewWelcomeShow
  !insertmacro PreviewRecordBitmap welcome $mui.WelcomePage.Image
FunctionEnd
Function PreviewFinishShow
  !insertmacro PreviewRecordBitmap finish $mui.FinishPage.Image
FunctionEnd
Section "Preview only"
  Nop
SectionEnd
