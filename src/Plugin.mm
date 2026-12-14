// JSON String Converter - Nextpad++ plugin (macOS port of the Notepad++
// plugin by Meysam Mahdavirad, https://github.com/meysam-mahdavirad/JsonStringConverter).
// Converts an escaped JSON string ("{\"a\":1}") into real, formatted JSON.
//
// The JSON engine (JsonCore.cpp/.h) is the upstream code, unmodified. This
// file replaces the Windows plugin shell (Plugin.cpp): the same five commands
// against the same Scintilla messages, routed through NppData._sendMessage,
// with NSAlert in place of MessageBoxW.
#import <Cocoa/Cocoa.h>
#include <string>
#include "NppPluginInterfaceMac.h"
#include "JsonCore.h"

// ---------------------------------------------------------------------------
// Minimal subset of Scintilla messages (values identical on all platforms),
// mirroring the upstream plugin's approach of defining just what it uses.
// ---------------------------------------------------------------------------
#define SCI_GETLENGTH            2006
#define SCI_GETEOLMODE           2030
#define SCI_BEGINUNDOACTION      2078
#define SCI_ENDUNDOACTION        2079
#define SCI_GETCODEPAGE          2137
#define SCI_GETSELECTIONSTART    2143
#define SCI_GETSELECTIONEND      2145
#define SCI_SETSEL               2160
#define SCI_SETTARGETSTART       2190
#define SCI_SETTARGETEND         2192
#define SCI_REPLACETARGET        2194
#define SCI_GETCHARACTERPOINTER  2520
#define SC_CP_UTF8               65001
#define SC_EOL_CRLF 0
#define SC_EOL_CR   1

// Language type for NPPM_SETCURRENTLANGTYPE (Windows LangType numbering,
// which the macOS host keeps: NppPluginManager.mm maps 57 -> json).
#define L_JSON 57

#ifndef JSC_VERSION
#define JSC_VERSION "dev"
#endif

// ---------------------------------------------------------------------------
static const char PLUGIN_NAME[] = "JSON String Converter";
static struct NppData g_npp;

static void cmdUnescapeAndFormat(void);
static void cmdUnescapeOnly(void);
static void cmdPrettyPrint(void);
static void cmdMinify(void);
static void cmdEscape(void);
static void cmdAbout(void);

// Cmd+Option+Shift+J, matching the Windows plugin's Ctrl+Alt+Shift+J.
// The host currently ignores plugin-supplied shortcuts; assign one in
// Edit > Shortcut Mapper... (kept here for when the host wires _pShKey).
static struct ShortcutKey g_keyMain = { false, true, true, true, 'J' };

static struct FuncItem g_funcs[] = {
    { "JSON string -> JSON (formatted)",     cmdUnescapeAndFormat, 0, false, &g_keyMain },
    { "JSON string -> JSON (unescape only)", cmdUnescapeOnly,      0, false, nullptr },
    { "",                                    nullptr,              0, false, nullptr },
    { "Pretty print JSON",                   cmdPrettyPrint,       0, false, nullptr },
    { "Minify JSON",                         cmdMinify,            0, false, nullptr },
    { "JSON -> JSON string (escape)",        cmdEscape,            0, false, nullptr },
    { "",                                    nullptr,              0, false, nullptr },
    { "About",                               cmdAbout,             0, false, nullptr },
};
static const int FUNC_COUNT = (int)(sizeof(g_funcs) / sizeof(g_funcs[0]));

// ---------------------------------------------------------------- helpers
static NppHandle currentScintilla(void) {
    int which = -1;
    g_npp._sendMessage(g_npp._nppHandle, NPPM_GETCURRENTSCINTILLA, 0, (intptr_t)&which);
    if (which < 0) return 0;
    return which == 0 ? g_npp._scintillaMainHandle : g_npp._scintillaSecondHandle;
}

static intptr_t sci(NppHandle h, uint32_t msg, uintptr_t w = 0, intptr_t l = 0) {
    return g_npp._sendMessage(h, msg, w, l);
}

static void showError(const std::string &msg) {
    NSAlert *alert = [NSAlert new];
    alert.alertStyle = NSAlertStyleWarning;
    alert.messageText = @(PLUGIN_NAME);
    alert.informativeText = [NSString stringWithUTF8String:msg.c_str()] ?: @"Error";
    [alert runModal];
}

struct Target {
    NppHandle   h = 0;
    intptr_t    start = 0, end = 0;
    bool        wholeDoc = false;
    std::string text;
    jsc::Options opt;
};

