#Requires AutoHotkey v2.0+
#SingleInstance Force
#Warn

; ============================================================
; AI-HUB v2 — Dark Mode Hotkeys, Hotstrings & AI Assistant
; ============================================================
; Features: Hotkeys, Hotstrings, AI Chat (Claude + OpenAI), Custom Prompts
; Global Hotkeys:
;   Ctrl+Alt+Z    = Prompt Menu (select text first)
;   Ctrl+Space    = Smart Fix (select all, fix grammar/spelling/coherence)
;   Ctrl+Alt+G    = Show/Hide GUI
;   Ctrl+Alt+A    = Quick Prompt Menu (select text, pick action near mouse)
;   Alt+H         = Dictation mic toggle (Win+H)
;   Ctrl+Alt+T    = Toggle Always On Top
;   Ctrl+Alt+Y    = Toggle Remember Position
;   Ctrl+Shift+Q  = Save selection as Markdown (Downloads)
;   Ctrl+Shift+W  = Save selection as Markdown (Save As)
; ============================================================

; ---------- DARK MODE COLORS (Softer) ----------
global DARK_BG := "1e1e1e"        ; Slightly lighter background
global DARK_CTRL := "252525"      ; Control background
global DARK_BORDER := "333333"    ; Border color
global DARK_TEXT := "CCCCCC"      ; Slightly darker text (easier on eyes)
global DARK_ACCENT := "3d5afe"    ; Accent color
global INPUT_BG := "2D2D2D"       ; Dark input field background for visibility

; ---------- CONFIG & STATE ----------
global CFG_DIR := A_ScriptDir "\config"
global HOTKEY_FILE := CFG_DIR "\hotkeys.ini"
global HOTSTR_FILE := CFG_DIR "\hotstrings.sav"
global DATA_FILE := CFG_DIR "\storage.json"
global CONFIG_FILE := CFG_DIR "\settings.ini"
global PROMPTS_FILE := CFG_DIR "\prompts.json"
global BACKUP_DIR := CFG_DIR "\backups"

global gItems := []               ; unified hotkey/hotstring list
global gHKMap := Map()            ; hotkey -> item mapping
global gHSMap := Map()            ; hotstring sig -> replacement
global gStoredData := []          ; data storage entries
global gChatHistory := []         ; AI chat history
global gEditingIndex := 0         ; current editing row
global gShell := {}               ; GUI controls (Object, not Map!)
global gSelectedText := ""        ; text selected for prompt menu
global gPrompts := []             ; custom prompts list
global gEditingPromptIndex := 0   ; current editing prompt
global gPromptShortcuts := Map()  ; shortcut -> prompt index mapping
global gPopupMode := false        ; toggle for popup display
global gRememberPos := false      ; remember window position toggle
global gSavedX := ""              ; saved window X position
global gSavedY := ""              ; saved window Y position
global gAlwaysOnTop := false      ; always-on-top toggle

; Ensure directories and files exist
EnsureConfig()

; Load and register
Load_All()
LoadPrompts()
Register_All()

; Build and show GUI
CreateMainGUI()
SetupTray()

; ============================================================
; CONFIGURATION SETUP
; ============================================================

EnsureConfig() {
    global CFG_DIR, HOTKEY_FILE, HOTSTR_FILE, DATA_FILE, CONFIG_FILE, PROMPTS_FILE

    if !DirExist(CFG_DIR)
        DirCreate(CFG_DIR)
    if !FileExist(HOTKEY_FILE)
        FileAppend("", HOTKEY_FILE)
    if !FileExist(HOTSTR_FILE)
        FileAppend("", HOTSTR_FILE)
    if !FileExist(DATA_FILE)
        FileAppend("[]", DATA_FILE)
    if !FileExist(CONFIG_FILE) {
        defaultCfg := "[Settings]`n"
        defaultCfg .= "provider=OpenAI`n"
        defaultCfg .= "apiKey=`n"
        defaultCfg .= "openaiKey=`n"
        defaultCfg .= "claudeEndpoint=https://api.anthropic.com/v1/messages`n"
        defaultCfg .= "openaiEndpoint=https://api.openai.com/v1/chat/completions`n"
        defaultCfg .= "claudeModel=claude-sonnet-4-20250514`n"
        defaultCfg .= "openaiModel=gpt-4o-mini`n"
        FileAppend(defaultCfg, CONFIG_FILE)
    }
    if !FileExist(PROMPTS_FILE) {
        FileAppend("[]", PROMPTS_FILE)
    }
}

; ============================================================
; MAIN GUI - DARK MODE STYLING
; ============================================================

CreateMainGUI() {
    global gShell, gItems

    ; Create main window with dark background
    gShell.gui := Gui("+Resize", "AI-HUB v2 — Hotkeys, Hotstrings & AI")
    gShell.gui.SetFont("s10", "Segoe UI")
    gShell.gui.BackColor := DARK_BG

    ; Enable Windows dark mode for title bar
    if (VerCompare(A_OSVersion, "10.0.17763") >= 0) {
        DWMWA_USE_IMMERSIVE_DARK_MODE := 19
        if (VerCompare(A_OSVersion, "10.0.18985") >= 0)
            DWMWA_USE_IMMERSIVE_DARK_MODE := 20
        DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", gShell.gui.hWnd, "Int", DWMWA_USE_IMMERSIVE_DARK_MODE, "Int*", true, "Int", 4)
    }

    ; Build tabs - Added "Prompts" tab
    tabNames := ["Shortcuts", "Prompts", "AI Chat", "Data", "Settings"]
    gShell.gui.SetFont("s10 cWhite", "Segoe UI")
    gShell.tabs := gShell.gui.Add("Tab3", "xm ym w980 h620", tabNames)
    ApplyDarkTheme(gShell.tabs)
    gShell.gui.SetFont("s10 c" DARK_TEXT, "Segoe UI")  ; Reset font color for other controls

    ; ===== TAB 1: SHORTCUTS =====
    gShell.tabs.UseTab(1)
    BuildShortcutsTab()

    ; ===== TAB 2: PROMPTS (NEW!) =====
    gShell.tabs.UseTab(2)
    BuildPromptsTab()

    ; ===== TAB 3: AI CHAT =====
    gShell.tabs.UseTab(3)
    BuildAIChatTab()

    ; ===== TAB 4: DATA STORAGE =====
    gShell.tabs.UseTab(4)
    BuildDataTab()

    ; ===== TAB 5: SETTINGS =====
    gShell.tabs.UseTab(5)
    BuildSettingsTab()

    gShell.tabs.UseTab(0)

    ; Events
    gShell.gui.OnEvent("Close", (*) => HideGui())
    gShell.gui.OnEvent("Size", OnGuiResize)

    ; Show
    gShell.gui.Show("w1000 h680")

    ; Load settings after GUI is visible
    LoadSettings()
}

ApplyDarkTheme(ctrl) {
    try DllCall("uxtheme\SetWindowTheme", "Ptr", ctrl.hWnd, "Str", "DarkMode_Explorer", "Ptr", 0)
}

ApplyInputTheme(ctrl) {
    global INPUT_BG
    try ctrl.Opt("Background" INPUT_BG)
}

SetupTray() {
    A_TrayMenu.Delete()
    A_TrayMenu.Add("Show/Hide AI-HUB", (*) => ToggleGui())
    A_TrayMenu.Add()
    A_TrayMenu.Add("Exit", (*) => ExitApp())
    A_TrayMenu.Default := "Show/Hide AI-HUB"
    try A_TrayMenu.ClickCount := 1
}

SaveGuiPos() {
    global gShell, gSavedX, gSavedY
    if WinExist("ahk_id " gShell.gui.Hwnd) {
        WinGetPos(&x, &y, , , "ahk_id " gShell.gui.Hwnd)
        gSavedX := x
        gSavedY := y
    }
}

SaveGuiPosIfRemember() {
    global gRememberPos
    if gRememberPos
        SaveGuiPos()
}

ShowGui() {
    global gShell, gRememberPos, gSavedX, gSavedY
    if gRememberPos && gSavedX != "" && gSavedY != ""
        gShell.gui.Show("x" gSavedX " y" gSavedY)
    else
        gShell.gui.Show()
}

HideGui() {
    SaveGuiPosIfRemember()
    gShell.gui.Hide()
}

ToggleGui() {
    global gShell
    if WinExist("ahk_id " gShell.gui.Hwnd) {
        if WinActive("ahk_id " gShell.gui.Hwnd)
            HideGui()
        else
            ShowGui()
    }
}

ToggleAlwaysOnTop() {
    global gShell, gAlwaysOnTop
    gAlwaysOnTop := !gAlwaysOnTop
    WinSetAlwaysOnTop(gAlwaysOnTop ? "On" : "Off", "ahk_id " gShell.gui.Hwnd)
    ToolTip(gAlwaysOnTop ? "Always on top ON" : "Always on top OFF")
    SetTimer(() => ToolTip(), -1500)
}

ToggleRememberPos() {
    global gRememberPos
    gRememberPos := !gRememberPos
    if gRememberPos
        SaveGuiPos()
    ToolTip(gRememberPos ? "Remember position ON" : "Remember position OFF")
    SetTimer(() => ToolTip(), -1500)
}

GetSelectedTextSelectAll() {
    oldClip := A_Clipboard
    A_Clipboard := ""
    Send("^a")
    Sleep(50)
    Send("^c")
    if !ClipWait(1) {
        A_Clipboard := oldClip
        return ""
    }
    text := A_Clipboard
    A_Clipboard := oldClip
    return text
}

MakeSafeFilename(text) {
    line := Trim(StrSplit(text, "`n", "`r")[1])
    line := RegExReplace(line, '[\\/:*?"<>|]', "")
    line := RegExReplace(line, "[^A-Za-z0-9 _-]", "")
    line := RegExReplace(line, "\s+", " ")
    line := Trim(line)
    if line = ""
        line := "note"
    if StrLen(line) > 60
        line := SubStr(line, 1, 60)
    return line
}

