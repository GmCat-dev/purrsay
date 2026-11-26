/* Purrsay launcher for Windows (Purrsay.exe).
   Starts Purrsay's local helper (Node.js, 127.0.0.1 only, no console window) if it isn't running, then opens the
   Purrsay window: Microsoft Edge in app mode with its own small profile (or Chrome / Brave, or the normal browser).
   "Purrsay.exe --stop" asks a running helper to quit (used by the installer before updating or removing Purrsay). */
#define WIN32_LEAN_AND_MEAN
#ifndef UNICODE
#define UNICODE
#endif
#ifndef _UNICODE
#define _UNICODE
#endif
#include <winsock2.h>
#include <windows.h>
#include <shellapi.h>
#include <stdio.h>
#include <stdlib.h>
#include <wchar.h>

#define PORT 4230
#define URL L"http://127.0.0.1:4230/"

static WCHAR here[MAX_PATH], data[MAX_PATH];

/* tiny HTTP request to the helper; returns the status code, or -1 if nothing answers */
static int http(const char *method, const char *path) {
  SOCKET s = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  if (s == INVALID_SOCKET) return -1;
  struct sockaddr_in a;
  memset(&a, 0, sizeof a);
  a.sin_family = AF_INET; a.sin_port = htons(PORT); a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  DWORD tmo = 3000;
  setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, (const char *)&tmo, sizeof tmo);
  if (connect(s, (struct sockaddr *)&a, sizeof a) != 0) { closesocket(s); return -1; }
  char req[512];
  int n = _snprintf(req, sizeof req,
    "%s %s HTTP/1.1\r\nHost: 127.0.0.1:%d\r\nOrigin: http://127.0.0.1:%d\r\nContent-Type: application/json\r\n"
    "Content-Length: 2\r\nConnection: close\r\n\r\n{}", method, path, PORT, PORT);
  send(s, req, n, 0);
  char buf[256];
  int got = recv(s, buf, sizeof buf - 1, 0);
  closesocket(s);
  if (got < 12) return -1;
  buf[got] = 0;
  return atoi(buf + 9);
}

static int exists(const WCHAR *f) { return GetFileAttributesW(f) != INVALID_FILE_ATTRIBUTES; }

/* run a program without a window; optionally wait for it; output goes to the log handle (or nowhere) */
static BOOL start(const WCHAR *exe, WCHAR *cmdline, HANDLE log, BOOL wait) {
  STARTUPINFOW si; PROCESS_INFORMATION pi;
  memset(&si, 0, sizeof si); si.cb = sizeof si;
  if (log) { si.dwFlags = STARTF_USESTDHANDLES; si.hStdOutput = log; si.hStdError = log; si.hStdInput = NULL; }
  if (!CreateProcessW(exe, cmdline, NULL, NULL, log ? TRUE : FALSE, CREATE_NO_WINDOW | CREATE_NEW_PROCESS_GROUP,
                      NULL, here, &si, &pi)) return FALSE;
  if (wait) WaitForSingleObject(pi.hProcess, 15000);
  CloseHandle(pi.hThread); CloseHandle(pi.hProcess);
  return TRUE;
}

static void env_path(WCHAR *out, const WCHAR *var, const WCHAR *rest) {
  WCHAR base[MAX_PATH];
  out[0] = 0;
  if (GetEnvironmentVariableW(var, base, MAX_PATH)) _snwprintf(out, MAX_PATH, L"%s\\%s", base, rest);
}