// Uses the selection if there is one, otherwise the whole document.
static bool getTarget(Target &t) {
    t.h = currentScintilla();
    if (!t.h) return false;
    t.start = sci(t.h, SCI_GETSELECTIONSTART);
    t.end   = sci(t.h, SCI_GETSELECTIONEND);
    if (t.start == t.end) {
        t.start = 0;
        t.end = sci(t.h, SCI_GETLENGTH);
        t.wholeDoc = true;
    }
    const char *p = (const char *)sci(t.h, SCI_GETCHARACTERPOINTER);
    if (!p) return false;
    t.text.assign(p + t.start, (size_t)(t.end - t.start));

    t.opt.utf8 = sci(t.h, SCI_GETCODEPAGE) == SC_CP_UTF8;
    switch (sci(t.h, SCI_GETEOLMODE)) {
        case SC_EOL_CRLF: t.opt.eol = "\r\n"; break;
        case SC_EOL_CR:   t.opt.eol = "\r";   break;
        default:          t.opt.eol = "\n";   break;
    }
    return true;
}

static void replaceTarget(const Target &t, const std::string &result, bool setJsonLang) {
    sci(t.h, SCI_BEGINUNDOACTION);
    sci(t.h, SCI_SETTARGETSTART, (uintptr_t)t.start);
    sci(t.h, SCI_SETTARGETEND, (uintptr_t)t.end);
    sci(t.h, SCI_REPLACETARGET, (uintptr_t)result.size(), (intptr_t)result.data());
    sci(t.h, SCI_ENDUNDOACTION);
    sci(t.h, SCI_SETSEL, (uintptr_t)t.start, (intptr_t)(t.start + (intptr_t)result.size()));
    if (setJsonLang && t.wholeDoc) {
        // The macOS host routes language changes by buffer ID
        // (NPPM_SETCURRENTLANGTYPE is declared but not handled as of 1.1.4).
        intptr_t bufId = g_npp._sendMessage(g_npp._nppHandle, NPPM_GETCURRENTBUFFERID, 0, 0);
        if (bufId)
            g_npp._sendMessage(g_npp._nppHandle, NPPM_SETBUFFERLANGTYPE, (uintptr_t)bufId, L_JSON);
    }
}

// ---------------------------------------------------------------- commands
static void unescape(bool format) {
    Target t;
    if (!getTarget(t)) return;
    std::string json, err;
    if (!jsc::unescapeJsonString(t.text, t.opt, json, err)) {
        showError("Could not unescape the JSON string:\n\n" + err);
        return;
    }
    if (format) {
        std::string pretty, ferr;
        if (jsc::formatJson(json, true, t.opt, pretty, ferr)) {
            json.swap(pretty);
        } else {
            replaceTarget(t, json, false);
            showError("The string was unescaped, but the result is not valid JSON so it was not formatted:\n\n" + ferr);
            return;
        }
    }
    replaceTarget(t, json, format);
}

static void reformat(bool pretty) {
    Target t;
    if (!getTarget(t)) return;
    std::string out, err;
    if (!jsc::formatJson(t.text, pretty, t.opt, out, err)) {
        showError("Invalid JSON:\n\n" + err);
        return;
    }
    replaceTarget(t, out, true);
}

static void cmdUnescapeAndFormat(void) { unescape(true); }
static void cmdUnescapeOnly(void)      { unescape(false); }
static void cmdPrettyPrint(void)       { reformat(true); }
static void cmdMinify(void)            { reformat(false); }

static void cmdEscape(void) {
    Target t;
    if (!getTarget(t)) return;
    std::string src = t.text, minified, err;
    if (jsc::formatJson(src, false, t.opt, minified, err)) src.swap(minified);  // compact valid JSON first
    replaceTarget(t, jsc::escapeToJsonString(src), false);
}

static void cmdAbout(void) {
    NSAlert *alert = [NSAlert new];
    alert.alertStyle = NSAlertStyleInformational;
    alert.messageText = @(PLUGIN_NAME);
    alert.informativeText =
        @"JSON String Converter " JSC_VERSION " for Nextpad++ (macOS)\n\n"
        @"Converts an escaped JSON string such as\n"
        @"    \"{\\\"name\\\":\\\"John\\\",\\\"age\\\":30}\"\n"
        @"into formatted JSON.\n\n"
        @"Works on the current selection, or the whole document if nothing is "
        @"selected. Surrounding quotes are optional; double-escaped strings "
        @"are handled.\n\n"
        @"Assign a shortcut in Edit > Shortcut Mapper… (Plugin commands).\n\n"
        @"By Meysam Mahdavirad (original Notepad++ plugin); macOS port by the "
        @"Nextpad++ project.";
    [alert runModal];
}

// ---------------------------------------------------------------- exports
extern "C" {

NPP_EXPORT void setInfo(struct NppData data) { g_npp = data; }

NPP_EXPORT const char *getName(void) { return PLUGIN_NAME; }

NPP_EXPORT struct FuncItem *getFuncsArray(int *nbF) {
    *nbF = FUNC_COUNT;
    return g_funcs;
}

NPP_EXPORT void beNotified(struct SCNotification *) {}

NPP_EXPORT intptr_t messageProc(uint32_t, uintptr_t, intptr_t) { return 0; }

}
