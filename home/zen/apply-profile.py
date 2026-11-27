import configparser
import json
import os
from pathlib import Path
import re
import stat
import sys
import tempfile


PREF = re.compile(
    rb'^[ \t]*user_pref\([ \t]*"([^"]+)"[ \t]*,[ \t]*'
    rb'(?:true|false|-?[0-9]+|"(?:\\.|[^"\\])*")[ \t]*\);[ \t]*(?://[^\r\n]*)?[\r\n]*$'
)
IMPORT = b'@import "noctalia-transparent.css";\n'
LOCAL_IMPORT = re.compile(rb'(?m)^[ \t]*@import[ \t]+["\']noctalia-transparent\.css["\'];[ \t]*(?:\r?\n|$)')
CSS_HEADER = re.compile(rb'''(?:\s+|/\*[\s\S]*?\*/|@(?:charset|import)\b(?:[^;"']|"[^"]*"|'[^']*')*;)*''')


def newline(contents):
    return b'\n' if contents and not contents.endswith(b'\n') else b''


def preferences(original, generated):
    if not original or original == generated:
        return generated
    managed = {match[1] for line in generated.splitlines() if (match := PREF.match(line))}
    kept = b''.join(
        line for line in original.splitlines(keepends=True)
        if not (match := PREF.match(line)) or match[1] not in managed
    )
    # Noctalia expects its two preferences at the end of user.js.
    declared = b''.join(line for line in generated.splitlines(keepends=True) if PREF.match(line))
    return kept + newline(kept) + declared


def bindings(original, generated):
    existing = json.loads(original or b'{}')
    if not isinstance(existing, dict):
        raise ValueError('customKeys.json must contain an object')
    merged = existing | json.loads(generated)
    if original and merged == existing:
        return original
    return json.dumps(merged, ensure_ascii=False, separators=(',', ':')).encode() + b'\n'


def chrome_css(original, _):
    without_import = LOCAL_IMPORT.sub(b'', original)
    offset = CSS_HEADER.match(without_import).end()
    header = without_import[:offset]
    return header + newline(header) + IMPORT + without_import[offset:]


def file_info(path):
    try:
        info = path.lstat()
    except FileNotFoundError:
        return None
    return (info.st_dev, info.st_ino, info.st_mode, info.st_size, info.st_mtime_ns, info.st_ctime_ns)


def snapshot(path):
    info = file_info(path)
    if info is None:
        return b'', 0o644, info
    if path.is_symlink() and not path.resolve(strict=True).is_relative_to('/nix/store'):
        raise ValueError(f'{path} is a symlink outside the Nix store')
    mode = path.stat().st_mode
    if not stat.S_ISREG(mode):
        raise ValueError(f'{path} is not a regular file')
    return path.read_bytes(), stat.S_IMODE(mode), info


def atomic_write(path, contents, mode, action):
    with tempfile.NamedTemporaryFile(dir=path.parent, prefix=f'.{path.name}.', delete=False) as stream:
        candidate = Path(stream.name)
        try:
            stream.write(contents)
            stream.flush()
            os.fchmod(stream.fileno(), mode)
            os.fsync(stream.fileno())
            action(candidate, path)
        finally:
            candidate.unlink(missing_ok=True)


def update(path, original, contents, mode, info):
    if original == contents and info is not None and stat.S_ISREG(info[2]) and mode & stat.S_IWUSR:
        return
    if info is not None:
        backup = path.with_name(path.name + '.pre-nix')
        try:
            atomic_write(backup, original, mode, os.link)
        except FileExistsError:
            pass
    def replace(current, target):
        if file_info(target) != info:
            raise ValueError(f'{target} changed during activation')
        os.replace(current, target)

    atomic_write(path, contents, mode | stat.S_IWUSR, replace)


def apply(zen, name, prefs, keys, stylesheet):
    if not name or name != Path(name).name or name in {'.', '..'}:
        raise ValueError(f'invalid Zen profile name {name!r}')
    profile = zen / name
    registry = configparser.ConfigParser(interpolation=None)
    if not profile.is_dir() or not registry.read(zen / 'profiles.ini', encoding='utf-8-sig'):
        return
    if not any(
        section.startswith('Profile')
        and registry.get(section, 'IsRelative', fallback='1') == '1'
        and registry.get(section, 'Path', fallback=None) == name
        for section in registry.sections()
    ):
        return

    chrome = profile / 'chrome'
    if profile.is_symlink() or chrome.is_symlink():
        raise ValueError(f'{profile} or its chrome directory is a symlink')
    candidates = []
    for path, generated, merge in (
        (profile / 'user.js', prefs.read_bytes(), preferences),
        (profile / 'customKeys.json', keys.read_bytes(), bindings),
        (chrome / 'userChrome.css', b'', chrome_css),
        (chrome / 'noctalia-transparent.css', stylesheet.read_bytes(), lambda _, content: content),
    ):
        original, mode, info = snapshot(path)
        candidates.append((path, original, merge(original, generated), mode, info))

    chrome.mkdir(exist_ok=True)
    for candidate in candidates:
        update(*candidate)


if __name__ == '__main__':
    zen_dir, profile_name, user_js, custom_keys, transparent_css = sys.argv[1:]
    try:
        apply(Path(zen_dir), profile_name, Path(user_js), Path(custom_keys), Path(transparent_css))
    except (OSError, ValueError, configparser.Error) as error:
        sys.exit(f'Zen profile: {error}')
