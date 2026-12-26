; Presentation only. Keep MUI2's page generation and all native callbacks.
; Called after the page's full-window layout, before it is shown.
; The main dialog owns the selected language font and its dialog-unit metrics.
; nsDialogs' child keeps its template metrics after WM_SETFONT, so mapping with
; that child can move labels underneath the wider, correctly sized portrait.
!macro YuxinoMoveControl HANDLE X Y WIDTH HEIGHT
  Push $0
  Push $1
  Push $2
  Push $3
  Push $4
  System::Call '*(i ${X}, i ${Y}, i ${WIDTH}, i ${HEIGHT}) p.r0'
  System::Call 'user32::MapDialogRect(p $HWNDPARENT, p r0)'
  System::Call '*$0(i .r1, i .r2, i .r3, i .r4)'
  ; nsDialogs mirrors only during creation. Use the actual parent width
  ; for subsequent moves, including the smaller directory page.
  ${If} $(^RTL) == 1
    Push $5
    System::Call 'user32::GetParent(p ${HANDLE}) p.r5'
    System::Call 'user32::GetClientRect(p r5, p r0)'
    System::Call '*$0(i, i, i .r5, i)'
    IntOp $1 $5 - $1
    IntOp $1 $1 - $3
    Pop $5
  ${EndIf}
  System::Free $0
  ; SWP_NOZORDER | SWP_NOACTIVATE preserves focus, tab order, and handlers.
  System::Call 'user32::SetWindowPos(p ${HANDLE}, p 0, i r1, i r2, i r3, i r4, i 0x14)'
  Pop $4
  Pop $3
  Pop $2
  Pop $1
  Pop $0
!macroend

Var YuxinoMark
Var YuxinoHeadingFont

; Static accent shapes have no text, keyboard stops or click handlers.
!macro YuxinoBar X Y W H
  nsDialogs::CreateControl STATIC ${WS_CHILD}|${WS_VISIBLE} 0 0 0 1 1 ""
  Pop $YuxinoMark
  ${If} $YuxinoMark != "error"
    SetCtlColors $YuxinoMark "" "${YUXINO_ACCENT}"
    !insertmacro YuxinoMoveControl $YuxinoMark ${X} ${Y} ${W} ${H}
  ${EndIf}
!macroend

!macro YuxinoTypography TITLE TEXT
  ; Reuse a single font even if the user repeatedly visits the first page.
  ${If} $YuxinoHeadingFont == ""
    CreateFont $YuxinoHeadingFont "$(^Font)" "15" "700"
  ${EndIf}
  ${If} $YuxinoHeadingFont P<> 0
    SendMessage ${TITLE} ${WM_SETFONT} $YuxinoHeadingFont 1
  ${EndIf}
  SetCtlColors ${TEXT} "575565" "FFFFFF"
!macroend

; Wrap only the small page entry macros. The stock page declaration, controls,
; default values, PRE / LEAVE hooks, run/shortcut actions, and reboot path remain.
!macroundef MUI_PAGE_WELCOME
!macro MUI_PAGE_WELCOME
  !verbose push
  !verbose ${MUI_VERBOSE}
  !ifdef MUI_PAGE_CUSTOMFUNCTION_SHOW
    !define YUXINO_WELCOME_PREVIOUS_SHOW "${MUI_PAGE_CUSTOMFUNCTION_SHOW}"
    !undef MUI_PAGE_CUSTOMFUNCTION_SHOW
  !endif
  !define MUI_PAGE_CUSTOMFUNCTION_SHOW YuxinoWelcomeLayout
  !insertmacro MUI_PAGE_INIT
  !insertmacro MUI_PAGEDECLARATION_WELCOME
  Function YuxinoWelcomeLayout
    !ifdef YUXINO_WELCOME_PREVIOUS_SHOW
      Call "${YUXINO_WELCOME_PREVIOUS_SHOW}"
      !undef YUXINO_WELCOME_PREVIOUS_SHOW
    !endif
    @WELCOME_MARK@
    !insertmacro YuxinoTypography $mui.WelcomePage.Title $mui.WelcomePage.Text
    !insertmacro YuxinoMoveControl $mui.WelcomePage.Title @WELCOME_TITLE@
    !insertmacro YuxinoMoveControl $mui.WelcomePage.Text @WELCOME_TEXT@
  FunctionEnd
  !verbose pop
!macroend

