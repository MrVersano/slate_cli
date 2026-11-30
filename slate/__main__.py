"""Slate command-line entry point."""

import argparse
import curses
import json
from pathlib import Path
import sys

from .editor import Editor


def main():
    parser = argparse.ArgumentParser(description='Edit Markdown in your terminal.')
    parser.add_argument('path', nargs='?', default='.', help='Markdown file or folder')
    args = parser.parse_args()
    path = Path(args.path).expanduser().resolve()
    try:
        if not sys.stdin.isatty() or not sys.stdout.isatty():
            raise ValueError('Slate needs an interactive terminal')
        config = Path.home() / '.slate.json'
        defaults = {'text_width': 76, 'minimum_margin': 4}
        try:
            with config.open('x', encoding='utf-8') as stream:
                json.dump(defaults, stream, indent=2)
                stream.write('\n')
        except FileExistsError:
            pass
        settings = json.loads(config.read_text(encoding='utf-8'))
        if not isinstance(settings, dict):
            raise ValueError('~/.slate.json must contain a JSON object')
        for key, minimum, maximum in [('text_width', 20, 240), ('minimum_margin', 0, 24)]:
            settings.setdefault(key, defaults[key])
            if type(settings[key]) is not int or not minimum <= settings[key] <= maximum:
                raise ValueError(f'{key} must be an integer from {minimum} to {maximum}')
        curses.wrapper(lambda screen: Editor(screen, path, settings).run())
    except (OSError, ValueError, curses.error) as error:
        parser.exit(1, f'slate: {error}\n')


if __name__ == '__main__':
    main()