MakeMarkdownPath(text, baseDir) {
    name := MakeSafeFilename(text)
    ts := FormatTime(A_Now, "yyyyMMdd-HHmmss")
    path := baseDir "\" name "_" ts ".md"
    if !FileExist(path)
        return path
    idx := 2
    loop {
        path := baseDir "\" name "_" ts "_" idx ".md"
        if !FileExist(path)
            return path
        idx++
    }
}

SaveMarkdownAuto() {
    text := GetSelectedTextSelectAll()
    if text = "" {
        ToolTip("No text to save")
        SetTimer(() => ToolTip(), -1500)
        return
    }
    baseDir := EnvGet("USERPROFILE") "\Downloads"
    if !DirExist(baseDir)
        baseDir := A_ScriptDir
    path := MakeMarkdownPath(text, baseDir)
    try FileDelete(path)
    FileAppend(text, path, "UTF-8")
    ToolTip("Saved: " path)
    SetTimer(() => ToolTip(), -2000)
}

SaveMarkdownAs() {
    text := GetSelectedTextSelectAll()
    if text = "" {
        ToolTip("No text to save")
        SetTimer(() => ToolTip(), -1500)
        return
    }
    baseDir := EnvGet("USERPROFILE") "\Downloads"
    if !DirExist(baseDir)
        baseDir := A_ScriptDir
    defaultName := MakeSafeFilename(text) ".md"
    path := FileSelect("S16", baseDir "\" defaultName, "Save Markdown", "Markdown (*.md)")
    if !path
        return
    if !RegExMatch(path, "\.md$")
        path .= ".md"
    try FileDelete(path)
    FileAppend(text, path, "UTF-8")
    ToolTip("Saved: " path)
    SetTimer(() => ToolTip(), -2000)
}

; ============================================================
; TAB 1: SHORTCUTS (Hotkeys & Hotstrings)
; ============================================================

BuildShortcutsTab() {
    global gShell, gItems

    ; --- LEFT COLUMN: Editor ---
    gShell.gui.Add("Text", "xm+15 ym+45 c" DARK_TEXT, "Type:")
    gShell.typeDDL := gShell.gui.Add("DropDownList", "x+10 w140 Choose1", ["Hotkey", "Hotstring"])
    gShell.typeDDL.OnEvent("Change", (*) => UI_SwitchType())
    ApplyDarkTheme(gShell.typeDDL)
    ApplyInputTheme(gShell.typeDDL)

    gShell.gui.Add("Text", "xm+15 y+12 c" DARK_TEXT, "Action:")
    gShell.actionDDL := gShell.gui.Add("DropDownList", "x+10 w140 Choose1", ["Send Text", "Run Program/URL"])
    ApplyDarkTheme(gShell.actionDDL)
    ApplyInputTheme(gShell.actionDDL)

    gShell.gui.Add("Text", "xm+15 y+15 c" DARK_TEXT, "Modifiers:")
    gShell.chkCtrl := gShell.gui.Add("CheckBox", "x+10 c" DARK_TEXT, "Ctrl")
    gShell.chkAlt := gShell.gui.Add("CheckBox", "x+8 c" DARK_TEXT, "Alt")
    gShell.chkShift := gShell.gui.Add("CheckBox", "x+8 c" DARK_TEXT, "Shift")
    gShell.chkWin := gShell.gui.Add("CheckBox", "x+8 c" DARK_TEXT, "Win")
    gShell.chkCaps := gShell.gui.Add("CheckBox", "xm+15 y+5 c" DARK_TEXT, "CapsLock (as modifier)")

    gShell.gui.Add("Text", "xm+15 y+12 c" DARK_TEXT, "Key:")
    gShell.hotkeyCtrl := gShell.gui.Add("Hotkey", "x+30 w180")
    ApplyDarkTheme(gShell.hotkeyCtrl)
    ApplyInputTheme(gShell.hotkeyCtrl)

    gShell.lblHsTrigger := gShell.gui.Add("Text", "xm+15 y+12 c" DARK_TEXT " Hidden", "Trigger (CAPS 1-32):")
    gShell.hsTriggerEdit := gShell.gui.Add("Edit", "x+10 w180 Hidden", "")
    ApplyDarkTheme(gShell.hsTriggerEdit)
    ApplyInputTheme(gShell.hsTriggerEdit)

    gShell.gui.Add("Text", "xm+15 y+12 c" DARK_TEXT, "Description:")
    gShell.descEdit := gShell.gui.Add("Edit", "x+10 w280", "")
    ApplyDarkTheme(gShell.descEdit)
    ApplyInputTheme(gShell.descEdit)

    gShell.gui.Add("Text", "xm+15 y+12 c" DARK_TEXT, "Output / Payload:")
    gShell.outputEdit := gShell.gui.Add("Edit", "xm+15 y+5 w390 r5", "")
    ApplyDarkTheme(gShell.outputEdit)
    ApplyInputTheme(gShell.outputEdit)

    gShell.btnSave := gShell.gui.Add("Button", "xm+15 y+15 w90", "Add/Save")
    gShell.btnSave.OnEvent("Click", (*) => UI_AddOrSave())
    ApplyDarkTheme(gShell.btnSave)

    gShell.btnTest := gShell.gui.Add("Button", "x+8 w70", "Test")
    gShell.btnTest.OnEvent("Click", (*) => UI_Test())
    ApplyDarkTheme(gShell.btnTest)

    gShell.btnDelete := gShell.gui.Add("Button", "x+8 w70", "Delete")
    gShell.btnDelete.OnEvent("Click", (*) => UI_Delete())
    ApplyDarkTheme(gShell.btnDelete)

    gShell.btnExport := gShell.gui.Add("Button", "x+8 w100", "Export .ahk")
    gShell.btnExport.OnEvent("Click", (*) => UI_Export())
    ApplyDarkTheme(gShell.btnExport)

    gShell.enableHK := gShell.gui.Add("CheckBox", "xm+15 y+20 c" DARK_TEXT " Checked", "Enable Hotkeys")
    gShell.enableHS := gShell.gui.Add("CheckBox", "x+20 c" DARK_TEXT " Checked", "Enable Hotstrings")
    gShell.enableHK.OnEvent("Click", (*) => ReRegister())
    gShell.enableHS.OnEvent("Click", (*) => ReRegister())

    gShell.statusTxt := gShell.gui.Add("Text", "xm+15 y+15 w390 c888888", "Ready - " gItems.Length " items loaded")

    ; --- RIGHT COLUMN: Library ListView ---
    gShell.gui.Add("Text", "x440 ym+45 c" DARK_TEXT, "Library")
    gShell.libraryLV := gShell.gui.Add("ListView", "x440 y+8 w520 h400 -Multi +Grid",
        ["Type", "Trigger", "Description", "Output Preview"])
    gShell.libraryLV.OnEvent("Click", LV_OnClick)
    gShell.libraryLV.OnEvent("DoubleClick", LV_OnDoubleClick)
    ApplyDarkTheme(gShell.libraryLV)
    ApplyInputTheme(gShell.libraryLV)

    UI_SwitchType()
    UI_Populate()
}

UI_SwitchType() {
    global gShell
    isHK := (gShell.typeDDL.Text = "Hotkey")
    for ctrl in [gShell.actionDDL, gShell.chkCtrl, gShell.chkAlt, gShell.chkShift, gShell.chkWin, gShell.chkCaps, gShell.hotkeyCtrl]
        ctrl.Visible := isHK
    gShell.lblHsTrigger.Visible := !isHK
    gShell.hsTriggerEdit.Visible := !isHK
}

UI_Populate() {
    global gShell, gItems
    gShell.libraryLV.Delete()
    for it in gItems {
        preview := StrReplace(SubStr(it.Output, 1, 50), "`n", " | ")
        if StrLen(it.Output) > 50
            preview .= "..."
        gShell.libraryLV.Add("", it.Kind, it.Trigger, it.Desc, preview)
    }
    gShell.libraryLV.ModifyCol(1, 80)
    gShell.libraryLV.ModifyCol(2, 120)
    gShell.libraryLV.ModifyCol(3, 150)
    gShell.libraryLV.ModifyCol(4, 160)
    gShell.statusTxt.Text := "Ready - " gItems.Length " items loaded"
}

LV_OnClick(lv, row) {
    if row > 0
        UI_LoadRow(row)
}

LV_OnDoubleClick(lv, row) {
    global gItems
    if row <= 0
        return
    it := gItems[row]
    text := GetKeyState("Shift") ? it.Trigger : it.Output
    A_Clipboard := text
    UI_Status("Copied " (GetKeyState("Shift") ? "trigger" : "output"))
}

UI_LoadRow(row) {
    global gShell, gItems, gEditingIndex
    it := gItems[row]
    gEditingIndex := row
    gShell.typeDDL.Text := it.Kind
    UI_SwitchType()
    gShell.descEdit.Value := it.Desc
    gShell.outputEdit.Value := it.Output
    if it.Kind = "Hotstring" {
        gShell.hsTriggerEdit.Value := it.Trigger
    } else {
        gShell.actionDDL.Text := (it.HasProp("Action") && it.Action = "run") ? "Run Program/URL" : "Send Text"
        gShell.chkCtrl.Value := InStr(it.Trigger, "^") ? 1 : 0
        gShell.chkAlt.Value := InStr(it.Trigger, "!") ? 1 : 0
        gShell.chkShift.Value := InStr(it.Trigger, "+") ? 1 : 0
        gShell.chkWin.Value := InStr(it.Trigger, "#") ? 1 : 0
        gShell.chkCaps.Value := InStr(it.Trigger, "CapsLock & ") ? 1 : 0
        base := it.Trigger
        base := StrReplace(base, "CapsLock & ")
        base := RegExReplace(base, "[\^\+!#]")
        gShell.hotkeyCtrl.Value := base
    }
}

UI_AddOrSave() {
    global gShell, gItems, gEditingIndex
    kind := gShell.typeDDL.Text
    desc := Trim(gShell.descEdit.Value)
    out := gShell.outputEdit.Value

    if kind = "Hotstring" {
        trig := Trim(gShell.hsTriggerEdit.Value)
        if trig = "" {
            UI_Status("Enter hotstring trigger")
            return
        }
        trig := StrUpper(trig)
        if StrLen(trig) > 32 {
            MsgBox("Max 32 chars for trigger.", "Limit", "Icon!")
            return
        }
        if !RegExMatch(trig, "^[A-Z0-9._-]{1,32}$") {
            UI_Status("Use A-Z, 0-9, . _ - only")
            return
        }
        item := {Kind: "Hotstring", Trigger: trig, Desc: desc, Output: out, Opts: "*C"}
    } else {
        if !gShell.hotkeyCtrl.Value {
            UI_Status("Pick a hotkey")
            return
        }
        trig := ""
        if gShell.chkCtrl.Value
            trig .= "^"
        if gShell.chkAlt.Value
            trig .= "!"
        if gShell.chkShift.Value
            trig .= "+"
        if gShell.chkWin.Value
            trig .= "#"
        if gShell.chkCaps.Value
            trig .= "CapsLock & "
        trig .= gShell.hotkeyCtrl.Value
        act := (gShell.actionDDL.Text = "Run Program/URL") ? "run" : "send"
        item := {Kind: "Hotkey", Trigger: trig, Desc: desc, Output: out, Action: act}
    }

    if gEditingIndex {
        gItems[gEditingIndex] := item
        gEditingIndex := 0
    } else {
        gItems.Push(item)
    }

    Save_All()
    ReRegister()
    UI_Populate()
    UI_ClearEditor()
    UI_Status("Saved!")
}

UI_Delete() {
    global gShell, gItems, gEditingIndex
    row := gShell.libraryLV.GetNext()
    if row = 0 {
        UI_Status("Select a row to delete")
        return
    }
    if MsgBox("Delete selected entry?", "Confirm", "YesNo Icon! 4096") = "Yes" {
        gItems.RemoveAt(row)
        gEditingIndex := 0
        Save_All()
        ReRegister()
        UI_Populate()
        UI_Status("Deleted")
    }
}

UI_Test() {
    global gShell
    text := gShell.outputEdit.Value
    if text = "" {
        UI_Status("No output to test")
        return
    }
    SafePaste(text)
    UI_Status("Sent to active window")
}

UI_Export() {
    global gShell, gItems
    code := "#Requires AutoHotkey v2.0+`n#SingleInstance Force`n`n"
    code .= "; Exported from AI-HUB v2`n"
    code .= "; " FormatTime(A_Now, "yyyy-MM-dd HH:mm") "`n`n"
    for it in gItems {
        if it.Kind = "Hotkey" {
            if it.HasProp("Action") && it.Action = "run"
                code .= it.Trigger ":: {`n    Run " Dq(it.Output) "`n}`n`n"
            else
                code .= it.Trigger ":: {`n    SendText(" Dq(it.Output) ")`n}`n`n"
        } else {
            opts := it.HasProp("Opts") ? it.Opts : "*C"
            code .= ":" opts ":" it.Trigger "::" it.Output "`n"
        }
    }
    gShell.gui.Opt("+OwnDialogs")
    path := FileSelect("S16", A_ScriptDir "\exported_shortcuts.ahk", "Export AHK", "AHK (*.ahk)")
    if !path
        return
    try FileDelete(path)
    FileAppend(code, path)
    UI_Status("Exported: " path)
}

UI_ClearEditor() {
    global gShell
    gShell.descEdit.Value := ""
    gShell.outputEdit.Value := ""
    gShell.hsTriggerEdit.Value := ""
    gShell.hotkeyCtrl.Value := ""
    gShell.chkCtrl.Value := 0
    gShell.chkAlt.Value := 0
    gShell.chkShift.Value := 0
    gShell.chkWin.Value := 0
    gShell.chkCaps.Value := 0
}

UI_Status(msg) {
    global gShell
    gShell.statusTxt.Text := msg
    SetTimer(() => (gShell.statusTxt.Text := "Ready - " gItems.Length " items loaded"), -3000)
}

; ============================================================
; TAB 2: PROMPTS (Custom AI Prompts)
; ============================================================

BuildPromptsTab() {
    global gShell, gPrompts

    gShell.gui.Add("Text", "xm+15 ym+45 c" DARK_TEXT, "Create/Edit Prompts for Ctrl+Alt+Z Menu and /slash commands")
    gShell.gui.SetFont("s9", "Segoe UI")

    gShell.gui.Add("Text", "xm+15 y+20 c" DARK_TEXT, "Menu Name:")
    gShell.promptNameEdit := gShell.gui.Add("Edit", "x+10 w200", "")
    ApplyDarkTheme(gShell.promptNameEdit)
    ApplyInputTheme(gShell.promptNameEdit)

    gShell.gui.Add("Text", "x+15 c" DARK_TEXT, "Shortcut:")
    gShell.promptShortcutEdit := gShell.gui.Add("Edit", "x+5 w80 Lowercase", "")
    ApplyDarkTheme(gShell.promptShortcutEdit)
    ApplyInputTheme(gShell.promptShortcutEdit)
    gShell.gui.Add("Text", "x+5 c888888", "(type /fix + space)")

    gShell.gui.Add("Text", "xm+15 y+15 c" DARK_TEXT, "Prompt Template:")
    gShell.gui.Add("Text", "xm+15 y+5 c888888", "Use {text} where selected text should go, or leave empty to append at end")
    gShell.promptTemplateEdit := gShell.gui.Add("Edit", "xm+15 y+5 w400 r6", "")
    ApplyDarkTheme(gShell.promptTemplateEdit)
    ApplyInputTheme(gShell.promptTemplateEdit)

    gShell.gui.Add("Text", "xm+15 y+15 c" DARK_TEXT, "Options:")
    gShell.promptReplaceChk := gShell.gui.Add("CheckBox", "x+10 c" DARK_TEXT " Checked", "Replace selected text")
    gShell.promptPopupChk := gShell.gui.Add("CheckBox", "x+15 c" DARK_TEXT, "Show in popup instead")

    gShell.btnSavePrompt := gShell.gui.Add("Button", "xm+15 y+20 w100", "Add/Save")
    gShell.btnSavePrompt.OnEvent("Click", (*) => SavePrompt())
    ApplyDarkTheme(gShell.btnSavePrompt)

    gShell.btnNewPrompt := gShell.gui.Add("Button", "x+10 w100", "New")
    gShell.btnNewPrompt.OnEvent("Click", (*) => ClearPromptEditor())
    ApplyDarkTheme(gShell.btnNewPrompt)

    gShell.btnDeletePrompt := gShell.gui.Add("Button", "x+10 w100", "Delete")
    gShell.btnDeletePrompt.OnEvent("Click", (*) => DeletePrompt())
    ApplyDarkTheme(gShell.btnDeletePrompt)

    gShell.btnMoveUp := gShell.gui.Add("Button", "x+20 w80", "Move Up")
    gShell.btnMoveUp.OnEvent("Click", (*) => MovePrompt(-1))
    ApplyDarkTheme(gShell.btnMoveUp)

    gShell.btnMoveDown := gShell.gui.Add("Button", "x+5 w80", "Move Down")
    gShell.btnMoveDown.OnEvent("Click", (*) => MovePrompt(1))
    ApplyDarkTheme(gShell.btnMoveDown)

    gShell.gui.Add("Text", "xm+15 y+25 c" DARK_TEXT, "Quick Add Templates:")

    quickTemplates := [
        {name: "+ Fix Grammar", prompt: "Fix all grammar, spelling, capitalization, and punctuation. Return ONLY the corrected text:"},
        {name: "+ Summarize", prompt: "Summarize this concisely. Return ONLY the summary:"},
        {name: "+ Professional", prompt: "Rewrite in a professional tone. Return ONLY the text:"},
        {name: "+ Simplify", prompt: "Simplify and explain in plain English. Return ONLY the text:"},
        {name: "+ Expand", prompt: "Expand with more detail. Return ONLY the expanded text:"}
    ]

    for i, tpl in quickTemplates {
        xPos := (i = 1) ? "xm+15 y+10" : "x+5"
        btn := gShell.gui.Add("Button", xPos " w100", tpl.name)
        btn.OnEvent("Click", AddQuickTemplate.Bind(tpl))
        ApplyDarkTheme(btn)
    }

    gShell.promptStatusTxt := gShell.gui.Add("Text", "xm+15 y+20 w400 c888888", "")

    gShell.gui.Add("Text", "x440 ym+45 c" DARK_TEXT, "Your Prompts (Ctrl+Alt+Z / Ctrl+Alt+A menus)")
    gShell.promptsLV := gShell.gui.Add("ListView", "x440 y+8 w530 h440 -Multi +Grid VScroll",
        ["#", "Menu Name", "Shortcut", "Prompt Preview"])
    gShell.promptsLV.OnEvent("Click", PromptLV_OnClick)
    gShell.promptsLV.OnEvent("DoubleClick", PromptLV_OnDoubleClick)
    ApplyDarkTheme(gShell.promptsLV)
    ApplyInputTheme(gShell.promptsLV)

    RefreshPromptsLV()
}

AddQuickTemplate(tpl, *) {
    global gShell, gPrompts
    prompt := {
        name: StrReplace(tpl.name, "+ ", ""),
        template: tpl.prompt,
        replace: true,
        popup: false
    }
    gPrompts.Push(prompt)
    SavePrompts()
    RefreshPromptsLV()
    gShell.promptStatusTxt.Text := "Added: " prompt.name
    SetTimer(() => (gShell.promptStatusTxt.Text := ""), -2000)
}

SavePrompt(*) {
    global gShell, gPrompts, gEditingPromptIndex
    name := Trim(gShell.promptNameEdit.Value)
    template := gShell.promptTemplateEdit.Value
    shortcut := Trim(StrLower(gShell.promptShortcutEdit.Value))
    shortcut := RegExReplace(shortcut, "[^a-z0-9]", "")  ; Only allow letters and numbers
    if name = "" {
        gShell.promptStatusTxt.Text := "Enter a menu name"
        return
    }
    if template = "" {
        gShell.promptStatusTxt.Text := "Enter a prompt template"
        return
    }
    if shortcut != "" && StrLen(shortcut) > 10 {
        gShell.promptStatusTxt.Text := "Shortcut max 10 characters"
        return
    }
    prompt := {
        name: name,
        template: template,
        shortcut: shortcut,
        replace: gShell.promptReplaceChk.Value ? true : false,
        popup: gShell.promptPopupChk.Value ? true : false
    }
    if gEditingPromptIndex > 0 {
        gPrompts[gEditingPromptIndex] := prompt
        gEditingPromptIndex := 0
    } else {
        gPrompts.Push(prompt)
    }
    SavePrompts()
    RegisterPromptShortcuts()
    RefreshPromptsLV()
    ClearPromptEditor()
    gShell.promptStatusTxt.Text := "Saved: " name
    SetTimer(() => (gShell.promptStatusTxt.Text := ""), -2000)
}

DeletePrompt(*) {
    global gShell, gPrompts, gEditingPromptIndex
    row := gShell.promptsLV.GetNext()
    if row <= 0 {
        gShell.promptStatusTxt.Text := "Select a prompt to delete"
        return
    }
    if MsgBox("Delete this prompt?", "Confirm", "YesNo Icon!") = "Yes" {
        gPrompts.RemoveAt(row)
        gEditingPromptIndex := 0
        SavePrompts()
        RefreshPromptsLV()
        ClearPromptEditor()
        gShell.promptStatusTxt.Text := "Deleted"
    }
}

MovePrompt(direction) {
    global gShell, gPrompts
    row := gShell.promptsLV.GetNext()
    if row <= 0
        return
    newPos := row + direction
    if newPos < 1 || newPos > gPrompts.Length
        return
    temp := gPrompts[row]
    gPrompts[row] := gPrompts[newPos]
    gPrompts[newPos] := temp
    SavePrompts()
    RefreshPromptsLV()
    gShell.promptsLV.Modify(newPos, "Select Focus")
}

ClearPromptEditor(*) {
    global gShell, gEditingPromptIndex
    gEditingPromptIndex := 0
    gShell.promptNameEdit.Value := ""
    gShell.promptShortcutEdit.Value := ""
    gShell.promptTemplateEdit.Value := ""
    gShell.promptReplaceChk.Value := 1
    gShell.promptPopupChk.Value := 0
}

RefreshPromptsLV() {
    global gShell, gPrompts
    gShell.promptsLV.Delete()
    for i, p in gPrompts {
        preview := StrReplace(SubStr(p.template, 1, 80), "`n", " ")
        if StrLen(p.template) > 80
            preview .= "..."
        shortcut := p.HasProp("shortcut") && p.shortcut != "" ? "/" p.shortcut : ""
        gShell.promptsLV.Add("", i, p.name, shortcut, preview)
    }
    gShell.promptsLV.ModifyCol(1, 30)
    gShell.promptsLV.ModifyCol(2, 130)
    gShell.promptsLV.ModifyCol(3, 70)
    gShell.promptsLV.ModifyCol(4, 290)
}

PromptLV_OnClick(lv, row) {
    global gShell, gPrompts, gEditingPromptIndex
    if row <= 0 || row > gPrompts.Length
        return
    p := gPrompts[row]
    gEditingPromptIndex := row
    gShell.promptNameEdit.Value := p.name
    gShell.promptShortcutEdit.Value := p.HasProp("shortcut") ? p.shortcut : ""
    gShell.promptTemplateEdit.Value := p.template
    gShell.promptReplaceChk.Value := p.HasProp("replace") ? p.replace : true
    gShell.promptPopupChk.Value := p.HasProp("popup") ? p.popup : false
}

PromptLV_OnDoubleClick(lv, row) {
    global gPrompts
    if row <= 0 || row > gPrompts.Length
        return
    TestPromptWithClipboard(row)
}

TestPromptWithClipboard(index) {
    global gPrompts
    if index <= 0 || index > gPrompts.Length
        return
    p := gPrompts[index]
    testText := A_Clipboard
    if testText = "" {
        MsgBox("Copy some text to clipboard first, then double-click to test.", "Test Prompt", "Icon!")
        return
    }
    if InStr(p.template, "{text}")
        fullPrompt := StrReplace(p.template, "{text}", testText)
    else
        fullPrompt := p.template "`n`n" testText
    ToolTip("Testing prompt...")
    response := CallAI(fullPrompt, [])
    ToolTip()
    MsgBox("Result:`n`n" response, "Prompt Test: " p.name, "Iconi")
}

LoadPrompts() {
    global gPrompts, PROMPTS_FILE
    gPrompts := []
    if !FileExist(PROMPTS_FILE)
        return
    try {
        jsonStr := FileRead(PROMPTS_FILE, "UTF-8")
        if jsonStr = "" || jsonStr = "[]"
            return
        jsonStr := Trim(jsonStr)
        if SubStr(jsonStr, 1, 1) != "["
            return
        pattern := '\{"name":"([^"]*)".*?"template":"((?:[^"\\]|\\.)*)"'
        pos := 1
        while RegExMatch(jsonStr, pattern, &m, pos) {
            ; Find the end of this object
            objStart := m.Pos
            objEnd := InStr(jsonStr, "}", , objStart)
            objStr := SubStr(jsonStr, objStart, objEnd - objStart + 1)

            ; Extract optional fields
            shortcut := ""
            if RegExMatch(objStr, '"shortcut"\s*:\s*"([^"]*)"', &sm)
                shortcut := sm[1]
            replaceVal := true
            if RegExMatch(objStr, '"replace"\s*:\s*(true|false)', &rm)
                replaceVal := (rm[1] = "true")
            popupVal := false
            if RegExMatch(objStr, '"popup"\s*:\s*(true|false)', &pm)
                popupVal := (pm[1] = "true")

            gPrompts.Push({
                name: UnescapeJSON(m[1]),
                template: UnescapeJSON(m[2]),
                shortcut: shortcut,
                replace: replaceVal,
                popup: popupVal
            })
            pos := objEnd + 1
        }
    }
    RegisterPromptShortcuts()
}

SavePrompts() {
    global gPrompts, PROMPTS_FILE
    jsonStr := "["
    for i, p in gPrompts {
        jsonStr .= "`n  {"
        jsonStr .= '"name":"' EscapeJSON(p.name) '", '
        jsonStr .= '"template":"' EscapeJSON(p.template) '", '
        jsonStr .= '"shortcut":"' (p.HasProp("shortcut") ? p.shortcut : "") '", '
        jsonStr .= '"replace":' (p.replace ? "true" : "false") ', '
        jsonStr .= '"popup":' (p.popup ? "true" : "false")
        jsonStr .= "}" (i < gPrompts.Length ? "," : "")
    }
    jsonStr .= "`n]"
    try FileDelete(PROMPTS_FILE)
    FileAppend(jsonStr, PROMPTS_FILE, "UTF-8")
}

; Register /slash command shortcuts for prompts
RegisterPromptShortcuts() {
    global gPrompts, gPromptShortcuts
    
    ; First unregister any existing prompt shortcuts
    for sig, _ in gPromptShortcuts {
        try Hotstring(sig, , false)
    }
    gPromptShortcuts.Clear()
    
    ; Register new shortcuts
    for i, p in gPrompts {
        if !p.HasProp("shortcut") || p.shortcut = ""
            continue
        
        ; Create hotstring like ":*C:/fix " that triggers prompt
        shortcut := "/" p.shortcut " "
        sig := ":*C:" shortcut
        
        ; Store the index and use a handler that looks it up
        try {
            Hotstring(sig, RunPromptShortcut.Bind(i), true)
            gPromptShortcuts[sig] := i
        }
    }
}

; Handler for /slash shortcuts
RunPromptShortcut(index, *) {
    global gPrompts, gSelectedText
    
    if index <= 0 || index > gPrompts.Length
        return
    
    p := gPrompts[index]
    
    ; Clear the typed shortcut by selecting and deleting
    shortcutLen := StrLen("/" p.shortcut " ")
    Send("{Backspace " shortcutLen "}")
    Sleep(50)
    
    ; Get selected text (user should select text BEFORE typing /shortcut)
    oldClip := A_Clipboard
    A_Clipboard := ""
    Send("^c")
    
    if ClipWait(0.5) {
        gSelectedText := A_Clipboard
        A_Clipboard := oldClip
        
        usePopup := p.HasProp("popup") ? p.popup : false
        ProcessWithPrompt(p.template, p.HasProp("replace") ? p.replace : true, usePopup)
    } else {
        A_Clipboard := oldClip
        ToolTip("Select text first, then type /" p.shortcut)
        SetTimer(() => ToolTip(), -2000)
    }
}

; ============================================================
; TAB 3: AI CHAT
; ============================================================

BuildAIChatTab() {
    global gShell
    gShell.gui.Add("Text", "xm+15 ym+45 c" DARK_TEXT, "Conversation")
    gShell.chatDisplay := gShell.gui.Add("Edit", "xm+15 y+8 w940 h380 ReadOnly Multi VScroll",
        "Welcome to AI-HUB Chat!`n`n" .
        "Configure your API key in Settings tab.`n`n" .
        "HOTKEYS:`n" .
        "  Ctrl+Alt+Z = PROMPT MENU (select text first)`n" .
        "  Ctrl+Space = Smart Fix (selects all, fixes everything)`n" .
        "  Ctrl+Alt+G = Show/Hide this window`n" .
        "  Ctrl+Alt+A = Quick Prompt Menu (select text, pick action)`n`n" .
        "---------------------------------------`n")
    ApplyDarkTheme(gShell.chatDisplay)
    ApplyInputTheme(gShell.chatDisplay)

    gShell.gui.Add("Text", "xm+15 y+15 c" DARK_TEXT, "Your Message:")
    gShell.chatInput := gShell.gui.Add("Edit", "xm+15 y+5 w820 r3", "")
    ApplyDarkTheme(gShell.chatInput)
    ApplyInputTheme(gShell.chatInput)

    gShell.btnSend := gShell.gui.Add("Button", "x+10 yp w100 h50", "Send")
    gShell.btnSend.OnEvent("Click", (*) => SendChatMessage())
    ApplyDarkTheme(gShell.btnSend)

    gShell.btnClearChat := gShell.gui.Add("Button", "xp y+5 w100", "Clear")
    gShell.btnClearChat.OnEvent("Click", (*) => ClearChat())
    ApplyDarkTheme(gShell.btnClearChat)

    gShell.gui.Add("Text", "xm+15 y+20 c" DARK_TEXT, "Quick Prompts:")
    prompts := [
        {name: "Fix Grammar", prefix: "Fix the grammar and spelling, return only the corrected text:"},
        {name: "Summarize", prefix: "Summarize this concisely:"},
        {name: "Explain", prefix: "Explain this in simple terms:"},
        {name: "Translate>EN", prefix: "Translate this to English:"},
        {name: "Code Review", prefix: "Review this code and suggest improvements:"}
    ]
    for i, p in prompts {
        xPos := (i = 1) ? "x+10" : "x+5"
        btn := gShell.gui.Add("Button", xPos " w100", p.name)
        btn.OnEvent("Click", QuickPrompt.Bind(p.prefix))
        ApplyDarkTheme(btn)
    }
}

SendChatMessage(*) {
    global gShell, gChatHistory
    userMsg := gShell.chatInput.Value
    if userMsg = ""
        return
    current := gShell.chatDisplay.Value
    current .= "`nYou: " userMsg "`n"
    gShell.chatDisplay.Value := current
    gChatHistory.Push({role: "user", content: userMsg})
    gShell.chatInput.Value := ""
    gShell.chatDisplay.Value .= "`nProcessing...`n"
    response := CallAI(userMsg, gChatHistory)
    current := gShell.chatDisplay.Value
    current := StrReplace(current, "`nProcessing...`n", "")
    current .= "`nAI: " response "`n`n---------------------------------------`n"
    gShell.chatDisplay.Value := current
    gChatHistory.Push({role: "assistant", content: response})
    SendMessage(0x115, 7, 0, gShell.chatDisplay.Hwnd)
}

QuickPrompt(prefix, *) {
    global gShell
    current := gShell.chatInput.Value
    gShell.chatInput.Value := prefix "`n`n" current
}

ClearChat(*) {
    global gShell, gChatHistory
    gChatHistory := []
    gShell.chatDisplay.Value := "Chat cleared.`n`n---------------------------------------`n"
}

; ============================================================
; TAB 4: DATA STORAGE
; ============================================================

BuildDataTab() {
    global gShell
    gShell.gui.Add("Text", "xm+15 ym+45 c" DARK_TEXT, "Add New Entry")

    gShell.gui.Add("Text", "xm+15 y+15 c" DARK_TEXT, "Category:")
    gShell.dataCatDDL := gShell.gui.Add("DropDownList", "x+10 w200 Choose1", [
        "General", "Personal", "API Keys", "Phone",
        "Email", "Address", "Dates", "Passwords", "Notes"
    ])
    ApplyDarkTheme(gShell.dataCatDDL)
    ApplyInputTheme(gShell.dataCatDDL)

    gShell.gui.Add("Text", "xm+15 y+12 c" DARK_TEXT, "Name:")
    gShell.dataNameEdit := gShell.gui.Add("Edit", "x+35 w250", "")
    ApplyDarkTheme(gShell.dataNameEdit)
    ApplyInputTheme(gShell.dataNameEdit)

    gShell.gui.Add("Text", "xm+15 y+12 c" DARK_TEXT, "Value:")
    gShell.dataValueEdit := gShell.gui.Add("Edit", "x+35 w250 r4", "")
    ApplyDarkTheme(gShell.dataValueEdit)
    ApplyInputTheme(gShell.dataValueEdit)

    gShell.gui.Add("Text", "xm+15 y+12 c" DARK_TEXT, "Tags:")
    gShell.dataTagsEdit := gShell.gui.Add("Edit", "x+40 w250", "")
    ApplyDarkTheme(gShell.dataTagsEdit)
    ApplyInputTheme(gShell.dataTagsEdit)

    gShell.btnAddData := gShell.gui.Add("Button", "xm+15 y+15 w120", "Add Entry")
    gShell.btnAddData.OnEvent("Click", (*) => AddDataEntry())
    ApplyDarkTheme(gShell.btnAddData)

    gShell.btnPasteData := gShell.gui.Add("Button", "x+10 w120", "Paste Value")
    gShell.btnPasteData.OnEvent("Click", (*) => (gShell.dataValueEdit.Value := A_Clipboard))
    ApplyDarkTheme(gShell.btnPasteData)

    gShell.gui.Add("Text", "x420 ym+45 c" DARK_TEXT, "Stored Data")
    gShell.gui.Add("Text", "x420 y+10 c888888", "Filter:")
    gShell.dataFilterDDL := gShell.gui.Add("DropDownList", "x+5 w120 Choose1", [
        "All", "General", "Personal", "API Keys", "Phone",
        "Email", "Address", "Dates", "Passwords", "Notes"
    ])
    gShell.dataFilterDDL.OnEvent("Change", (*) => RefreshDataList())
    ApplyDarkTheme(gShell.dataFilterDDL)
    ApplyInputTheme(gShell.dataFilterDDL)

    gShell.dataSearchEdit := gShell.gui.Add("Edit", "x+10 w150", "")
    gShell.dataSearchEdit.OnEvent("Change", (*) => RefreshDataList())
    ApplyDarkTheme(gShell.dataSearchEdit)
    ApplyInputTheme(gShell.dataSearchEdit)
    gShell.gui.Add("Text", "x+5 c888888", "Search")

    gShell.dataLV := gShell.gui.Add("ListView", "x420 y+10 w540 h350 -Multi +Grid",
        ["Category", "Name", "Value", "Tags"])
    gShell.dataLV.OnEvent("DoubleClick", CopyDataValue)
    ApplyDarkTheme(gShell.dataLV)
    ApplyInputTheme(gShell.dataLV)

    gShell.btnCopyData := gShell.gui.Add("Button", "x420 y+10 w80", "Copy")
    gShell.btnCopyData.OnEvent("Click", (*) => CopySelectedData())
    ApplyDarkTheme(gShell.btnCopyData)

    gShell.btnEditData := gShell.gui.Add("Button", "x+5 w80", "Edit")
    gShell.btnEditData.OnEvent("Click", (*) => EditDataEntry())
    ApplyDarkTheme(gShell.btnEditData)

    gShell.btnDelData := gShell.gui.Add("Button", "x+5 w80", "Delete")
    gShell.btnDelData.OnEvent("Click", (*) => DeleteDataEntry())
    ApplyDarkTheme(gShell.btnDelData)

    LoadStoredData()
    RefreshDataList()
}

AddDataEntry(*) {
    global gShell, gStoredData
    cat := gShell.dataCatDDL.Text
    name := gShell.dataNameEdit.Value
    value := gShell.dataValueEdit.Value
    tags := gShell.dataTagsEdit.Value
    if name = "" || value = "" {
        MsgBox("Enter both name and value.", "Missing Data", "Icon!")
        return
    }
    entry := {
        id: A_Now . A_MSec,
        category: cat,
        name: name,
        value: value,
        tags: tags,
        created: FormatTime(A_Now, "yyyy-MM-dd HH:mm"),
        modified: FormatTime(A_Now, "yyyy-MM-dd HH:mm")
    }
    gStoredData.Push(entry)
    SaveStoredData()
    RefreshDataList()
    gShell.dataNameEdit.Value := ""
    gShell.dataValueEdit.Value := ""
    gShell.dataTagsEdit.Value := ""
}

RefreshDataList(*) {
    global gShell, gStoredData
    gShell.dataLV.Delete()
    filterCat := gShell.dataFilterDDL.Text
    searchTerm := gShell.dataSearchEdit.Value
    for entry in gStoredData {
        if filterCat != "All" && entry.category != filterCat
            continue
        if searchTerm != "" {
            if !InStr(entry.name, searchTerm) && !InStr(entry.value, searchTerm) && !InStr(entry.tags, searchTerm)
                continue
        }
        displayValue := StrLen(entry.value) > 30 ? SubStr(entry.value, 1, 30) "..." : entry.value
        gShell.dataLV.Add("", entry.category, entry.name, displayValue, entry.tags)
    }
    gShell.dataLV.ModifyCol(1, 90)
    gShell.dataLV.ModifyCol(2, 120)
    gShell.dataLV.ModifyCol(3, 200)
    gShell.dataLV.ModifyCol(4, 120)
}

CopyDataValue(lv, row) {
    global gStoredData
    if row > 0 && row <= gStoredData.Length {
        A_Clipboard := gStoredData[row].value
        ToolTip("Copied!")
        SetTimer(() => ToolTip(), -1500)
    }
}

CopySelectedData(*) {
    global gShell, gStoredData
    row := gShell.dataLV.GetNext()
    if row > 0 {
        A_Clipboard := gStoredData[row].value
        ToolTip("Copied!")
        SetTimer(() => ToolTip(), -1500)
    }
}

EditDataEntry(*) {
    global gShell, gStoredData
    row := gShell.dataLV.GetNext()
    if row <= 0 {
        MsgBox("Select an entry to edit.", "No Selection", "Icon!")
        return
    }
    entry := gStoredData[row]
    gShell.dataCatDDL.Text := entry.category
    gShell.dataNameEdit.Value := entry.name
    gShell.dataValueEdit.Value := entry.value
    gShell.dataTagsEdit.Value := entry.tags
    gStoredData.RemoveAt(row)
    RefreshDataList()
}

DeleteDataEntry(*) {
    global gShell, gStoredData
    row := gShell.dataLV.GetNext()
    if row <= 0 {
        MsgBox("Select an entry to delete.", "No Selection", "Icon!")
        return
    }
    if MsgBox("Delete this entry?", "Confirm", "YesNo Icon!") = "Yes" {
        gStoredData.RemoveAt(row)
        SaveStoredData()
        RefreshDataList()
    }
}

; ============================================================
; TAB 5: SETTINGS
; ============================================================

BuildSettingsTab() {
    global gShell
    gShell.gui.Add("Text", "xm+15 ym+50 c" DARK_TEXT, "AI Provider")
    gShell.gui.SetFont("s10", "Segoe UI")

    gShell.gui.Add("Text", "xm+15 y+15 c" DARK_TEXT, "Provider:")
    gShell.providerDDL := gShell.gui.Add("DropDownList", "x+20 w150 Choose1", ["OpenAI", "Claude"])
    ApplyDarkTheme(gShell.providerDDL)
    ApplyInputTheme(gShell.providerDDL)

    gShell.gui.Add("Text", "xm+15 y+25 c" DARK_TEXT, "--- OpenAI Settings ---")
    gShell.gui.Add("Text", "xm+15 y+12 c" DARK_TEXT, "OpenAI Key:")
    gShell.openaiKeyEdit := gShell.gui.Add("Edit", "x+20 w450 Password", "")
    ApplyDarkTheme(gShell.openaiKeyEdit)
    ApplyInputTheme(gShell.openaiKeyEdit)

    gShell.gui.Add("Text", "xm+15 y+10 c" DARK_TEXT, "OpenAI Model:")
    gShell.openaiModelEdit := gShell.gui.Add("Edit", "x+5 w200", "gpt-4o-mini")
    ApplyDarkTheme(gShell.openaiModelEdit)
    ApplyInputTheme(gShell.openaiModelEdit)
    gShell.gui.Add("Text", "x+10 c888888", "(gpt-4o-mini is cheapest)")

    gShell.gui.Add("Text", "xm+15 y+25 c" DARK_TEXT, "--- Claude Settings ---")
    gShell.gui.Add("Text", "xm+15 y+12 c" DARK_TEXT, "Claude Key:")
    gShell.claudeKeyEdit := gShell.gui.Add("Edit", "x+25 w450 Password", "")
    ApplyDarkTheme(gShell.claudeKeyEdit)
    ApplyInputTheme(gShell.claudeKeyEdit)

    gShell.gui.Add("Text", "xm+15 y+10 c" DARK_TEXT, "Claude Model:")
    gShell.claudeModelEdit := gShell.gui.Add("Edit", "x+10 w250", "claude-sonnet-4-20250514")
    ApplyDarkTheme(gShell.claudeModelEdit)
    ApplyInputTheme(gShell.claudeModelEdit)

    gShell.btnSaveSettings := gShell.gui.Add("Button", "xm+15 y+30 w120", "Save Settings")
    gShell.btnSaveSettings.OnEvent("Click", (*) => SaveSettings())
    ApplyDarkTheme(gShell.btnSaveSettings)

    gShell.btnTestAPI := gShell.gui.Add("Button", "x+10 w120", "Test API")
    gShell.btnTestAPI.OnEvent("Click", (*) => TestAPIConnection())
    ApplyDarkTheme(gShell.btnTestAPI)

    gShell.gui.Add("Text", "xm+15 y+40 c" DARK_TEXT, "Global Hotkeys")
    gShell.gui.Add("Text", "xm+15 y+15 c888888", "Ctrl+Alt+Z         PROMPT MENU (select text, pick action)")
    gShell.gui.Add("Text", "xm+15 y+8 c888888", "Ctrl+Space         Smart Fix (select all, fix everything)")
    gShell.gui.Add("Text", "xm+15 y+8 c888888", "Ctrl+Alt+G         Show/Hide AI-HUB window")
    gShell.gui.Add("Text", "xm+15 y+8 c888888", "Ctrl+Alt+A         Quick Prompt Menu (select text, pick action)")
    gShell.gui.Add("Text", "xm+15 y+8 c888888", "Alt+H              Toggle Dictation (Win+H)")
    gShell.gui.Add("Text", "xm+15 y+8 c888888", "Ctrl+Alt+T         Toggle Always On Top")
    gShell.gui.Add("Text", "xm+15 y+8 c888888", "Ctrl+Alt+Y         Toggle Remember Position")
    gShell.gui.Add("Text", "xm+15 y+8 c888888", "Ctrl+Shift+Q       Save selection as Markdown (Downloads)")
    gShell.gui.Add("Text", "xm+15 y+8 c888888", "Ctrl+Shift+W       Save selection as Markdown (Save As)")
    gShell.gui.Add("Text", "xm+15 y+15 c888888", "Ctrl+Z             Undo after any AI action")

    gShell.gui.Add("Text", "xm+15 y+30 c" DARK_TEXT, "Backup && Restore")
    gShell.gui.Add("Text", "xm+15 y+8 c888888", "Save all your settings, prompts, hotkeys, and data before making changes")

    gShell.btnBackup := gShell.gui.Add("Button", "xm+15 y+10 w150", "Create Backup")
    gShell.btnBackup.OnEvent("Click", (*) => BackupAllConfig())
    ApplyDarkTheme(gShell.btnBackup)

    gShell.btnRestore := gShell.gui.Add("Button", "x+10 w150", "Restore from Backup")
    gShell.btnRestore.OnEvent("Click", (*) => RestoreConfig())
    ApplyDarkTheme(gShell.btnRestore)

    gShell.gui.Add("Text", "xm+15 y+30 cFF6666", "Danger Zone")
    gShell.btnClearHotkeys := gShell.gui.Add("Button", "xm+15 y+15 w150", "Clear All Hotkeys")
    gShell.btnClearHotkeys.OnEvent("Click", (*) => ClearAllHotkeys())
    ApplyDarkTheme(gShell.btnClearHotkeys)

    gShell.btnClearData := gShell.gui.Add("Button", "x+10 w150", "Clear All Data")
    gShell.btnClearData.OnEvent("Click", (*) => ClearAllData())
    ApplyDarkTheme(gShell.btnClearData)

    gShell.btnClearPrompts := gShell.gui.Add("Button", "x+10 w150", "Clear All Prompts")
    gShell.btnClearPrompts.OnEvent("Click", (*) => ClearAllPrompts())
    ApplyDarkTheme(gShell.btnClearPrompts)
}

SaveSettings(*) {
    global gShell, CONFIG_FILE
    content := "[Settings]`n"
    content .= "provider=" gShell.providerDDL.Text "`n"
    content .= "openaiKey=" gShell.openaiKeyEdit.Value "`n"
    content .= "claudeKey=" gShell.claudeKeyEdit.Value "`n"
    content .= "openaiModel=" gShell.openaiModelEdit.Value "`n"
    content .= "claudeModel=" gShell.claudeModelEdit.Value "`n"
    try FileDelete(CONFIG_FILE)
    FileAppend(content, CONFIG_FILE)
    ToolTip("Settings saved!")
    SetTimer(() => ToolTip(), -1500)
}

LoadSettings() {
    global gShell, CONFIG_FILE
    if !FileExist(CONFIG_FILE)
        return
    try {
        provider := IniRead(CONFIG_FILE, "Settings", "provider", "OpenAI")
        gShell.providerDDL.Text := provider
        gShell.openaiKeyEdit.Value := IniRead(CONFIG_FILE, "Settings", "openaiKey", "")
        gShell.claudeKeyEdit.Value := IniRead(CONFIG_FILE, "Settings", "claudeKey", "")
        gShell.openaiModelEdit.Value := IniRead(CONFIG_FILE, "Settings", "openaiModel", "gpt-4o-mini")
        gShell.claudeModelEdit.Value := IniRead(CONFIG_FILE, "Settings", "claudeModel", "claude-sonnet-4-20250514")
    }
}

TestAPIConnection(*) {
    global gShell
    provider := gShell.providerDDL.Text
    if provider = "OpenAI" {
        if gShell.openaiKeyEdit.Value = "" {
            MsgBox("Enter OpenAI API key first.", "Missing Key", "Icon!")
            return
        }
    } else {
        if gShell.claudeKeyEdit.Value = "" {
            MsgBox("Enter Claude API key first.", "Missing Key", "Icon!")
            return
        }
    }
    ToolTip("Testing " provider " connection...")
    result := CallAI("Say 'Connection successful!' in exactly those words.", [])
    ToolTip()
    if InStr(result, "successful") || InStr(result, "Connection")
        MsgBox("API connection working!", "Success", "Iconi")
    else
        MsgBox("Response: " result, "API Test Result", "Icon!")
}

ClearAllHotkeys(*) {
    global gItems
    if MsgBox("Delete ALL shortcuts? This cannot be undone!", "Confirm", "YesNo Icon!") = "Yes" {
        Unregister_All()
        gItems := []
        Save_All()
        UI_Populate()
    }
}

ClearAllData(*) {
    global gStoredData
    if MsgBox("Delete ALL stored data? This cannot be undone!", "Confirm", "YesNo Icon!") = "Yes" {
        gStoredData := []
        SaveStoredData()
        RefreshDataList()
    }
}

ClearAllPrompts(*) {
    global gPrompts
    if MsgBox("Delete ALL prompts? This cannot be undone!", "Confirm", "YesNo Icon!") = "Yes" {
        gPrompts := []
        SavePrompts()
        RefreshPromptsLV()
        ClearPromptEditor()
    }
}

; ============================================================
; BACKUP & RESTORE
; ============================================================

BackupAllConfig(*) {
    global CFG_DIR, BACKUP_DIR, HOTKEY_FILE, HOTSTR_FILE, DATA_FILE, CONFIG_FILE, PROMPTS_FILE

    if !DirExist(BACKUP_DIR)
        DirCreate(BACKUP_DIR)

    ts := FormatTime(A_Now, "yyyy-MM-dd_HH-mm-ss")
    backupPath := BACKUP_DIR "\" ts
    DirCreate(backupPath)

    count := 0
    for f in [HOTKEY_FILE, HOTSTR_FILE, DATA_FILE, CONFIG_FILE, PROMPTS_FILE] {
        if FileExist(f) {
            try {
                FileCopy(f, backupPath "\", true)
                count++
            }
        }
    }

    MsgBox(count " files backed up to:`n" backupPath, "Backup Complete", "Iconi")
}

RestoreConfig(*) {
    global BACKUP_DIR, CFG_DIR

    if !DirExist(BACKUP_DIR) {
        MsgBox("No backups found. Create a backup first.", "Restore", "Icon!")
        return
    }

    ; Check if any backup folders exist
    hasBackups := false
    Loop Files, BACKUP_DIR "\*", "D"
        hasBackups := true
    if !hasBackups {
        MsgBox("No backups found. Create a backup first.", "Restore", "Icon!")
        return
    }

    selectedFolder := DirSelect(BACKUP_DIR, 0, "Select Backup Folder to Restore")
    if !selectedFolder
        return

    ; Verify it has files
    hasFiles := false
    Loop Files, selectedFolder "\*.*"
        hasFiles := true
    if !hasFiles {
        MsgBox("Selected folder is empty.", "Restore", "Icon!")
        return
    }

    if MsgBox("Restore from:`n" selectedFolder "`n`nThis will overwrite your current settings.`nContinue?", "Confirm Restore", "YesNo Icon!") != "Yes"
        return

    count := 0
    Loop Files, selectedFolder "\*.*" {
        try {
            FileCopy(A_LoopFileFullPath, CFG_DIR "\", true)
            count++
        }
    }

    result := MsgBox("Restored " count " files.`nReload the app now to apply changes?", "Restore Complete", "YesNo Iconi")
    if result = "Yes"
        Reload()
}

; ============================================================
; AI API CALLS
; ============================================================

CallAI(prompt, history) {
    global gShell
    provider := "OpenAI"
    try provider := gShell.providerDDL.Text
    if provider = "OpenAI"
        return CallOpenAI(prompt, history)
    else
        return CallClaude(prompt, history)
}

CallOpenAI(prompt, history) {
    global gShell
    apiKey := ""
    model := "gpt-4o-mini"
    try {
        apiKey := gShell.openaiKeyEdit.Value
        model := gShell.openaiModelEdit.Value
    }
    if apiKey = ""
        return "Please configure your OpenAI API key in Settings."

    messages := "["
    for i, msg in history {
        messages .= '{"role":"' msg.role '","content":"' EscapeJSON(msg.content) '"},'
    }
    if prompt != ""
        messages .= '{"role":"user","content":"' EscapeJSON(prompt) '"}'
    else if history.Length > 0
        messages := SubStr(messages, 1, -1)
    messages .= "]"

    body := '{"model":"' model '","max_tokens":16000,"messages":' messages '}'

    try {
        whr := ComObject("WinHttp.WinHttpRequest.5.1")
        whr.Open("POST", "https://api.openai.com/v1/chat/completions", true)
        whr.SetRequestHeader("Content-Type", "application/json")
        whr.SetRequestHeader("Authorization", "Bearer " apiKey)
        whr.Send(body)
        whr.WaitForResponse()
        responseText := whr.ResponseText
        if RegExMatch(responseText, '"content"\s*:\s*"((?:[^"\\]|\\.)*)"', &match)
            return UnescapeJSON(match[1])
        else if InStr(responseText, "error") {
            if RegExMatch(responseText, '"message"\s*:\s*"([^"]*)"', &errMatch)
                return "API Error: " errMatch[1]
            return "API Error - check your key and settings"
        }
        return "Response received but couldn't parse."
    } catch as e {
        return "Request failed: " e.Message
    }
}

CallClaude(prompt, history) {
    global gShell
    apiKey := ""
    model := "claude-sonnet-4-20250514"
    try {
        apiKey := gShell.claudeKeyEdit.Value
        model := gShell.claudeModelEdit.Value
    }
    if apiKey = ""
        return "Please configure your Claude API key in Settings."

    messages := "["
    for i, msg in history {
        messages .= '{"role":"' msg.role '","content":"' EscapeJSON(msg.content) '"},'
    }
    if prompt != ""
        messages .= '{"role":"user","content":"' EscapeJSON(prompt) '"}'
    else if history.Length > 0
        messages := SubStr(messages, 1, -1)
    messages .= "]"

    body := '{"model":"' model '","max_tokens":16000,"messages":' messages '}'

    try {
        whr := ComObject("WinHttp.WinHttpRequest.5.1")
        whr.Open("POST", "https://api.anthropic.com/v1/messages", true)
        whr.SetRequestHeader("Content-Type", "application/json")
        whr.SetRequestHeader("x-api-key", apiKey)
        whr.SetRequestHeader("anthropic-version", "2023-06-01")
        whr.Send(body)
        whr.WaitForResponse()
        responseText := whr.ResponseText
        if RegExMatch(responseText, '"text"\s*:\s*"((?:[^"\\]|\\.)*)"', &match)
            return UnescapeJSON(match[1])
        else if InStr(responseText, "error") {
            if RegExMatch(responseText, '"message"\s*:\s*"([^"]*)"', &errMatch)
                return "API Error: " errMatch[1]
            return "API Error - check your key and settings"
        }
        return "Response received but couldn't parse."
    } catch as e {
        return "Request failed: " e.Message
    }
}

; ============================================================
; FILE I/O
; ============================================================

Load_All() {
    global gItems, HOTKEY_FILE, HOTSTR_FILE
    gItems := []
    hkText := ""
    try hkText := FileRead(HOTKEY_FILE, "UTF-8")
    if hkText != "" {
        for _, line in StrSplit(hkText, "`n", "`r") {
            line := Trim(line)
            if line = ""
                continue
            parts := StrSplit(line, "|")
            if parts.Length >= 4 {
                gItems.Push({
                    Kind: "Hotkey",
                    Trigger: parts[1],
                    Desc: parts[2],
                    Action: parts[3],
                    Output: parts[4]
                })
            }
        }
    }
    hsText := ""
    try hsText := FileRead(HOTSTR_FILE, "UTF-8")
    if hsText != "" {
        for _, line in StrSplit(hsText, "`n", "`r") {
            line := Trim(line)
            if line = ""
                continue
            if RegExMatch(line, "U)^:(?<opts>.*?):(?<abbr>.*?)::(?<repl>.*)$", &m) {
                gItems.Push({
                    Kind: "Hotstring",
                    Trigger: m["abbr"],
                    Desc: "",
                    Output: m["repl"],
                    Opts: m["opts"]
                })
            }
        }
    }
    if gItems.Length = 0 {
        gItems.Push({Kind: "Hotkey", Trigger: "^!l", Desc: "Quick email", Action: "send", Output: "example@email.com"})
        gItems.Push({Kind: "Hotstring", Trigger: "MYEMAIL", Desc: "Email shortcut", Output: "example@email.com", Opts: "*C"})
        Save_All()
    }
}

Save_All() {
    global gItems, HOTKEY_FILE, HOTSTR_FILE
    hk := ""
    hs := ""
    for it in gItems {
        if it.Kind = "Hotkey" {
            act := it.HasProp("Action") ? it.Action : "send"
            hk .= it.Trigger "|" (it.Desc ? it.Desc : "") "|" act "|" it.Output "`n"
        } else {
            opts := it.HasProp("Opts") && it.Opts ? it.Opts : "*C"
            hs .= ":" opts ":" it.Trigger "::" it.Output "`n"
        }
    }
    try FileDelete(HOTKEY_FILE)
    try FileDelete(HOTSTR_FILE)
    FileAppend(hk, HOTKEY_FILE)
    FileAppend(hs, HOTSTR_FILE)
}

LoadStoredData() {
    global gStoredData, DATA_FILE
    gStoredData := []
    if !FileExist(DATA_FILE)
        return
    try {
        jsonStr := FileRead(DATA_FILE, "UTF-8")
        if jsonStr = "" || jsonStr = "[]"
            return
        jsonStr := Trim(jsonStr)
        if SubStr(jsonStr, 1, 1) = "[" {
            pattern := '\{"id":"([^"]*)".*?"category":"([^"]*)".*?"name":"([^"]*)".*?"value":"([^"]*)".*?"tags":"([^"]*)".*?"created":"([^"]*)".*?"modified":"([^"]*)"\}'
            pos := 1
            while RegExMatch(jsonStr, pattern, &m, pos) {
                gStoredData.Push({
                    id: m[1],
                    category: UnescapeJSON(m[2]),
                    name: UnescapeJSON(m[3]),
                    value: UnescapeJSON(m[4]),
                    tags: UnescapeJSON(m[5]),
                    created: m[6],
                    modified: m[7]
                })
                pos := m.Pos + m.Len
            }
        }
    }
}

SaveStoredData() {
    global gStoredData, DATA_FILE
    jsonStr := "["
    for i, entry in gStoredData {
        jsonStr .= "`n  {"
        jsonStr .= '"id":"' entry.id '", '
        jsonStr .= '"category":"' EscapeJSON(entry.category) '", '
        jsonStr .= '"name":"' EscapeJSON(entry.name) '", '
        jsonStr .= '"value":"' EscapeJSON(entry.value) '", '
        jsonStr .= '"tags":"' EscapeJSON(entry.tags) '", '
        jsonStr .= '"created":"' entry.created '", '
        jsonStr .= '"modified":"' entry.modified '"'
        jsonStr .= "}" (i < gStoredData.Length ? "," : "")
    }
    jsonStr .= "`n]"
    try FileDelete(DATA_FILE)
    FileAppend(jsonStr, DATA_FILE, "UTF-8")
}

; ============================================================
; REGISTRATION
; ============================================================

Register_All() {
    global gItems, gHKMap, gHSMap, gShell
    enableHK := true
    try enableHK := gShell.enableHK.Value
    if enableHK {
        for it in gItems {
            if it.Kind != "Hotkey"
                continue
            k := it.Trigger
            try {
                Hotkey(k, Hotkey_Handler, "On")
                gHKMap[k] := it
            }
        }
    }
    enableHS := true
    try enableHS := gShell.enableHS.Value
    if enableHS {
        for it in gItems {
            if it.Kind != "Hotstring"
                continue
            opts := it.HasProp("Opts") && it.Opts ? it.Opts : "*C"
            sig := ":" opts ":" it.Trigger
            try {
                Hotstring(sig, it.Output, true)
                gHSMap[sig] := it.Output
            }
        }
    }
}

Unregister_All() {
    global gHKMap, gHSMap
    for k, _ in gHKMap
        try Hotkey(k, Hotkey_Handler, "Off")
    gHKMap.Clear()
    for s, _ in gHSMap
        try Hotstring(s, , false)
    gHSMap.Clear()
}

ReRegister() {
    Unregister_All()
    Register_All()
}

Hotkey_Handler(*) {
    global gHKMap
    hk := A_ThisHotkey
    if !gHKMap.Has(hk)
        return
    it := gHKMap[hk]
    act := it.HasProp("Action") ? it.Action : "send"
    if act = "run"
        Run(it.Output)
    else
        SafePaste(it.Output)
}

; ============================================================
; HELPERS
; ============================================================

SafePaste(s) {
    old := ClipboardAll()
    A_Clipboard := s
    ClipWait(0.5)
    Send("^v")
    Sleep(60)
    A_Clipboard := old
}

EscapeJSON(str) {
    str := StrReplace(str, "\", "\\")
    str := StrReplace(str, '"', '\"')
    str := StrReplace(str, "`n", "\n")
    str := StrReplace(str, "`r", "\r")
    str := StrReplace(str, "`t", "\t")
    return str
}

UnescapeJSON(str) {
    str := StrReplace(str, "\n", "`n")
    str := StrReplace(str, "\r", "`r")
    str := StrReplace(str, "\t", "`t")
    str := StrReplace(str, '\"', '"')
    str := StrReplace(str, "\\", "\")
    return str
}

Dq(s) => Chr(34) . StrReplace(s, '"', '""') . Chr(34)

OnGuiResize(thisGui, minMax, width, height) {
    global gShell
    if minMax = -1
        return
    try gShell.tabs.Move(,, width - 20, height - 60)
}

; ============================================================
; GLOBAL HOTKEYS
; ============================================================

^!g:: {
    ToggleGui()
}

!h:: {
    Send("#h")
}

^!t:: {
    ToggleAlwaysOnTop()
}

^!y:: {
    ToggleRememberPos()
}

^+q:: {
    SaveMarkdownAuto()
}

^+w:: {
    SaveMarkdownAs()
}

^!a:: {
    global gShell, gPrompts, gSelectedText

    oldClip := A_Clipboard
    A_Clipboard := ""
    Send("^c")

    if !ClipWait(1) {
        A_Clipboard := oldClip
        ToolTip("Select some text first!")
        SetTimer(() => ToolTip(), -1500)
        return
    }

    gSelectedText := A_Clipboard
    A_Clipboard := oldClip

    actionMenu := Menu()

    if gPrompts.Length > 0 {
        for i, p in gPrompts {
            num := (i <= 9) ? "&" i " " : (i = 10) ? "&0 " : ""
            actionMenu.Add(num . p.name, RunPromptFromMenu.Bind(i))
        }
    } else {
        actionMenu.Add("&1 Fix Grammar", (*) => ProcessWithPrompt("Fix all grammar, spelling, and punctuation. Return ONLY the corrected text:", true, false))
        actionMenu.Add("&2 Summarize", (*) => ProcessWithPrompt("Summarize this concisely:", true, false))
        actionMenu.Add("&3 Explain", (*) => ProcessWithPrompt("Explain this in simple terms:", false, true))
        actionMenu.Add("&4 Professional", (*) => ProcessWithPrompt("Rewrite in a professional tone:", true, false))
    }

    actionMenu.Add()
    actionMenu.Add("Open AI Chat...", (*) => (ShowGui(), gShell.tabs.Value := 3))
    actionMenu.Add("Edit Prompts...", (*) => (ShowGui(), gShell.tabs.Value := 2))

    CoordMode("Menu", "Screen")
    MouseGetPos(&mx, &my)
    actionMenu.Show(mx, my - 10)
}

; Ctrl+Alt+Z = Prompt Menu
^!z:: {
    global gShell, gPrompts, gSelectedText, gPopupMode

    oldClip := A_Clipboard
    A_Clipboard := ""
    Send("^c")

    if !ClipWait(1) {
        A_Clipboard := oldClip
        ToolTip("Select some text first!")
        SetTimer(() => ToolTip(), -1500)
        return
    }

    gSelectedText := A_Clipboard
    A_Clipboard := oldClip

    promptMenu := Menu()
    promptMenu.Add("Show in popup (toggle)", (*) => TogglePopupMode())
    if gPopupMode
        promptMenu.Check("Show in popup (toggle)")
    promptMenu.Add()

    if gPrompts.Length > 0 {
        for i, p in gPrompts {
            shortcut := (i <= 9) ? "&" i " - " : (i = 10) ? "&0 - " : ""
            menuText := shortcut . p.name
            promptMenu.Add(menuText, RunPromptFromMenu.Bind(i))
        }
        promptMenu.Add()
    }

    if gPrompts.Length = 0 {
        promptMenu.Add("&1 - Fix Grammar && Spelling", (*) => ProcessWithPrompt("Fix all grammar, spelling, capitalization, and punctuation. Return ONLY the corrected text:", true, false))
        promptMenu.Add("&2 - Summarize", (*) => ProcessWithPrompt("Summarize this concisely. Return ONLY the summary:", true, false))
        promptMenu.Add("&3 - Make Professional", (*) => ProcessWithPrompt("Rewrite in a professional tone. Return ONLY the text:", true, false))
        promptMenu.Add("&4 - Simplify", (*) => ProcessWithPrompt("Simplify and explain in plain English. Return ONLY the text:", true, false))
        promptMenu.Add("&5 - Expand", (*) => ProcessWithPrompt("Expand with more detail. Return ONLY the expanded text:", true, false))
        promptMenu.Add()
        promptMenu.Add("Add custom prompts in Prompts tab...", (*) => (ShowGui(), gShell.tabs.Value := 2))
    }

    promptMenu.Show()
}

TogglePopupMode() {
    global gPopupMode
    gPopupMode := !gPopupMode
    ToolTip(gPopupMode ? "Popup mode ON" : "Popup mode OFF")
    SetTimer(() => ToolTip(), -1500)
}

RunPromptFromMenu(index, *) {
    global gPrompts, gPopupMode
    if index <= 0 || index > gPrompts.Length
        return
    p := gPrompts[index]
    usePopup := p.HasProp("popup") ? p.popup : false
    if gPopupMode
        usePopup := true
    ProcessWithPrompt(p.template, p.HasProp("replace") ? p.replace : true, usePopup)
}

ProcessWithPrompt(promptTemplate, replaceText := true, showPopup := false) {
    global gSelectedText
    if !gSelectedText || gSelectedText = "" {
        ToolTip("No text selected!")
        SetTimer(() => ToolTip(), -1500)
        return
    }
    ToolTip("Processing...")
    if InStr(promptTemplate, "{text}")
        fullPrompt := StrReplace(promptTemplate, "{text}", gSelectedText)
    else
        fullPrompt := promptTemplate "`n`n" gSelectedText
    response := CallAI(fullPrompt, [])
    ToolTip()
    if InStr(response, "API Error") || InStr(response, "configure") || InStr(response, "failed") {
        MsgBox(response, "AI Error", "Icon!")
        return
    }
    response := Trim(response)
    if SubStr(response, 1, 1) = '"' && SubStr(response, -1) = '"'
        response := SubStr(response, 2, -1)
    if showPopup {
        MsgBox(response, "AI Response", "Iconi")
    } else if replaceText {
        oldClip := A_Clipboard
        A_Clipboard := response
        ClipWait(1)
        Send("^v")
        Sleep(100)
        A_Clipboard := oldClip
        ToolTip("Done! (Ctrl+Z to undo)")
        SetTimer(() => ToolTip(), -2000)
    } else {
        A_Clipboard := response
        ToolTip("Copied to clipboard!")
        SetTimer(() => ToolTip(), -2000)
    }
}

^Space:: {
    global gShell
    oldClip := A_Clipboard
    A_Clipboard := ""
    Send("^a")
    Sleep(50)
    Send("^c")
    if !ClipWait(2) {
        A_Clipboard := oldClip
        ToolTip("No text found!")
        SetTimer(() => ToolTip(), -1500)
        return
    }
    textToFix := A_Clipboard
    if StrLen(textToFix) < 2 {
        A_Clipboard := oldClip
        return
    }
    ToolTip("Fixing text...")
    fixPrompt := "Fix and improve this text. Correct all grammar, spelling, capitalization, and punctuation errors. Make the text coherent and well-organized while preserving the original meaning and intent. Return ONLY the corrected text with no explanations, no quotes, no markdown formatting - just the clean corrected text:`n`n" textToFix
    response := CallAI(fixPrompt, [])
    ToolTip()
    if InStr(response, "API Error") || InStr(response, "configure") || InStr(response, "failed") {
        MsgBox(response, "Smart Fix Error", "Icon!")
        A_Clipboard := oldClip
        Send("{End}")
        return
    }
    response := Trim(response)
    if SubStr(response, 1, 1) = '"' && SubStr(response, -1) = '"'
        response := SubStr(response, 2, -1)
    A_Clipboard := response
    ClipWait(1)
    Send("^v")
    Sleep(100)
    A_Clipboard := oldClip
    ToolTip("Fixed! (Ctrl+Z to undo)")
    SetTimer(() => ToolTip(), -2000)
}
