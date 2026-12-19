#!/usr/bin/env python3
"""Грубый перевод MQL5 -> C++ только для синтаксической проверки g++ -fsyntax-only."""
import re
import sys

src = open(sys.argv[1], encoding='utf-8-sig').read()
lines = src.split('\n')
out = []
for ln in lines:
    s = ln
    if re.match(r'\s*#property\b', s) or re.match(r'\s*#include\b', s) or re.match(r'\s*input\s+group\b', s):
        out.append('')
        continue
    s = re.sub(r'^input\s+', 'const ', s)
    out.append(s)
code = '\n'.join(out)

# строковые литералы -> string("...")
def wrap_literals(text):
    res = []
    i = 0
    n = len(text)
    while i < n:
        c = text[i]
        if text.startswith('//', i):
            j = text.find('\n', i)
            j = n if j < 0 else j
            res.append(text[i:j]); i = j; continue
        if text.startswith('/*', i):
            j = text.find('*/', i)
            j = n if j < 0 else j + 2
            res.append(text[i:j]); i = j; continue
        if c == "'":
            j = i + 1
            while text[j] != "'":
                j += 2 if text[j] == '\\' else 1
            res.append(text[i:j + 1]); i = j + 1; continue
        if c == '"':
            j = i + 1
            while text[j] != '"':
                j += 2 if text[j] == '\\' else 1
            res.append('string(' + text[i:j + 1] + ')'); i = j + 1; continue
        res.append(c); i += 1
    return ''.join(res)

code = wrap_literals(code)
# параметры-массивы: T &name[] -> Arr<T> &name
code = re.sub(r'\b(\w+)\s*&\s*(\w+)\s*\[\s*\]', r'Arr<\1> &\2', code)

# объявления динамических массивов: T a[], b[];
def decl(m):
    indent, typ, rest = m.group(1), m.group(2), m.group(3)
    items = [x.strip() for x in rest.split(',')]
    if not all(re.fullmatch(r'\w+\s*\[\s*\]', x) for x in items):
        return m.group(0)
    names = [re.sub(r'\s*\[\s*\]', '', x) for x in items]
    return f'{indent}Arr<{typ}> ' + ', '.join(names) + ';'
code = re.sub(r'^(\s*)(\w+)\s+([\w\s,\[\]]+);', decl, code, flags=re.M)

# прототипы всех функций верхнего уровня (MQL5 позволяет вызывать до определения)
protos = []
kw = {'return', 'else', 'if', 'for', 'while', 'switch', 'case', 'struct', 'enum', 'class', 'const', 'delete', 'new'}
i = 0
L = code.split('\n')
for idx, ln in enumerate(L):
    m = re.match(r'^([A-Za-z_][\w<>]*)\s+([A-Za-z_]\w*)\s*\(', ln)
    if not m or m.group(1) in kw:
        continue
    # собрать до закрывающей скобки
    buf = ln
    k = idx
    while buf.count('(') > buf.count(')') and k + 1 < len(L):
        k += 1
        buf += ' ' + L[k].strip()
    head = buf[:buf.index(')', buf.index('(')) if buf.count('(') == 1 else None]
    # найти позицию закрывающей скобки параметров
    depth = 0
    end = -1
    for pos, ch in enumerate(buf):
        if ch == '(':
            depth += 1
        elif ch == ')':
            depth -= 1
            if depth == 0:
                end = pos
                break
    if end < 0:
        continue
    tail = buf[end + 1:].strip()
    if tail.startswith(';'):
        continue  # уже прототип
    if not (tail.startswith('{') or tail == '' and k + 1 < len(L) and L[k + 1].strip().startswith('{')):
        continue
    if m.group(2) in ('OnInit', 'OnDeinit', 'OnTick', 'OnTimer', 'OnTradeTransaction'):
        continue
    protos.append(buf[:end + 1] + ';')

marker = '// УТИЛИТЫ'
pos = code.find(marker)
assert pos > 0
pos = code.rfind('//====', 0, pos)
code = code[:pos] + '\n// --- прототипы ---\n' + '\n'.join(protos) + '\n' + code[pos:]
print('#include "mql5_stub.h"')
print(code)