!macroundef MUI_PAGE_FINISH
!macro MUI_PAGE_FINISH
  !verbose push
  !verbose ${MUI_VERBOSE}
  !ifdef MUI_PAGE_CUSTOMFUNCTION_SHOW
    !define YUXINO_FINISH_PREVIOUS_SHOW "${MUI_PAGE_CUSTOMFUNCTION_SHOW}"
    !undef MUI_PAGE_CUSTOMFUNCTION_SHOW
  !endif
  !ifdef MUI_FINISHPAGE_RUN
    !define YUXINO_LAYOUT_RUN
  !endif
  !ifdef MUI_FINISHPAGE_SHOWREADME
    !define YUXINO_LAYOUT_SHORTCUT
  !endif
  !ifdef MUI_FINISHPAGE_LINK
    !define YUXINO_LAYOUT_LINK
  !endif
  !define MUI_PAGE_CUSTOMFUNCTION_SHOW YuxinoFinishLayout
  !insertmacro MUI_PAGE_INIT
  !insertmacro MUI_PAGEDECLARATION_FINISH
  Function YuxinoFinishLayout
    !ifdef YUXINO_FINISH_PREVIOUS_SHOW
      Call "${YUXINO_FINISH_PREVIOUS_SHOW}"
      !undef YUXINO_FINISH_PREVIOUS_SHOW
    !endif
    ; Native reboot instructions and radio buttons keep their original layout.
    IfRebootFlag yuxino_finish_native
    @FINISH_MARK@
    !insertmacro YuxinoTypography $mui.FinishPage.Title $mui.FinishPage.Text
    !insertmacro YuxinoMoveControl $mui.FinishPage.Title @FINISH_TITLE@
    !insertmacro YuxinoMoveControl $mui.FinishPage.Text @FINISH_TEXT@
    !ifdef YUXINO_LAYOUT_RUN
      !insertmacro YuxinoMoveControl $mui.FinishPage.Run @RUN@
      !undef YUXINO_LAYOUT_RUN
    !endif
    !ifdef YUXINO_LAYOUT_SHORTCUT
      !insertmacro YuxinoMoveControl $mui.FinishPage.ShowReadme @SHORTCUT@
      !undef YUXINO_LAYOUT_SHORTCUT
    !endif
    !ifdef YUXINO_LAYOUT_LINK
      !insertmacro YuxinoMoveControl $mui.FinishPage.Link @LINK@
      !undef YUXINO_LAYOUT_LINK
    !endif
    yuxino_finish_native:
  FunctionEnd
  !verbose pop
!macroend

; Retain the native path edit, folder browser, disk-space validation and hooks.
!macroundef MUI_PAGE_DIRECTORY
!macro MUI_PAGE_DIRECTORY
  !verbose push
  !verbose ${MUI_VERBOSE}
  !ifdef MUI_PAGE_CUSTOMFUNCTION_SHOW
    !define YUXINO_DIRECTORY_PREVIOUS_SHOW "${MUI_PAGE_CUSTOMFUNCTION_SHOW}"
    !undef MUI_PAGE_CUSTOMFUNCTION_SHOW
  !endif
  !define MUI_PAGE_CUSTOMFUNCTION_SHOW YuxinoDirectoryLayout
  !ifndef MUI_DIRECTORYPAGE_TEXT_TOP
    !define MUI_DIRECTORYPAGE_TEXT_TOP "$(YuxinoDirectoryText)"
  !endif
  !insertmacro MUI_PAGE_INIT
  !insertmacro MUI_PAGEDECLARATION_DIRECTORY
  Function YuxinoDirectoryLayout
    !ifdef YUXINO_DIRECTORY_PREVIOUS_SHOW
      Call "${YUXINO_DIRECTORY_PREVIOUS_SHOW}"
      !undef YUXINO_DIRECTORY_PREVIOUS_SHOW
    !endif
    SetCtlColors $mui.Header.Text "${YUXINO_INK}" "${MUI_BGCOLOR}"
    !insertmacro YuxinoMoveControl $mui.DirectoryPage.Text             2  10 296  29
    !insertmacro YuxinoMoveControl $mui.DirectoryPage.DirectoryBox     1  45 298  46
    !insertmacro YuxinoMoveControl $mui.DirectoryPage.Directory       10  63 209  15
    !insertmacro YuxinoMoveControl $mui.DirectoryPage.BrowseButton   225  61  64  18
    !insertmacro YuxinoMoveControl $mui.DirectoryPage.SpaceRequired    2 105 296  12
    !insertmacro YuxinoMoveControl $mui.DirectoryPage.SpaceAvailable   2 120 296  12
  FunctionEnd
  !verbose pop
!macroend
