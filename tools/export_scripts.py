"""Export this build's Ruby script archive for reading, without executing it."""
import csv
import hashlib
import io
import json
from pathlib import Path
import re
import zlib

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'Game' / 'Data' / 'Scripts.rxdata'
OUT = ROOT / 'work' / 'scripts'
DATA = ROOT / 'docs' / 'data'


class ScriptArchive:
    """Strictly read the arrays, byte strings, references and small integers in this file."""
    def __init__(self, data):
        self.stream = io.BytesIO(data)
        self.objects = []
        if self.take(2) != b'\x04\x08':
            raise ValueError("Expected Ruby Marshal 4.8")

    def take(self, count):
        if count < 0:
            raise ValueError("Invalid byte count")
        data = self.stream.read(count)
        if len(data) != count:
            raise EOFError("Unexpected end of archive")
        return data

    def number(self):
        c = int.from_bytes(self.take(1), 'little', signed=True)
        if c == 0:
            return 0
        if c > 4:
            return c - 5
        if c < -4:
            return c + 5
        return int.from_bytes(self.take(abs(c)), 'little') - (1 << (-8*c) if c < 0 else 0)

    def read(self):
        tag = self.take(1)
        if tag == b'i':
            return self.number()
        if tag == b'@':
            return self.objects[self.number()]
        if tag == b'[':
            result = []
            self.objects.append(result)
            for _ in range(self.number()):
                result.append(self.read())
            return result
        if tag == b'"':
            result = self.take(self.number())
            self.objects.append(result)
            return result
        if tag == b'0':
            return None
        raise ValueError(f"Unexpected tag {tag} at offset {self.stream.tell()-1}")


def decode(data):
    for codec in ['utf-8', 'gbk']:
        try:
            return data.decode(codec), codec
        except UnicodeDecodeError:
            pass
    raise ValueError("Unknown encoding")


def generate():
    archive = ScriptArchive(SOURCE.read_bytes())
    scripts = archive.read()
    if archive.stream.read(1):
        raise ValueError('Trailing data')
    roles = Path(__file__).with_name('script_roles.txt').read_text(encoding='utf-8-sig').splitlines()
    if len(scripts) != len(roles):
        raise ValueError('Role annotations are specific to this build')
    index = []
    summary = [['编号', '归档ID', '原脚本名', '功能', '职责与交叉引用', '总行数', '定义行数', '工作区相对路径']]
    declarations = [['编号', '行号', '声明类型', '名称', '工作区相对路径']]
    OUT.mkdir(exist_ok=True, parents=True)
    DATA.mkdir(exist_ok=True, parents=True)
    for i, (sid, raw_name, compressed) in enumerate(scripts):
        raw = zlib.decompress(compressed)
        name = decode(raw_name)[0]
        code, encoding = decode(raw)
        code = re.sub(r'\r+\n|\r', '\n', code)
        filename = f'{i:03}.rb'
        path = OUT / filename
        path.write_text(code, encoding='utf-8', newline='\n')
        lines = code.splitlines()
        index.append(dict(index=i, id=sid, name=name, file=filename, lines=len(lines),
                          encoding=encoding, raw_sha256=hashlib.sha256(raw).hexdigest()))
        role_id, entry = roles[i].split(' ', 1)
        if role_id != f'{i:03}':
            raise ValueError('Index mismatch')
        section, description = entry.split('|')
        definitions = 0
        for num, line in enumerate(lines, 1):
            line = line.split('#', 1)[0]
            for match in re.finditer(r'(?:^|;)\s*(class|module|def)\s+(<< self|[^\s;(]+)',line):
                kind, symbol = match.groups()
                if kind == 'def':
                    definitions += 1
                declarations.append([f'S{i:03}', num, kind, symbol, path.relative_to(ROOT).as_posix()])
        summary.append([f'S{i:03}', sid, name, section, description, len(lines), definitions, path.relative_to(ROOT).as_posix()])
    (OUT / 'index.json').write_text(json.dumps(index,ensure_ascii=False,indent=2),encoding='utf-8')
    for name, rows in [('00-脚本职责.csv', summary), ('00-声明定位.csv', declarations)]:
        with (DATA / name).open('w', encoding='utf-8-sig', newline='') as dst:
            csv.writer(dst).writerows(rows)
    print(len(index), 'sections,', sum(s['lines'] for s in index), 'lines,',
          len(declarations)-1, 'declarations')


if __name__ == '__main__':
    generate()
