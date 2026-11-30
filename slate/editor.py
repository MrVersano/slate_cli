"""Terminal drawing, key handling, and file navigation."""

import curses
import os
from pathlib import Path
import subprocess
import sys
import time
import unicodedata

from .document import Document
from .markdown import FENCE, segments


FORMATS = {
    'Bold': ('**', '**'),
    'Italic': ('*', '*'),
    'Inline code': ('`', '`'),
    'Strikethrough': ('~~', '~~'),
    'Bullet list': ('- ', ''),
    'Numbered list': ('1. ', ''),
    'Heading': ('# ', ''),
    'Block quote': ('> ', ''),
}

ESCAPES = {
    '[1;2D': 'select-left', '[1;2C': 'select-right',
    '[1;2A': 'select-up', '[1;2B': 'select-down',
    '[1;2H': 'select-home', '[1;2F': 'select-end',
    '[A': 'up', '[B': 'down', '[C': 'right', '[D': 'left',
    '[3~': 'delete', '[H': 'home', '[F': 'end',
}


def cell_width(character):
    if unicodedata.category(character) in {'Mn', 'Me', 'Cf'}:
        return 0
    return 2 if unicodedata.east_asian_width(character) in {'W', 'F'} else 1


def glyph(character, column):
    if character == '\t':
        return ' ' * (4 - column % 4)
    return character if character.isprintable() or cell_width(character) == 0 else '�'


def columns(text):
    column = 0
    for character in text:
        column += sum(map(cell_width, glyph(character, column)))
    return column


def fuzzy(query, label):
    positions = []
    index = 0
    for character in query.casefold():
        found = label.casefold().find(character, index)
        if found == -1:
            return None
        positions.append(found)
        index = found + 1
    return (0 if query.casefold() in label.casefold() else 1,
            positions[-1] - positions[0] if positions else 0, len(label), label.casefold())


