#define _XOPEN_SOURCE_EXTENDED 1
#include <curses.h>
#include <locale.h>
#include <stdlib.h>
#include <term.h>
#include <wchar.h>

static inline int slate_width(wchar_t value) { return wcwidth(value); }
static inline int slate_rows(void) { return getmaxy(stdscr); }
static inline int slate_cols(void) { return getmaxx(stdscr); }
static inline int slate_color(int index) { return COLOR_PAIR(index); }
static inline int slate_bold(void) { return A_BOLD; }
static inline int slate_dim(void) { return A_DIM; }
static inline int slate_reverse(void) { return A_REVERSE; }
static inline int slate_underline(void) { return A_UNDERLINE; }

static inline WINDOW *slate_start(void) {
    setlocale(LC_CTYPE, "");
    if (MB_CUR_MAX == 1) setlocale(LC_CTYPE, "en_US.UTF-8");
    int status;
    if (!getenv("TERM") || setupterm(NULL, 1, &status) != OK) return NULL;
    return initscr();
}

static inline int slate_read(wint_t *value) { return wget_wch(stdscr, value); }
