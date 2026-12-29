"""Stage selected data-only WoW backups, without evaluating Lua."""
import argparse
import math
import os
from pathlib import Path
import re


# Stage only durable fields understood by the Lua importer. In particular,
# diagnostics and transient lookup state should never enter the account file.
TABLES = {
    'ignore': ('players', 'guilds', 'guildWhitelist', 'recruitRules', 'spamFilters',
               'auditLog', 'reviewQueue', 'guildCache', 'settings', 'ui'),
    'screener': ('playerNotes', 'guildMemory', 'learnedZones', 'cache', 'settings', 'scoring', 'ui'),
}


class Reader:
    # Latin-1 gives a lossless one-to-one mapping of Lua string bytes.
    def __init__(self, path):
        self.s = path.read_bytes().removeprefix(b'\xef\xbb\xbf').decode('latin1')
        self.pos = 0

    def take(self, pattern):
        self.pos = re.compile(r'(?:\s+|--(?!\[)[^\n]*)*').match(self.s, self.pos).end()
        match = re.compile(pattern).match(self.s, self.pos)
        if match:
            self.pos = match.end()
            return match.group()

    def expect(self, pattern):
        if not self.take(pattern):
            raise ValueError(f"Unsupported input at byte {self.pos}")

    def value(self, depth=0):
        if depth > 45:
            raise ValueError("Tables nested too deeply")
        if self.take(r'\{'):
            out, index = {}, 1
            while not self.take(r'\}'):
                if self.take(r'\['):
                    key = self.value(depth + 1)
                    if type(key) not in (str, int, float):
                        raise ValueError("Unsupported key")
                    self.expect(r'\]')
                    self.expect('=')
                elif (key := self.take(r'[a-zA-Z_]\w*(?=\s*=)')):
                    self.expect('=')
                else:
                    key, index = index, index + 1
                if key in out:
                    raise ValueError("Duplicate table key")
                out[key] = self.value(depth + 1)
                if not self.take('[,;]'):
                    self.expect(r'\}')
                    break
            return out
        if (quote := self.take("""['"]""")):
            result = []
            escapes = {'n': '\n', 't': '\t', 'r': '\r', 'b': '\b', 'a': '\a',
                       'f': '\f', 'v': '\v', '"': '"', "'": "'", '\\': '\\', '\n': '\n'}
            while self.pos < len(self.s):
                c = self.s[self.pos]
                self.pos += 1
                if c == quote:
                    return ''.join(result)
                if c in '\r\n\0':
                    raise ValueError("Invalid string")
                if c == '\\':
                    digits = re.compile('[0-9]{1,3}').match(self.s, self.pos)
                    if digits and int(digits.group()) < 256:
                        c = chr(int(digits.group()))
                        self.pos = digits.end()
                    elif self.s[self.pos:self.pos+1] in escapes:
                        c = escapes[self.s[self.pos]]
                        self.pos += 1
                    else:
                        raise ValueError("Unsupported escape")
                result.append(c)
            raise ValueError("Unclosed string")
        if (token := self.take(r'(?:true|false|nil)\b')):
            return {'true': True, 'false': False, 'nil': None}[token]
        token = self.take(r'-?[0-9]+(?:\.[0-9]*)?(?:[eE][+-]?[0-9]+)?')
        if token and math.isfinite(float(token)):
            return int(token) if re.fullmatch('-?[0-9]+', token) else float(token)
        raise ValueError(f"Unsupported value at byte {self.pos}")

    def read(self, name):
        self.expect(name)
        self.expect('=')
        data = self.value()
        self.take(';')
        self.take('')
        if self.pos != len(self.s) or not isinstance(data, dict):
            raise ValueError("Expected one table assignment")
        return data


def dump(value):
    if isinstance(value, dict):
        return '{\n' + ''.join(f'[{dump(k)}]={dump(v)},\n' for k, v in value.items()) + '}'
    if isinstance(value, str):
        return '"' + ''.join(f'\\{ord(c):03d}' if c in '"\\' or ord(c) < 32 else c for c in value) + '"'
    if value is None:
        return 'nil'
    return str(value).lower()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--ignore', type=Path)
    parser.add_argument('--screener', type=Path)
    parser.add_argument('--suite', type=Path)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument('--output', type=Path)
    mode.add_argument('--dry-run', action='store_true')
    args = parser.parse_args()
    if not (args.ignore or args.screener):
        parser.error('Select at least one source')
    db = Reader(args.suite).read('MansaberToolsDB') if args.suite else {}
    version = db.get('dbVersion', 1)
    if 'staged' in db or type(version) is not int or version not in (1, 2, 3, 4, 5):
        parser.error('Existing staging data or unsupported suite schema')
    db['staged'] = {}
    db['holdNative'] = True
    for key, path, name in [('ignore', args.ignore, 'IgnoreListPlusDB'), ('screener', args.screener, 'ScreenerDB')]:
        if path:
            src = Reader(path).read(name)
            version = src.get('dbVersion', 1)
            if type(version) is not int or version not in (1, 2):
                parser.error('Unsupported source schema')
            staged = {'dbVersion': version}
            if key == 'ignore' and 'nextAuditId' in src:
                staged['nextAuditId'] = src['nextAuditId']
            for field in TABLES[key]:
                if field in src:
                    if not isinstance(src[field], dict):
                        parser.error(f'Expected a table for {key}.{field}')
                    staged[field] = src[field]
                    print(key, field, len(src[field]))
            db['staged'][key] = staged
    if args.output:
        data = ('MansaberToolsDB = ' + dump(db) + '\n').encode('latin1')
        with os.fdopen(os.open(args.output, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600), 'wb') as stream:
            stream.write(data)


if __name__ == '__main__':
    try:
        main()
    except (ValueError, OSError, TypeError) as error:
        raise SystemExit(str(error)) from None
