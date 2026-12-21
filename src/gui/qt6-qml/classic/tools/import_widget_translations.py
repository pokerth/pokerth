#!/usr/bin/env python3
"""Take the widget client's translations over into the QML client's .ts files.

The classic mode (src/gui/qt6-qml/classic) reuses the strings of the widget
client verbatim: qsTranslate("<widget class>", "...") in QML and
tr("<widget class>", "...") in classic/cpp. So that the QML client has a single
translation source, this script copies those contexts from ts/pokerth_*.ts
(and Qt's own strings from ts/qt_*.ts) into src/gui/qt6-qml/i18n/*.ts:

  - only the contexts the QML client code uses (anything else would be marked
    vanished by the next lupdate run, as no QML client source refers to it),
  - only messages that are not in the QML file yet (same context, source and
    comment); an empty or unfinished QML translation is filled in,
  - without <location> elements – lupdate adds them on its next run.

Run it again whenever more of the widget GUI is ported to the classic mode:
    python3 src/gui/qt6-qml/classic/tools/import_widget_translations.py
"""
import glob
import os
import re
import sys
import xml.etree.ElementTree as ET

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..', '..', '..', '..'))
CLASSIC = os.path.join(ROOT, 'src/gui/qt6-qml/classic')
WIDGET_TS = os.path.join(ROOT, 'ts')
QML_TS = os.path.join(ROOT, 'src/gui/qt6-qml/i18n')

# widget file suffix -> QML file suffix
LANGS = {
    'af': 'af_ZA', 'bg': 'bg_BG', 'ca': 'ca_ES', 'cz': 'cs_CZ', 'de': 'de_DE', 'dk': 'da_DK',
    'es': 'es_ES', 'fi': 'fi_FI', 'fr': 'fr_FR', 'gd': 'gd_GB', 'gl': 'gl_ES', 'gr': 'el_GR',
    'hu': 'hu_HU', 'it': 'it_IT', 'jp': 'ja_JP', 'lt': 'lt_LT', 'nl': 'nl_NL', 'no': 'nb_NO',
    'pl': 'pl_PL', 'ptbr': 'pt_BR', 'ptpt': 'pt_PT', 'ru': 'ru_RU', 'sk': 'sk_SK', 'sv': 'sv_SE',
    'ta': 'ta_IN', 'tr': 'tr_TR', 'vi': 'vi_VN', 'zhcn': 'zh_CN',
}


def used_contexts():
    ctx = set()
    qml_root = os.path.dirname(CLASSIC)
    for f in glob.glob(os.path.join(qml_root, '**', '*.qml'), recursive=True) + \
             glob.glob(os.path.join(qml_root, '**', '*.js'), recursive=True):
        ctx |= set(re.findall(r'qsTranslate\(\s*"(\w+)"', open(f, encoding='utf-8').read()))
    for f in glob.glob(os.path.join(CLASSIC, 'cpp', '*.cpp')):
        ctx |= set(re.findall(r'\bw?tr\(\s*"(\w+)"\s*,', open(f, encoding='utf-8').read()))
    return ctx


def esc(s):
    return (s.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;')
             .replace('"', '&quot;').replace("'", '&apos;'))


def key(m):
    return (m.findtext('source') or '', m.findtext('comment') or '')


def done(m, allow_unfinished=False):
    t = m.find('translation')
    if t is None or t.get('type') in ('obsolete', 'vanished'):
        return False
    if t.get('type') == 'unfinished' and not allow_unfinished:
        return False
    return bool((t.text or '').strip()) or any((n.text or '').strip() for n in t.findall('numerusform'))


def message_xml(m):
    out = ['    <message%s>' % (' numerus="yes"' if m.get('numerus') == 'yes' else '')]
    out.append('        <source>%s</source>' % esc(m.findtext('source') or ''))
    if m.find('comment') is not None:
        out.append('        <comment>%s</comment>' % esc(m.findtext('comment') or ''))
    t = m.find('translation')
    forms = t.findall('numerusform')
    if forms:
        out.append('        <translation>')
        out += ['            <numerusform>%s</numerusform>' % esc(n.text or '') for n in forms]
        out.append('        </translation>')
    else:
        out.append('        <translation>%s</translation>' % esc(t.text or ''))
    out.append('    </message>')
    return '\n'.join(out) + '\n'


def merge(sources, target, contexts):
    text = open(target, encoding='utf-8').read()
    qml = ET.parse(target).getroot()
    have = {}
    for c in qml.findall('context'):
        have[c.findtext('name')] = {key(m): m for m in c.findall('message')}
    added = filled = 0
    add_to = {}    # context -> [xml]
    fill = {}      # (context, source, comment) -> message element
    for src in sources:
        # ts/qt_*.ts is mostly "unfinished", but lrelease compiles unfinished
        # messages too: the widget client shows them (e.g. QDialogButtonBox)
        qt_source = os.path.basename(src).startswith('qt_')
        for c in ET.parse(src).getroot().findall('context'):
            name = c.findtext('name')
            if name not in contexts:
                continue
            for m in c.findall('message'):
                if not done(m, qt_source):
                    continue
                k = key(m)
                old = have.setdefault(name, {}).get(k)
                if old is None:
                    add_to.setdefault(name, []).append(message_xml(m))
                    have[name][k] = m
                    added += 1
                elif old is not m and not done(old) and (name, k) not in fill:
                    fill[(name, k)] = m
    # fill empty/unfinished translations in place (textual, keeps the format)
    for (name, (source, comment)), m in fill.items():
        cstart = text.find('<name>%s</name>' % esc(name))
        cend = text.find('</context>', cstart)
        pat = re.compile(r'(<source>%s</source>\s*(?:<comment>%s</comment>\s*)?(?:<extracomment>.*?</extracomment>\s*)?(?:<translatorcomment>.*?</translatorcomment>\s*)?)<translation type="unfinished">(?:</translation>|\s*</translation>)'
                         % (re.escape(esc(source)), re.escape(esc(comment))), re.S)
        mm = pat.search(text, cstart, cend)
        if mm and m.find('translation').findall('numerusform') == []:
            text = text[:mm.start()] + mm.group(1) + '<translation>%s</translation>' % esc(m.findtext('translation') or '') + text[mm.end():]
            filled += 1
    for name, msgs in sorted(add_to.items()):
        cstart = text.find('<name>%s</name>' % esc(name))
        if cstart >= 0:
            cend = text.find('</context>', cstart)
            text = text[:cend] + ''.join(msgs) + text[cend:]
        else:
            block = '<context>\n    <name>%s</name>\n%s</context>\n' % (esc(name), ''.join(msgs))
            end = text.rfind('</TS>')
            text = text[:end] + block + text[end:]
    open(target, 'w', encoding='utf-8').write(text)
    ET.fromstring(text.encode('utf-8'))   # still well-formed
    return added, filled


def main():
    contexts = used_contexts()
    print('contexts used by the classic code:', ' '.join(sorted(contexts)))
    for w, q in sorted(LANGS.items()):
        target = os.path.join(QML_TS, 'pokerth_%s.ts' % q)
        sources = [os.path.join(WIDGET_TS, 'pokerth_%s.ts' % w)]
        qt = os.path.join(WIDGET_TS, 'qt_%s.ts' % q.split('_')[0])
        if os.path.exists(qt):
            sources.append(qt)
        if not os.path.exists(target) or not os.path.exists(sources[0]):
            print('skip', w, q)
            continue
        added, filled = merge(sources, target, contexts)
        print('%-6s -> %-6s added %4d, filled %3d' % (w, q, added, filled))


if __name__ == '__main__':
    sys.exit(main())