int WINAPI wWinMain(HINSTANCE hInst, HINSTANCE hPrev, LPWSTR cmd, int show) {
  (void)hInst; (void)hPrev; (void)show;
  WSADATA w;
  WSAStartup(MAKEWORD(2, 2), &w);
  GetModuleFileNameW(NULL, here, MAX_PATH);
  *wcsrchr(here, L'\\') = 0;
  WCHAR la[MAX_PATH];
  if (!GetEnvironmentVariableW(L"LOCALAPPDATA", la, MAX_PATH)) wcscpy(la, here);
  _snwprintf(data, MAX_PATH, L"%s\\Purrsay", la);
  CreateDirectoryW(data, NULL);

  if (cmd && wcsstr(cmd, L"--stop")) {
    if (http("POST", "/api/quit") == 200)
      for (int i = 0; i < 60 && http("GET", "/api/ping") > 0; i++) Sleep(100);
    Sleep(300);   /* let the helper's own helpers (listening, tidy-up) close too */
    return 0;
  }

  if (http("GET", "/api/ping") != 200) {
    WCHAR node[MAX_PATH], line[2048], logf[MAX_PATH];
    _snwprintf(node, MAX_PATH, L"%s\\runtime\\node\\node.exe", here);
    _snwprintf(line, 2048, L"\"%s\" \"%s\\app\\server.mjs\"", node, here);
    _snwprintf(logf, MAX_PATH, L"%s\\server.log", data);
    SECURITY_ATTRIBUTES sa = {sizeof sa, NULL, TRUE};
    HANDLE log = CreateFileW(logf, GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE, &sa, CREATE_ALWAYS,
                             FILE_ATTRIBUTE_NORMAL, NULL);
    if (!start(node, line, log == INVALID_HANDLE_VALUE ? NULL : log, FALSE)) {
      MessageBoxW(NULL, L"Purrsay could not start its helper. Please reinstall Purrsay from purrsay.gmcat.io.", L"Purrsay", MB_ICONERROR);
      return 1;
    }
    if (log != INVALID_HANDLE_VALUE) CloseHandle(log);
    int up = 0;
    for (int i = 0; i < 100 && !up; i++) { Sleep(150); up = http("GET", "/api/ping") == 200; }
    if (!up) {
      WCHAR msg[1024];
      _snwprintf(msg, 1024, L"Purrsay's helper did not start.\n\nDetails are in:\n%s", logf);
      MessageBoxW(NULL, msg, L"Purrsay", MB_ICONERROR);
      return 1;
    }
  }
  if (cmd && wcsstr(cmd, L"--server-only")) return 0;

  /* the window: Edge (always on Windows 10/11), else Chrome or Brave, in app mode with Purrsay's own profile */
  WCHAR cand[9][MAX_PATH], *browser = NULL;
  env_path(cand[0], L"ProgramFiles(x86)", L"Microsoft\\Edge\\Application\\msedge.exe");
  env_path(cand[1], L"ProgramFiles", L"Microsoft\\Edge\\Application\\msedge.exe");
  env_path(cand[2], L"LOCALAPPDATA", L"Microsoft\\Edge\\Application\\msedge.exe");
  env_path(cand[3], L"ProgramFiles", L"Google\\Chrome\\Application\\chrome.exe");
  env_path(cand[4], L"ProgramFiles(x86)", L"Google\\Chrome\\Application\\chrome.exe");
  env_path(cand[5], L"LOCALAPPDATA", L"Google\\Chrome\\Application\\chrome.exe");
  env_path(cand[6], L"ProgramFiles", L"BraveSoftware\\Brave-Browser\\Application\\brave.exe");
  env_path(cand[7], L"ProgramFiles(x86)", L"BraveSoftware\\Brave-Browser\\Application\\brave.exe");
  env_path(cand[8], L"LOCALAPPDATA", L"BraveSoftware\\Brave-Browser\\Application\\brave.exe");
  for (int i = 0; i < 9 && !browser; i++) if (cand[i][0] && exists(cand[i])) browser = cand[i];
  if (!browser) { ShellExecuteW(NULL, L"open", URL, NULL, NULL, SW_SHOWNORMAL); return 0; }

  WCHAR profile[MAX_PATH], lockf[MAX_PATH], line[4096];
  _snwprintf(profile, MAX_PATH, L"%s\\window", data);
  _snwprintf(lockf, MAX_PATH, L"%s\\lockfile", profile);
  /* the browser keeps "lockfile" open while the window is open: only set the profile up when it's closed */
  if (!exists(lockf) || DeleteFileW(lockf)) {
    WCHAR node[MAX_PATH];
    _snwprintf(node, MAX_PATH, L"%s\\runtime\\node\\node.exe", here);
    _snwprintf(line, 4096, L"\"%s\" \"%s\\app\\prep-window.mjs\" \"%s\" \"" URL L"\"", node, here, profile);
    start(node, line, NULL, TRUE);
  }
  _snwprintf(line, 4096, L"\"%s\" --user-data-dir=\"%s\" --no-first-run --no-default-browser-check "
             L"--app=" URL L" --window-size=1000,780", browser, profile);
  STARTUPINFOW si; PROCESS_INFORMATION pi;
  memset(&si, 0, sizeof si); si.cb = sizeof si;
  if (CreateProcessW(browser, line, NULL, NULL, FALSE, 0, NULL, NULL, &si, &pi)) {
    CloseHandle(pi.hThread); CloseHandle(pi.hProcess);
  } else {
    ShellExecuteW(NULL, L"open", URL, NULL, NULL, SW_SHOWNORMAL);
  }
  return 0;
}
