"""Local work for the missionary-letters skill. Every command prints one JSON object."""
import datetime, ipaddress, json, os, re, socket, subprocess, sys, tempfile, urllib.error, urllib.parse, urllib.request

HOME = os.path.expanduser('~')
SKILLS = os.path.join(HOME, '.claude', 'skills')
WORK = os.path.join(HOME, 'AppData', 'Local', 'missionary-letters')
SEEN = os.path.join(WORK, 'seen.json')
SETTINGS = os.path.join(WORK, 'settings.json')  # addresses of people, kept out of the skills repo
PDFCRAFT = r'C:\Program Files\PdfCraft\pdfcraft-cli.exe'
LIMIT = 3_000_000
BIGGEST_DOWNLOAD = 100_000_000
LOOK_BACK_DAYS = 14
KEEP_SEEN_DAYS = 60


class Problem(Exception):
    pass


def check_url(url):
    """Links come from email, so only public https addresses are fetched, also after a redirect."""
    parts = urllib.parse.urlsplit(url)
    if parts.scheme not in ('http', 'https') or not parts.hostname:
        raise Problem('Not a web link.')
    try:
        found = {x[4][0] for x in socket.getaddrinfo(parts.hostname, parts.port or 443)}
    except OSError:
        raise Problem(f'{parts.hostname} was not found.')
    if not all(ipaddress.ip_address(x.split('%')[0]).is_global for x in found):
        raise Problem('That link does not lead to a public address.')
    return url


