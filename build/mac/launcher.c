/* Purrsay launcher for macOS (Purrsay.app/Contents/MacOS/Purrsay).
   Starts Purrsay's local helper (Node.js, 127.0.0.1 only) in the background if it isn't running, then opens the
   Purrsay window: Chrome, Edge, Brave, Chromium or Vivaldi in app mode with its own small profile, or the normal
   browser (Safari). "--stop" asks a running helper to quit; "--server-only" starts the helper without a window. */
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <fts.h>
#include <libgen.h>
#include <limits.h>
#include <mach-o/dyld.h>
#include <netinet/in.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <sys/xattr.h>
#include <unistd.h>

#define PORT 4230
#define URL "http://127.0.0.1:4230/"

static char res[PATH_MAX], data[PATH_MAX];

static int http(const char *method, const char *path) {
  int s = socket(AF_INET, SOCK_STREAM, 0);
  if (s < 0) return -1;
  struct sockaddr_in a;
  memset(&a, 0, sizeof a);
  a.sin_family = AF_INET; a.sin_port = htons(PORT); a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  struct timeval tv = {3, 0};
  setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);
  if (connect(s, (struct sockaddr *)&a, sizeof a) != 0) { close(s); return -1; }
  char req[512];
  int n = snprintf(req, sizeof req,
    "%s %s HTTP/1.1\r\nHost: 127.0.0.1:%d\r\nOrigin: http://127.0.0.1:%d\r\nContent-Type: application/json\r\n"
    "Content-Length: 2\r\nConnection: close\r\n\r\n{}", method, path, PORT, PORT);
  if (write(s, req, n) != n) { close(s); return -1; }
  char buf[256];
  ssize_t got = read(s, buf, sizeof buf - 1);
  close(s);
  if (got < 12) return -1;
  buf[got] = 0;
  return atoi(buf + 9);
}

static int exists(const char *f) { struct stat st; return lstat(f, &st) == 0; }

/* start a program in the background, detached; output to the log file (or /dev/null); optionally wait */
static pid_t start(char *const argv[], const char *log, int wait) {
  pid_t pid = fork();
  if (pid < 0) return -1;
  if (pid == 0) {
    setsid();
    int fd = open(log ? log : "/dev/null", O_WRONLY | O_CREAT | O_TRUNC, 0600);
    int nul = open("/dev/null", O_RDONLY);
    if (nul >= 0) dup2(nul, 0);
    if (fd >= 0) { dup2(fd, 1); dup2(fd, 2); }
    execv(argv[0], argv);
    _exit(127);
  }
  if (wait) { int st; waitpid(pid, &st, 0); }
  return pid;
}

/* files copied from a downloaded disk image carry a "quarantine" mark; once you've allowed Purrsay to open, clear it
   from Purrsay's own helper programs so macOS doesn't stop them one by one */
static void unquarantine(const char *dir) {
  char *paths[] = {(char *)dir, NULL};
  FTS *f = fts_open(paths, FTS_PHYSICAL | FTS_NOCHDIR, NULL);
  if (!f) return;
  FTSENT *e;
  while ((e = fts_read(f))) removexattr(e->fts_path, "com.apple.quarantine", XATTR_NOFOLLOW);
  fts_close(f);
}