class Editor:
    def __init__(self, screen, path, settings):
        self.screen = screen
        self.settings = settings
        self.root = path if path.is_dir() else path.parent
        self.document = None if path.is_dir() else Document(path)
        self.popup = None
        self.query = ''
        self.choice = 0
        self.files = []
        self.status = ''
        self.goal_column = None
        self.styles = {}
        self.clipboard = ''
        if self.document is None:
            self.open_popup('Open Markdown')
        self.install_keys()

    def install_keys(self):
        self.keymap = {
            curses.KEY_LEFT: 'left', curses.KEY_RIGHT: 'right',
            curses.KEY_UP: 'up', curses.KEY_DOWN: 'down',
            curses.KEY_HOME: 'home', curses.KEY_END: 'end',
            curses.KEY_PPAGE: 'page-up', curses.KEY_NPAGE: 'page-down',
            curses.KEY_DC: 'delete', curses.KEY_BACKSPACE: 'backspace',
            curses.KEY_ENTER: 'enter', curses.KEY_RESIZE: 'resize',
            '\t': 'tab', '\x7f': 'backspace', '\b': 'backspace', '\r': 'enter', '\n': 'enter',
            '\x0f': 'open', '\x10': 'palette', '\x11': 'quit',
            '\x01': 'select-all', '\x03': 'copy', '\x18': 'cut', '\x16': 'paste',
            '\x1a': 'undo', '\x19': 'redo',
        }
        for name, action in [('KEY_SLEFT', 'select-left'), ('KEY_SRIGHT', 'select-right'),
                             ('KEY_SR', 'select-up'), ('KEY_SF', 'select-down'),
                             ('KEY_SHOME', 'select-home'), ('KEY_SEND', 'select-end')]:
            if hasattr(curses, name):
                self.keymap[getattr(curses, name)] = action

    def run(self):
        curses.raw()
        curses.set_escdelay(35)
        self.screen.timeout(75)
        self.styles = {
            'heading': curses.A_BOLD, 'subheading': curses.A_BOLD,
            'marker': curses.A_DIM, 'strong': curses.A_BOLD,
            'emphasis': getattr(curses, 'A_ITALIC', curses.A_UNDERLINE),
            'strike': curses.A_DIM, 'link': curses.A_UNDERLINE,
            'quote': curses.A_DIM, 'code': curses.A_BOLD,
        }
        if curses.has_colors():
            curses.start_color()
            try:
                curses.use_default_colors()
                for number, (name, color) in enumerate(
                    [('heading', curses.COLOR_CYAN), ('subheading', curses.COLOR_BLUE),
                     ('marker', curses.COLOR_CYAN), ('code', curses.COLOR_YELLOW),
                     ('link', curses.COLOR_CYAN)], 1
                ):
                    curses.init_pair(number, color, -1)
                    self.styles[name] |= curses.color_pair(number)
            except curses.error:
                pass
        sys.stdout.write('\x1b[?2004h')
        sys.stdout.flush()
        try:
            while True:
                self.draw()
                key = self.read_key()
                if key == 'quit' and self.flush():
                    return
                if key != 'quit':
                    self.handle(key)
                if self.document and self.document.deadline is not None:
                    if time.monotonic() >= self.document.deadline:
                        self.flush(retry=True)
        finally:
            sys.stdout.write('\x1b[?2004l')
            sys.stdout.flush()

    def read_key(self):
        try:
            key = self.screen.get_wch()
        except curses.error:
            return None
        if key != '\x1b':
            return self.keymap.get(key, ('text', key) if isinstance(key, str) and key.isprintable() else None)
        self.screen.timeout(35)
        sequence = ''
        try:
            while len(sequence) < 16:
                item = self.screen.get_wch()
                if not isinstance(item, str):
                    curses.ungetch(item)
                    break
                sequence += item
                if item.isalpha() or item == '~':
                    break
        except curses.error:
            pass
        finally:
            self.screen.timeout(75)
        if sequence == '[200~':
            return ('paste-text', self.read_paste())
        return ESCAPES.get(sequence, {'o': 'open', 'p': 'palette', '': 'escape'}.get(sequence))

    def read_paste(self):
        parts = []
        ending = '\x1b[201~'
        tail = ''
        while True:
            try:
                item = self.screen.get_wch()
            except curses.error:
                break
            if isinstance(item, str):
                parts.append(item)
                tail = (tail + item)[-len(ending):]
                if tail == ending:
                    del parts[-len(ending):]
                    break
        return ''.join(parts)

    def flush(self, retry=False):
        if not self.document:
            return True
        try:
            self.document.save()
        except OSError as error:
            self.status = str(error)
            if retry:
                self.document.deadline = time.monotonic() + 3
            return False
        self.status = ''
        return True

    def open_popup(self, name):
        self.popup = name
        self.query = ''
        self.choice = 0
        if name == 'Open Markdown':
            self.files = []
            for directory, folders, files in os.walk(self.root):
                folders[:] = [folder for folder in folders if not folder.startswith('.')]
                for file in files:
                    path = Path(directory) / file
                    if not file.startswith('.') and path.suffix.lower() in {'.md', '.markdown', '.mdown'}:
                        self.files.append(str(path.relative_to(self.root)))

    def results(self):
        labels = self.files if self.popup == 'Open Markdown' else FORMATS
        matches = [(rank, label) for label in labels if (rank := fuzzy(self.query, label)) is not None]
        return [label for _, label in sorted(matches)]

    def handle(self, key):
        if key is None or key == 'resize':
            return
        if key in ('open', 'palette'):
            if key == 'open' or self.document:
                self.open_popup('Open Markdown' if key == 'open' else 'Format Markdown')
            return
        if self.popup:
            self.handle_popup(key)
            return
        if self.document:
            self.edit(key)

    def handle_popup(self, key):
        if key == 'escape':
            if self.document:
                self.popup = None
            return
        if isinstance(key, tuple):
            self.query += key[1].split('\n')[0]
            self.choice = 0
        elif key == 'backspace':
            self.query = self.query[:-1]
            self.choice = 0
        elif key in ('up', 'down', 'enter'):
            results = self.results()
            if not results:
                return
            if key in ('up', 'down'):
                self.choice = min(len(results) - 1, max(0, self.choice + (1 if key == 'down' else -1)))
                return
            item = results[self.choice]
            if self.popup == 'Open Markdown':
                if not self.flush():
                    return
                try:
                    self.document = Document(self.root / item)
                    self.goal_column = None
                except (OSError, UnicodeError) as error:
                    self.status = str(error)
                    return
            else:
                self.format(item)
            self.popup = None

    def format(self, item):
        doc = self.document
        first, last = doc.selection
        before, after = FORMATS[item]
        if after:
            doc.replace(before + doc.text[first:last] + after)
            if first == last:
                doc.move(first + len(before))
            return
        start = doc.text.rfind('\n', 0, first) + 1
        end = doc.text.find('\n', max(first, last - 1))
        if end < 0:
            end = len(doc.text)
        lines = doc.text[start:end].split('\n')
        formatted = [f'{index}. {line}' if item == 'Numbered list' else before + line
                     for index, line in enumerate(lines, 1)]
        doc.replace('\n'.join(formatted), (start, end))
        if first == last:
            doc.move(first + len(before))

    def edit(self, key):
        doc = self.document
        first, last = doc.selection
        if isinstance(key, tuple):
            self.goal_column = None
            doc.replace(self.clean_paste(key[1]))
            return
        select = key.startswith('select-')
        action = key.removeprefix('select-')
        if action not in ('up', 'down', 'page-up', 'page-down'):
            self.goal_column = None
        if key == 'select-all':
            doc.move(0)
            doc.move(len(doc.text), True)
        elif action in ('left', 'right'):
            step = -1 if action == 'left' else 1
            target = doc.cursor + step if select or first == last else (first if step < 0 else last)
            doc.move(target, select)
        elif action in ('home', 'end', 'up', 'down', 'page-up', 'page-down'):
            self.navigate(action, select)
        elif key == 'enter':
            doc.replace('\n')
        elif key == 'tab':
            doc.replace('\t')
        elif key in ('backspace', 'delete'):
            if first == last:
                first = max(0, first - 1) if key == 'backspace' else first
                last = min(len(doc.text), last + 1) if key == 'delete' else last
            doc.replace('', (first, last))
        elif key in ('undo', 'redo'):
            doc.history(key == 'redo')
        elif key in ('copy', 'cut') and first != last:
            self.clipboard = doc.text[first:last]
            self.clipboard_command('pbcopy', self.clipboard)
            if key == 'cut':
                doc.replace('')
        elif key == 'paste':
            pasted = self.clipboard_command('pbpaste')
            value = self.clean_paste(pasted if pasted is not None else self.clipboard)
            if value:
                doc.replace(value)

    @staticmethod
    def clean_paste(value):
        return ''.join(char for char in value.replace('\r\n', '\n').replace('\r', '\n')
                       if char.isprintable() or char in '\n\t' or unicodedata.category(char) == 'Cf')

    def clipboard_command(self, name, value=None):
        try:
            result = subprocess.run([name], input=value, text=True, capture_output=True, timeout=2, check=True)
            return result.stdout
        except (OSError, subprocess.SubprocessError):
            self.status = 'System clipboard unavailable'
            return None

    def navigate(self, action, select):
        doc = self.document
        row = doc.text.count('\n', 0, doc.cursor)
        lines = doc.text.split('\n')
        start = doc.text.rfind('\n', 0, doc.cursor) + 1
        if action in ('home', 'end'):
            doc.move(start if action == 'home' else start + len(lines[row]), select)
            return
        if self.goal_column is None:
            self.goal_column = columns(doc.text[start:doc.cursor])
        distance = max(1, self.screen.getmaxyx()[0] - 5) if action.startswith('page') else 1
        target = row + (-distance if action.endswith('up') else distance)
        if target < 0 or target >= len(lines):
            doc.move(0 if target < 0 else len(doc.text), select)
            return
        offset = 0
        column = 0
        for char in lines[target]:
            width = sum(map(cell_width, glyph(char, column)))
            if column + width > self.goal_column:
                break
            column += width
            offset += 1
        doc.move(sum(len(line) + 1 for line in lines[:target]) + offset, select)

    def put(self, row, column, value, limit, style=0):
        height, width = self.screen.getmaxyx()
        if not 0 <= row < height or not 0 <= column < width:
            return
        available = min(limit, width - column - (row == height - 1))
        end = 0
        for char in value:
            available -= cell_width(char)
            if available < 0:
                break
            end += 1
        if end:
            try:
                self.screen.addstr(row, column, value[:end], style)
            except curses.error:
                pass

    def draw(self):
        self.screen.erase()
        height, width = self.screen.getmaxyx()
        margin = min(self.settings['minimum_margin'], max(0, (width - 12) // 2))
        body = max(1, min(self.settings['text_width'], width - 2 * margin))
        left = (width - body) // 2
        doc = self.document
        cursor = None
        if doc:
            title = str(doc.path.relative_to(self.root)) if doc.path.is_relative_to(self.root) else doc.path.name
            if doc.deadline is not None:
                title += '  •'
            self.put(0, left, title, body, curses.A_BOLD)
            cursor = self.draw_document(left, body, max(1, height - 4))
        footer = self.status or ('Ctrl+O Open   Ctrl+P Format   Ctrl+Q Quit')
        self.put(height - 1, left, footer, body, curses.A_DIM)
        if self.popup:
            cursor = self.draw_popup(height, width)
        try:
            curses.curs_set(1 if cursor else 0)
            if cursor:
                self.screen.move(*cursor)
        except curses.error:
            pass
        self.screen.refresh()

    def draw_document(self, left, width, height):
        doc = self.document
        lines = doc.text.split('\n')
        active = doc.text.count('\n', 0, doc.cursor)
        doc.top = max(0, min(doc.top, active), active - height + 1)
        start = doc.text.rfind('\n', 0, doc.cursor) + 1
        cursor_column = columns(doc.text[start:doc.cursor])
        doc.left = max(0, min(doc.left, cursor_column), cursor_column - width + 1)
        selection = doc.selection
        fence = None
        offset = 0
        for index, line in enumerate(lines[:doc.top + height]):
            marker = FENCE.match(line)
            was_code = fence is not None
            fence_line = False
            if marker:
                value, trailing = marker.groups()
                if fence is None and (value[0] != '`' or '`' not in trailing):
                    fence = value
                    fence_line = True
                elif fence and value[0] == fence[0] and len(value) >= len(fence) and not trailing.strip():
                    fence = None
                    fence_line = True
            if index >= doc.top:
                selected = selection[0] < offset + len(line) + 1 and selection[1] > offset
                source = index == active or selected
                parts = [] if fence_line and not source else segments(line, source, was_code)
                self.draw_line(index - doc.top + 2, left, width, doc.left if index == active else 0,
                               parts, offset, selection if source else (0, 0))
                if selection[0] <= offset + len(line) < selection[1] and index < len(lines) - 1:
                    column = columns(line) - (doc.left if index == active else 0)
                    if 0 <= column < width:
                        self.put(index - doc.top + 2, left + column, ' ', 1, curses.A_REVERSE)
            offset += len(line) + 1
        return active - doc.top + 2, left + cursor_column - doc.left

    def draw_line(self, row, left, width, scroll, parts, offset, selection):
        column = 0
        for value, name in parts:
            style = self.styles.get(name, 0)
            for char in value:
                display = glyph(char, column)
                size = sum(map(cell_width, display))
                current = column - scroll
                if current >= width:
                    return
                if current >= 0 and current + size <= width:
                    highlight = curses.A_REVERSE if selection[0] <= offset < selection[1] else 0
                    self.put(row, left + current, display, width - current, style | highlight)
                column += size
                offset += 1

    def draw_popup(self, height, width):
        if height < 5 or width < 10:
            return None
        box = min(62, width - 2)
        left = (width - box) // 2
        top = max(0, (height - 14) // 3)
        count = min(9, height - top - 4)
        for row in range(top, top + count + 4):
            self.put(row, left, ' ' * box, box, curses.A_REVERSE if row == top else 0)
        self.put(top, left + 2, self.popup, box - 4, curses.A_REVERSE | curses.A_BOLD)
        query = self.query
        while columns(query) > box - 7:
            query = query[1:]
        self.put(top + 1, left + 2, '› ' + query, box - 4)
        results = self.results()
        start = max(0, self.choice - count + 1)
        if not results:
            self.put(top + 3, left + 2, self.status or 'No matching files or commands', box - 4, curses.A_DIM)
        else:
            for index, result in enumerate(results[start:start + count], start):
                style = curses.A_REVERSE if index == self.choice else 0
                self.put(top + 3 + index - start, left + 2, result, box - 4, style)
            if self.status and top + 3 + count < height:
                self.put(top + 3 + count, left + 2, self.status, box - 4, curses.A_DIM)
        return top + 1, left + 4 + columns(query)