class CheckedRedirects(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        check_url(newurl)
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def direct_link(url):
    """Share pages of Google Drive and Dropbox, as the file itself."""
    if m := re.match(r'https://drive\.google\.com/(?:file/d/|open\?id=|uc\?.*?id=)([\w-]+)', url):
        return f'https://drive.google.com/uc?export=download&id={m[1]}'
    if re.match(r'https://(www\.)?dropbox\.com/', url):
        return re.sub(r'([?&])dl=0', r'\1dl=1', url)
    return url


def new_folder():
    root = os.path.join(WORK, 'files')
    os.makedirs(root, exist_ok=True)
    return tempfile.mkdtemp(prefix=datetime.date.today().isoformat() + '-', dir=root)


def download(url):
    url = check_url(direct_link(url))
    opener = urllib.request.build_opener(CheckedRedirects)
    request = urllib.request.Request(url, headers={'User-Agent': 'Mozilla/5.0'})
    try:
        with opener.open(request, timeout=60) as response:
            data, final = response.read(BIGGEST_DOWNLOAD + 1), response.geturl()
    except urllib.error.HTTPError as e:
        raise Problem(f'The link answered {e.code}.')
    except OSError as e:
        raise Problem(f'The download failed: {e}')
    if len(data) > BIGGEST_DOWNLOAD:
        raise Problem('The file is over 100 MB.')
    if b'%PDF-' not in data[:1024]:
        raise Problem(f'The link leads to a page, not a PDF: {final.split("?")[0]}')
    path = os.path.join(new_folder(), 'letter.pdf')
    with open(path, 'wb') as f:
        f.write(data)
    return path


def powershell(script, *args):
    run = subprocess.run(['powershell', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', os.path.join(SKILLS, *script), *args],
                         capture_output=True, text=True, encoding='utf-8', errors='replace', stdin=subprocess.DEVNULL)
    start = run.stdout.find('{')
    if run.returncode or start < 0:
        raise Problem((run.stderr or run.stdout).strip()[-600:] or 'The script failed.')
    return json.JSONDecoder().raw_decode(run.stdout[start:])[0]


def scan(source):
    """A copy of a scan that is still to be split, so its size does not matter yet."""
    path = fetch(source)
    return {'file': path, 'pages': page_count(path)}


def pdf(source):
    path = fetch(source)
    return {**shrink(path), 'pages': page_count(path)}


def fetch(source):
    if re.match(r'https?://', source):
        path = download(source)
    else:
        with open(source, 'rb') as f:
            data = f.read()
        if b'%PDF-' not in data[:1024]:
            raise Problem('That file is not a PDF.')
        path = os.path.join(new_folder(), 'letter.pdf')
        with open(path, 'wb') as f:
            f.write(data)
    return path


def shrink(path):
    before = os.path.getsize(path)
    result = {'file': path, 'bytes': before, 'original_bytes': before}
    if before >= LIMIT:
        reduced = powershell(('pdf-reduce', 'reduce.ps1'), '-Path', path)
        if not reduced.get('under_limit'):
            raise Problem(f'pdf-reduce could only get it to {reduced.get("output_bytes")} bytes.')
        result.update(file=reduced['output'], bytes=reduced['output_bytes'], how=reduced.get('used_pass'))
    return result


def pdfcraft(*args):
    run = subprocess.run([PDFCRAFT, *args], capture_output=True, text=True, encoding='utf-8', errors='replace', stdin=subprocess.DEVNULL)
    if run.returncode:
        raise Problem('PdfCraft: ' + (run.stderr or run.stdout).strip()[-400:])
    return run.stdout


def page_count(path):
    pages = (info := json.loads(pdfcraft('info', path))).get('page_count') or info.get('pages')
    return len(pages) if isinstance(pages, list) else pages


def split(path, *parts):
    """One PDF per part. A part is pages in order, "1", "2-3" or "4,6", with "@180" (or 90, 270) to turn them clockwise."""
    if not os.path.abspath(path).startswith(WORK + os.sep):
        raise Problem('Only files made by the scan command can be split.')
    count, used, wanted = page_count(path), [], []
    for part in parts:
        if not (m := re.fullmatch(r'(\d+(?:-\d+)?(?:,\d+(?:-\d+)?)*)(?:@(90|180|270))?', part)):
            raise Problem(f'Not a list of pages: {part}')
        pages = []
        for piece in m[1].split(','):
            first, _, last = piece.partition('-')
            pages += range(int(first), int(last or first) + 1)
        used += pages
        wanted.append((pages, m[2]))
    if not wanted or min(used) < 1 or max(used) > count or len(set(used)) != len(used):
        raise Problem(f'Give each page at most once, from 1 to {count}.')
    letters = []
    for pages, turn in wanted:
        out = os.path.join(new_folder(), 'letter.pdf')
        pdfcraft('extract', path, '--pages', ','.join(map(str, pages)), '--out', out)
        if turn:
            turned = out.replace('letter.pdf', 'turned.pdf')
            pdfcraft('edit', out, '--rotate', ','.join(map(str, range(1, len(pages) + 1))) + ':' + turn, '--out', turned)
            out = turned
        if page_count(out) != len(pages):
            raise Problem('PdfCraft did not keep the right pages.')
        letters.append({'pages': pages, **shrink(out)})
    return {'letters': letters, 'unused_pages': [x for x in range(1, count + 1) if x not in used]}


def upload(path, url):
    if not re.match(r'https://www\.ganttstreetbaptist\.org/api/MissionaryLetters/Upload/\w+$', url):
        raise Problem('That is not an upload address of the church site.')
    if not os.path.abspath(path).startswith(WORK + os.sep):
        raise Problem('Only files made by the pdf command can be sent.')
    with open(path, 'rb') as f:
        data = f.read()
    request = urllib.request.Request(url, data, {'Content-Type': 'application/pdf', 'User-Agent': 'missionary-letters'}, method='PUT')
    try:
        with urllib.request.urlopen(request, timeout=120) as response:
            return {'http_status': response.status, 'bytes': len(data)}
    except urllib.error.HTTPError as e:
        raise Problem(f'The site answered {e.code}: {e.read(300).decode(errors="replace")}')


DRIVE = r'https://drive\.google\.com/(?:file/(?:u/\d+/)?d/|open\?(?:.*&)?id=|uc\?(?:.*&)?id=)([\w-]+)'


def video(url):
    """A YouTube video, or one shared on Google Drive. external_id is how Mux knows it, to find duplicates."""
    parts = urllib.parse.urlsplit(url)
    if not re.match(DRIVE, url) and (
            parts.scheme != 'https' or not re.fullmatch(r'((www|m)\.)?youtube\.com|youtu\.be', parts.hostname or '')):
        try:  # newsletters wrap their links
            with urllib.request.build_opener(CheckedRedirects).open(
                    urllib.request.Request(check_url(url), headers={'User-Agent': 'Mozilla/5.0'}), timeout=60) as response:
                url = response.geturl()
        except OSError as e:
            raise Problem(f'The link failed: {e}')
        if not re.match(DRIVE, url) and not re.match(r'https://((www|m)\.)?(youtube\.com|youtu\.be)/', url):
            raise Problem(f'Not a YouTube or Google Drive video: {url.split("?")[0]}')
    site = 'youtube'
    if m := re.match(DRIVE, url):
        site, url = 'gdrive', f'https://drive.google.com/file/d/{m[1]}/view'
    result = powershell(('youtube-to-mux', 'download.ps1'), '-Url', url)
    return {**result, 'external_id': f'{site}:{result["id"]}'}


def send_video(path, url):
    host = urllib.parse.urlsplit(url).hostname or ''
    if not url.startswith('https://') or not re.search(r'(^|\.)(mux\.com|storage\.googleapis\.com)$', host):
        raise Problem(f'Not a Mux upload address: {host}')
    if not os.path.abspath(path).startswith(os.path.join(HOME, 'Downloads', 'YouTube') + os.sep):
        raise Problem('Only files made by the video command can be sent.')
    result = powershell(('youtube-to-mux', 'upload.ps1'), '-File', path, '-Url', url)
    if not result.get('ok'):
        raise Problem(f'Mux answered {result.get("http_status")}.')
    return result


def seen(action, message_id=None, note=''):
    items = {}
    if os.path.exists(SEEN):
        with open(SEEN, encoding='utf-8') as f:
            items = json.load(f)
    today = datetime.date.today()
    if action == 'list':
        settings = {}
        if os.path.exists(SETTINGS):
            with open(SETTINGS, encoding='utf-8') as f:
                settings = json.load(f)
        return {**settings, 'since': (today - datetime.timedelta(days=LOOK_BACK_DAYS)).isoformat(), 'seen': {k: v['note'] for k, v in items.items()}}
    if action != 'add' or not message_id:
        raise Problem('Use: seen list, or seen add <message id> <note>')
    oldest = (today - datetime.timedelta(days=KEEP_SEEN_DAYS)).isoformat()
    items = {k: v for k, v in items.items() if v['date'] >= oldest}
    items[message_id] = {'date': today.isoformat(), 'note': note}
    with open(SEEN + '.new', 'w', encoding='utf-8') as f:
        json.dump(items, f, indent=1, ensure_ascii=False)
    os.replace(SEEN + '.new', SEEN)
    return {'count': len(items)}


COMMANDS = {'pdf': pdf, 'scan': scan, 'split': split, 'upload': upload, 'video': video, 'send-video': send_video, 'seen': seen}

if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    try:
        if len(sys.argv) < 3 or sys.argv[1] not in COMMANDS:
            raise Problem('Commands: ' + ', '.join(COMMANDS))
        print(json.dumps({'ok': True, **COMMANDS[sys.argv[1]](*sys.argv[2:])}, ensure_ascii=False))
    except (Problem, TypeError, OSError) as e:
        print(json.dumps({'ok': False, 'error': str(e)}, ensure_ascii=False))
        sys.exit(1)
