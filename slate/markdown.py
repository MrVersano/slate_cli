"""Line-oriented Markdown presentation for terminal cells."""

import re

PREFIX = re.compile(r'^( {0,3})(#{1,6} +|> ?|[-*+] +|\d+[.)] +)')
INLINE = re.compile(r'(`+)(.+?)\1|(?<!\w)(\*\*|__|\*|_|~~)(?=\S)(.+?)(?<=\S)\3|\[([^\]]+)\]\(([^)]+)\)')
FENCE = re.compile(r'^ {0,3}(`{3,}|~{3,})(.*)$')


def segments(line, source=False, code=False):
    if code or FENCE.match(line):
        yield line, 'code'
        return
    prefix = PREFIX.match(line)
    base = 'text'
    start = 0
    if prefix:
        indent, marker = prefix.groups()
        start = prefix.end()
        yield indent, base
        if marker.startswith('#'):
            base = 'heading' if len(marker.strip()) <= 2 else 'subheading'
            if source:
                yield marker, 'marker'
        elif marker.startswith('>'):
            yield marker if source else '│ ', 'marker'
            base = 'quote'
        else:
            yield marker if source or marker[0].isdigit() else '• ', 'marker'
    for match in INLINE.finditer(line, start):
        yield line[start:match.start()], base
        if match[1] or match[3]:
            marker, value = (match[1], match[2]) if match[1] else (match[3], match[4])
            style = 'code' if match[1] else {'**': 'strong', '__': 'strong', '~~': 'strike'}.get(marker, 'emphasis')
            if source:
                yield marker, 'marker'
            yield value, style
            if source:
                yield marker, 'marker'
        elif source:
            yield match[0], 'link'
        else:
            yield match[5], 'link'
        start = match.end()
    yield line[start:], base