int main(int argc, char **argv) {
  char exe[PATH_MAX], real[PATH_MAX];
  uint32_t size = sizeof exe;
  if (_NSGetExecutablePath(exe, &size) != 0 || !realpath(exe, real)) return 1;
  /* .../Purrsay.app/Contents/MacOS/Purrsay -> .../Purrsay.app/Contents/Resources */
  char tmp[PATH_MAX]; strncpy(tmp, real, sizeof tmp - 1); tmp[sizeof tmp - 1] = 0;
  char *contents = dirname(dirname(tmp));
  snprintf(res, sizeof res, "%s/Resources", contents);
  const char *home = getenv("HOME");
  if (!home) return 1;
  snprintf(data, sizeof data, "%s/Library/Application Support/Purrsay", home);
  char lib[PATH_MAX]; snprintf(lib, sizeof lib, "%s/Library/Application Support", home);
  mkdir(lib, 0755); mkdir(data, 0700);
  signal(SIGCHLD, SIG_DFL);

  int stop = 0, server_only = 0;
  for (int i = 1; i < argc; i++) { if (!strcmp(argv[i], "--stop")) stop = 1; if (!strcmp(argv[i], "--server-only")) server_only = 1; }
  if (stop) {
    if (http("POST", "/api/quit") == 200) for (int i = 0; i < 60 && http("GET", "/api/ping") > 0; i++) usleep(100000);
    return 0;
  }

  char node[PATH_MAX], server[PATH_MAX], logf[PATH_MAX];
  snprintf(node, sizeof node, "%s/runtime/node/bin/node", res);
  snprintf(server, sizeof server, "%s/app/server.mjs", res);
  snprintf(logf, sizeof logf, "%s/server.log", data);
  if (http("GET", "/api/ping") != 200) {
    unquarantine(res);
    char *args[] = {node, server, NULL};
    if (start(args, logf, 0) < 0) return 1;
    int up = 0;
    for (int i = 0; i < 100 && !up; i++) { usleep(150000); up = http("GET", "/api/ping") == 200; }
    if (!up) {
      char cmd[PATH_MAX * 2];
      snprintf(cmd, sizeof cmd, "/usr/bin/osascript -e 'display alert \"Purrsay\" message \"Purrsay'\"'\"'s helper did not start. Details are in ~/Library/Application Support/Purrsay/server.log\"'");
      if (system(cmd) == -1) fprintf(stderr, "Purrsay's helper did not start (%s)\n", logf);
      return 1;
    }
  }
  if (server_only) return 0;

  /* the window: a Chromium-based browser in app mode with Purrsay's own profile */
  const char *apps[][2] = {
    {"Google Chrome.app", "Google Chrome"}, {"Microsoft Edge.app", "Microsoft Edge"}, {"Brave Browser.app", "Brave Browser"},
    {"Chromium.app", "Chromium"}, {"Vivaldi.app", "Vivaldi"}};
  char browser[PATH_MAX] = "";
  for (int i = 0; i < 5 && !browser[0]; i++) {
    const char *bases[2] = {"/Applications", NULL};
    char userapps[PATH_MAX]; snprintf(userapps, sizeof userapps, "%s/Applications", home); bases[1] = userapps;
    for (int b = 0; b < 2 && !browser[0]; b++) {
      char p[PATH_MAX]; snprintf(p, sizeof p, "%s/%s/Contents/MacOS/%s", bases[b], apps[i][0], apps[i][1]);
      if (access(p, X_OK) == 0) strncpy(browser, p, sizeof browser - 1);
    }
  }
  if (!browser[0]) { char *args[] = {"/usr/bin/open", URL, NULL}; start(args, NULL, 1); return 0; }

  char profile[PATH_MAX], lockf[PATH_MAX];
  snprintf(profile, sizeof profile, "%s/window", data);
  snprintf(lockf, sizeof lockf, "%s/SingletonLock", profile);
  if (!exists(lockf)) {   /* set the profile up only while its window is closed */
    char prep[PATH_MAX]; snprintf(prep, sizeof prep, "%s/app/prep-window.mjs", res);
    char *args[] = {node, prep, profile, URL, NULL};
    start(args, NULL, 1);
  }
  char dirarg[PATH_MAX + 32]; snprintf(dirarg, sizeof dirarg, "--user-data-dir=%s", profile);
  char *args[] = {browser, dirarg, "--no-first-run", "--no-default-browser-check", "--app=" URL, "--window-size=1000,780", NULL};
  start(args, NULL, 0);
  return 0;
}
