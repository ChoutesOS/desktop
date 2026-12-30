#!/usr/bin/env python3
"""Gives the user-facing text of the desktop the ChoutesOS name.

It changes only text that people read: the strings passed to the translation calls in C++, QML
and JavaScript, the text of .ui, .kcfg and .rc files, names and descriptions in .desktop,
.notifyrc and plugin .json files, and the matching entries of every translation (.po) file, so
translated text keeps working. Identifiers, file names, D-Bus names, plugin ids and links are
left alone.

Run it from the top of the repository after importing a new upstream version:

    scripts/rebrand.py            change the files
    scripts/rebrand.py --check    only list what would change, exit 1 if anything would
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
FOLDERS = [line.split()[0] for line in (ROOT / "scripts" / "components").read_text().splitlines()
           if line.strip() and not line.startswith("#")]

# Names of other projects and services that stay as they are, because they name something real.
KEEP = r"(?! (?:Connect|Frameworks|Store|e\.V\.|Gear|Developer|Community|Partition Manager|Itinerary)\b)"
# A brand word only counts on its own: not inside an id, a path, a link or a longer word.
EDGE_L = r"(?<![\w./@:\\-])"
EDGE_R = r"(?![\w/@-]|\.\w)"
RULES = [
    (re.compile(EDGE_L + r"KDE Plasma" + EDGE_R), "ChoutesOS"),
    (re.compile(EDGE_L + r"Plasma" + EDGE_R), "ChoutesOS"),
    (re.compile(EDGE_L + r"KWin" + EDGE_R), "ChoutesOS"),
    (re.compile(EDGE_L + r"Breeze" + EDGE_R), "ChoutesOS Classic"),
    (re.compile(EDGE_L + r"KDE" + KEEP + EDGE_R), "ChoutesOS"),
]
# "KDE Plasma" in other word orders, such as "Plasma de KDE" or "Plasma von KDE".
DOUBLE = re.compile(r"ChoutesOS(?: \w{1,3})? ChoutesOS\b")


# Credits keep the names of the people and projects who wrote the code.
PROTECTED = re.compile(r"\(c\)|©|[Cc]opyright|[Dd]evelopers|[Dd]evelopment [Tt]eam|[Aa]uthors|[Cc]ontributors|VDG")


def brand(text):
    if PROTECTED.search(text):
        return text
    for pattern, new in RULES:
        text = pattern.sub(new, text)
    return DOUBLE.sub("ChoutesOS", text)


# --- source code -------------------------------------------------------------------------------

LIT = r'"(?:[^"\\\n]|\\.)*"'
# Adjacent C++ string literals, which the compiler joins into one.
LITS = re.compile(r"%s(?:\s*%s)*" % (LIT, LIT))
CALL = re.compile(r"\b(?:k?l?x?i18n)(d?)(c?)p?\s*\(")


def join_literals(chunk):
    parts = re.findall(LIT, chunk)
    return '"' + "".join(p[1:-1] for p in parts) + '"'


def brand_pieces(chunk):
    """Brands a run of adjacent literals as one string, keeping the original line breaks when
    branding each literal on its own gives the same text."""
    joined = join_literals(chunk)
    want = brand(joined)
    if want == joined:
        return chunk
    each = re.sub(LIT, lambda m: brand(m.group(0)) if not PROTECTED.search(joined) else m.group(0), chunk)
    return each if join_literals(each) == want else want


def brand_call_args(src, start):
    """Brands the string-literal arguments of the call whose '(' ends at start. Skips the
    context argument of the context variants. Returns (new_text, end_index)."""
    m = CALL.match(src, start)
    skip = len(m.group(1)) + len(m.group(2))  # translation domain and context come first
    pos = m.end()
    out = [src[start:pos]]
    depth, argno = 1, 0
    while pos < len(src) and depth:
        ch = src[pos]
        if ch == '"':
            lm = LITS.match(src, pos)
            if not lm:
                out.append(ch)
                pos += 1
                continue
            chunk = lm.group(0)
            if depth == 1 and argno >= skip:
                out.append(brand_pieces(chunk))
            else:
                out.append(chunk)
            pos = lm.end()
            continue
        if ch == "'":  # JS/QML single-quoted strings and C char literals: leave them
            end = pos + 1
            while end < len(src) and src[end] != "'" and src[end] != "\n":
                end += 2 if src[end] == "\\" else 1
            out.append(src[pos:end + 1])
            pos = end + 1
            continue
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
        elif ch == "," and depth == 1:
            argno += 1
        out.append(ch)
        pos += 1
    return "".join(out), pos


def brand_code(src):
    out, pos = [], 0
    for m in CALL.finditer(src):
        if m.start() < pos:
            continue
        out.append(src[pos:m.start()])
        new, pos = brand_call_args(src, m.start())
        out.append(new)
    out.append(src[pos:])
    return "".join(out)


# --- markup and metadata -----------------------------------------------------------------------

XML_TEXT = {
    ".ui": re.compile(r"(<string(?![^>]*notr=\"true\")[^>]*>)([^<]*)(</string>)"),
    ".kcfg": re.compile(r"(<(?:label|tooltip|whatsthis)[^>]*>)([^<]*)(</(?:label|tooltip|whatsthis)>)"),
    ".rc": re.compile(r"(<text[^>]*>)([^<]*)(</text>)"),
}
DESKTOP_KEY = re.compile(r"^((?:Name|GenericName|Comment|Keywords|X-KDE-Keywords|Description)(?:\[[^\]]+\])?=)(.*)$", re.M)
JSON_KEY = re.compile(r'("(?:Name|Description|Keywords|X-KDE-Keywords|GenericName)(?:\[[^\]]+\])?"\s*:\s*)(' + LIT + ")")


def brand_xml(src, pattern):
    return pattern.sub(lambda m: m.group(1) + brand(m.group(2)) + m.group(3), src)


def brand_desktop(src):
    return DESKTOP_KEY.sub(lambda m: m.group(1) + brand(m.group(2)), src)


def credit_spans(src):
    """Spans of the "Authors" lists, which are credits and keep their names."""
    spans = []
    for m in re.finditer(r'"Authors"\s*:\s*\[', src):
        depth, i = 1, m.end()
        while i < len(src) and depth:
            depth += {"[": 1, "]": -1}.get(src[i], 0)
            i += 1
        spans.append((m.start(), i))
    return spans


def brand_json(src):
    spans = credit_spans(src)

    def sub(m):
        if any(a <= m.start() < b for a, b in spans):
            return m.group(0)
        return m.group(1) + brand(m.group(2))
    return JSON_KEY.sub(sub, src)


# --- translations ------------------------------------------------------------------------------

PO_FIELD = re.compile(r'^(msgctxt|msgid|msgid_plural|msgstr(?:\[\d+\])?) (".*")$')
PO_CONT = re.compile(r'^(".*")$')


def brand_po_block(lines):
    fields, i = [], 0
    while i < len(lines):
        m = PO_FIELD.match(lines[i])
        if not m:
            fields.append((None, [lines[i]]))
            i += 1
            continue
        j = i + 1
        while j < len(lines) and PO_CONT.match(lines[j]):
            j += 1
        fields.append((m.group(1), lines[i:j]))
        i = j
    values = {k: join_literals("".join(ls)) for k, ls in fields if k}
    if PROTECTED.search(values.get("msgid", "")) or not values.get("msgid", '""')[1:-1] and "msgctxt" not in values and len(fields) < 3:
        return lines
    if values.get("msgid") == '""' and "msgid_plural" not in values:
        return lines  # header entry
    out = []
    for key, ls in fields:
        if key is None or key == "msgctxt":
            out.extend(ls)
            continue
        chunk = "\n".join([ls[0][len(key) + 1:]] + ls[1:])
        new = brand_pieces(chunk).split("\n")
        new[0] = key + " " + new[0]
        out.extend(new)
    return out


def brand_po(src):
    lines = src.split("\n")
    out, block = [], []
    for line in lines + [""]:
        if line.strip():
            block.append(line)
            continue
        out.extend(brand_po_block(block))
        block = []
        out.append(line)
    return "\n".join(out[:-1])


def handler(path):
    name, suffix = path.name, path.suffix
    if "/po/" in str(path) and suffix == ".po":
        return brand_po
    if suffix in (".cpp", ".h", ".qml", ".js", ".mjs"):
        return brand_code
    if suffix in XML_TEXT:
        return lambda s, p=XML_TEXT[suffix]: brand_xml(s, p)
    if suffix in (".desktop", ".notifyrc", ".knsrc", ".actions") or name.endswith(".desktop.in") or name.endswith(".desktop.cmake"):
        return brand_desktop
    if suffix == ".json" or name.endswith(".json.in") or name.endswith(".json.cmake"):
        return brand_json
    return None


def selftest():
    cases = [
        ('i18n("KDE Plasma %1")', 'i18n("ChoutesOS %1")'),
        ('i18nc("Plasma version", "Plasma " "%1")', 'i18nc("Plasma version", "ChoutesOS " "%1")'),
        ('i18n("KDE " "Plasma")', 'i18n("ChoutesOS")'),
        ('i18n("(c) The KDE Developers")', 'i18n("(c) The KDE Developers")'),
        ('i18nd("plasma_shell", "KWin Scripts")', 'i18nd("plasma_shell", "ChoutesOS Scripts")'),
        ('i18ndc("kwin", "KWin effect", "Breeze")', 'i18ndc("kwin", "KWin effect", "ChoutesOS Classic")'),
        ('i18n("Get it from KDE Store or org.kde.plasma")', 'i18n("Get it from KDE Store or org.kde.plasma")'),
        ('i18n("%1 KDE", f("Plasma"))', 'i18n("%1 ChoutesOS", f("Plasma"))'),
        ('QStringLiteral("Plasma")', 'QStringLiteral("Plasma")'),
        ('i18n("<a href=\'https://kde.org/plasma\'>KDE</a>")', 'i18n("<a href=\'https://kde.org/plasma\'>ChoutesOS</a>")'),
    ]
    for src, want in cases:
        got = brand_code(src)
        assert got == want, (src, got, want)
    po = 'msgctxt "Plasma"\nmsgid ""\n"KDE "\n"Plasma"\nmsgstr "Plasma de KDE"'
    assert brand_po(po) == 'msgctxt "Plasma"\nmsgid "ChoutesOS"\nmsgstr "ChoutesOS"', brand_po(po)
    po = 'msgid "(c) The KDE Developers"\nmsgstr "(c) распрацоўнікі KDE"\n\nmsgid "Plasma"\nmsgstr "Plasma"\n'
    assert brand_po(po) == 'msgid "(c) The KDE Developers"\nmsgstr "(c) распрацоўнікі KDE"\n\nmsgid "ChoutesOS"\nmsgstr "ChoutesOS"\n', brand_po(po)
    assert brand_desktop("Name=Plasma (Wayland)\nIcon=plasma\n") == "Name=ChoutesOS (Wayland)\nIcon=plasma\n"
    assert brand_json('"Authors": [{"Name": "KWin Team"}], "Name": "Plasma"') == '"Authors": [{"Name": "KWin Team"}], "Name": "ChoutesOS"'
    assert brand_json('"Name": "Breeze Dark",\n"Id": "org.kde.breeze"') == '"Name": "ChoutesOS Classic Dark",\n"Id": "org.kde.breeze"'
    print("selftest ok")


def main():
    if "--selftest" in sys.argv:
        selftest()
        return 0
    check = "--check" in sys.argv
    changed = []
    for folder in FOLDERS:
        for path in sorted((ROOT / folder).rglob("*")):
            if not path.is_file() or "/autotests/" in str(path) or "/tests/" in str(path):
                continue
            fn = handler(path)
            if not fn:
                continue
            try:
                src = path.read_text(encoding="utf-8")
            except UnicodeDecodeError:
                continue
            new = fn(src)
            if new != src:
                changed.append(path.relative_to(ROOT))
                if not check:
                    path.write_text(new, encoding="utf-8")
    for p in changed:
        print(p)
    print("%d files %s" % (len(changed), "would change" if check else "changed"), file=sys.stderr)
    return 1 if (check and changed) else 0


if __name__ == "__main__":
    sys.exit(main())
