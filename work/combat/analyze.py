"""Read the project's RPG Maker XP data as plain values, without executing Ruby.

The reader handles only the Marshal 4.8 subset used by the local database.
It never instantiates Ruby objects, calls _load, or interprets event scripts.
"""
import io
import struct
from pathlib import Path

root = Path(__file__).resolve().parents[2]
data = root / 'Game' / 'Data'


class Reader:
    def __init__(self, raw):
        self.f = io.BytesIO(raw)
        self.obj = []
        self.sym = []

    def take(self, n):
        if n < 0:
            raise ValueError("negative byte count")
        chunk = self.f.read(n)
        if len(chunk) != n:
            raise EOFError(f"unexpected end at {self.f.tell()}")
        return chunk

    def num(self):
        c, = struct.unpack('b', self.take(1))
        if abs(c) > 4:
            return c - (5 if c > 0 else -5)
        if not c:
            return 0
        n = int.from_bytes(self.take(abs(c)), 'little')
        return n - (1 << (-8 * c)) if c < 0 else n

    def buf(self):
        return self.take(self.num())

    def put(self, value):
        self.obj.append(value)
        return value

    def read(self):
        tag = self.take(1)
        if tag == b'0':
            return None
        if tag == b'T':
            return True
        if tag == b'F':
            return False
        if tag == b'i':
            return self.num()
        if tag == b'f':
            return self.put(float(self.buf().split(b'\0')[0]))
        if tag == b'"':
            return self.put(self.buf().decode('utf8', errors='replace'))
        if tag == b':':
            name = self.buf().decode('utf8')
            self.sym.append(name)
            return name
        if tag == b';':
            return self.sym[self.num()]
        if tag == b'@':
            return self.obj[self.num()]
        if tag == b'[':
            array = self.put([])
            for _ in range(self.num()):
                array.append(self.read())
            return array
        if tag in (b'o', b'{'):
            record = self.put({'type': self.read()} if tag == b'o' else {})
            for _ in range(self.num()):
                key = self.read()
                if tag == b'o' and isinstance(key, str):
                    key = key.lstrip('@')
                record[key] = self.read()
            return record
        if tag == b'u':
            name, blob = self.read(), self.buf()
            record = self.put({'type': name})
            if name == 'Table':
                _, x, y, z, n = struct.unpack('<5I', blob[:20])
                if n != x*y*z or len(blob) != 20 + 2*n:
                    raise ValueError('unexpected Table geometry')
                record.update(x=x, y=y, z=z, values=struct.unpack(f'<{n}h', blob[20:]))
            else:
                record['raw'] = blob.hex()
            return record
        raise ValueError(f"Unsupported Marshal tag {tag!r} at {self.f.tell()-1}")

    def parse(self):
        if self.take(2) != b'\x04\x08':
            raise ValueError("expected Marshal 4.8")
        obj = self.read()
        if self.f.read(1):
            raise ValueError("extra data after object")
        return obj


def read(name):
    """Read a local database such as Actors or Map020."""
    if not name.isalnum():
        raise ValueError('database name must be alphanumeric')
    return Reader((data / (name + '.rxdata')).read_bytes()).parse()


names = ['Actors', 'Classes', 'Enemies', 'Troops', 'Items', 'Weapons', 'Armors',
         'States', 'System', 'Skills', 'CommonEvents']
for name in names:
    globals()[name] = read(name)


if __name__ == '__main__':
    for name in names:
        rows = globals()[name]
        if isinstance(rows, dict):
            print(name, 'fields', len(rows) - 1)
        else:
            print(name, 'slots', len(rows) - 1,
                  'named', sum(bool(row['name'].strip(' -')) for row in rows[1:]))
