"""Verify a deployment against this checkout, without sending visitor data or credentials."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import argparse
import hashlib
import urllib.parse
import urllib.request

root = Path(__file__).resolve().parents[1] / 'docs'
parser = argparse.ArgumentParser()
parser.add_argument('url', nargs='?', default='https://voicedrop.cool/')
args = parser.parse_args()
base = args.url.rstrip('/') + '/'
if urllib.parse.urlparse(base).scheme != "https":
    raise SystemExit("Supply an HTTPS site URL.")
types = {
    '.html': ('text/html',),
    '.css': ('text/css',),
    '.js': ('text/javascript', 'application/javascript'),
    '.svg': ('image/svg+xml',),
    '.png': ('image/png',),
    '.webp': ('image/webp',),
    '.woff2': ('font/woff2', 'application/font-woff2'),
    '.m4a': ('audio/mp4', 'audio/x-m4a', 'audio/m4a'),
    '.webmanifest': ('application/manifest+json', 'application/json'),
    '.ico': ('image/x-icon', 'image/vnd.microsoft.icon'),
    '.jpg': ('image/jpeg',),
}

def check(file):
    key = str(file.relative_to(root))
    url = base + ('' if key == 'index.html' else key)
    try:
        local = file.read_bytes()
        with urllib.request.urlopen(url, timeout=30) as res:
            kind = res.headers.get_content_type()
            if res.status != 200 or not res.url.startswith(base):
                return f"{key} unexpected response or redirect"
            if file.suffix in types and kind not in types[file.suffix]:
                return f"{key} unexpected content type {kind}"
            if hashlib.sha256(res.read(len(local)+1)).digest() != hashlib.sha256(local).digest():
                return f"{key} deployment differs from the current checkout"
    except Exception as exc:
        return f"{key} {exc}"
    return None

files = sorted(p for p in root.rglob('*') if p.is_file() and p.name != 'CNAME' and not p.name.startswith('.'))
with ThreadPoolExecutor(max_workers=5) as pool:
    issues = list(filter(None, pool.map(check, files)))
for issue in issues:
    print(issue)
print(f"Verified {len(files)-len(issues)} of {len(files)} static files at {base}")
raise SystemExit(1 if issues else 0)
