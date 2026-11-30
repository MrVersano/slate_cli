"""Text editing and durable Markdown file writes."""

import os
from pathlib import Path
import stat
import tempfile
import time


class Document:
    def __init__(self, path):
        self.path = Path(path).resolve()
        self.saved = self.path.read_bytes() if self.path.exists() else None
        self.newline = '\r\n' if self.saved and b'\r\n' in self.saved else '\n'
        self.text = (self.saved or b'').decode('utf-8').replace('\r\n', '\n')
        self.cursor = 0
        self.anchor = None
        self.undo = []
        self.redo = []
        self.deadline = None
        self.top = 0
        self.left = 0

    @property
    def selection(self):
        return tuple(sorted((self.cursor, self.anchor if self.anchor is not None else self.cursor)))

    def move(self, position, select=False):
        if select and self.anchor is None:
            self.anchor = self.cursor
        if not select:
            self.anchor = None
        self.cursor = max(0, min(position, len(self.text)))

    def snapshot(self):
        return self.text, self.cursor, self.anchor

    def replace(self, value, span=None):
        start, end = self.selection if span is None else span
        if self.text[start:end] == value:
            return
        self.undo.append(self.snapshot())
        del self.undo[:-200]
        self.redo.clear()
        self.text = self.text[:start] + value + self.text[end:]
        self.move(start + len(value))
        self.deadline = time.monotonic() + 0.45

    def history(self, reverse=False):
        source, destination = (self.redo, self.undo) if reverse else (self.undo, self.redo)
        if source:
            destination.append(self.snapshot())
            self.text, self.cursor, self.anchor = source.pop()
            self.deadline = time.monotonic() + 0.45

    def save(self):
        if self.deadline is None:
            return
        data = self.text.replace('\n', self.newline).encode('utf-8')
        if data != self.saved:
            current = self.path.read_bytes() if self.path.exists() else None
            if current != self.saved:
                raise OSError(f'{self.path.name} changed on disk')
            mode = stat.S_IMODE(self.path.stat().st_mode) if current is not None else None
            with tempfile.NamedTemporaryFile(dir=self.path.parent, prefix='.slate-', delete=False) as stream:
                temporary = Path(stream.name)
                try:
                    if mode is not None:
                        os.fchmod(stream.fileno(), mode)
                    stream.write(data)
                    stream.flush()
                    os.fsync(stream.fileno())
                    stream.close()
                    os.replace(temporary, self.path)
                finally:
                    temporary.unlink(missing_ok=True)
            self.saved = data
        self.deadline = None
