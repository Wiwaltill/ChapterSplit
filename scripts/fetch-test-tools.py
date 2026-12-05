#!/usr/bin/env python3
"""Download SHA-256 verified test tools into .build/test-tools, never system paths."""
import urllib.request,json,platform,hashlib,zipfile,io,os
from pathlib import Path
out=Path('.build/test-tools');out.mkdir(parents=True,exist_ok=True)
def get(url):
 return urllib.request.urlopen(urllib.request.Request(url,headers={'User-Agent':'ChapterSplit'}))
def install(name,url,checksum):
 data=get(url).read()
 assert hashlib.sha256(data).hexdigest()==checksum.lower(),f'{name}: checksum mismatch'
 if url.endswith('.zip'):
  z=zipfile.ZipFile(io.BytesIO(data));data=z.read(name)
 (out/name).write_bytes(data);(out/name).chmod(0o755)
 print(name,'verified and installed')
arch='arm64' if platform.machine()=='arm64' else 'amd64'
for name in ['ffmpeg','ffprobe']:
 url=get(f'https://ffmpeg.martin-riedl.de/redirect/latest/macos/{arch}/release/{name}.zip').url
 checksum=get(url+'.sha256').read().decode().split()[0]
 install(name,url,checksum)
for name,repo,asset in [('yt-dlp','yt-dlp/yt-dlp','yt-dlp_macos'),('deno','denoland/deno','deno-'+('aarch64' if arch=='arm64' else 'x86_64')+'-apple-darwin.zip')]:
 release=json.load(get('https://api.github.com/repos/'+repo+'/releases/latest'))
 item=next(x for x in release['assets'] if x['name']==asset)
 checksum=(item.get('digest') or '').removeprefix('sha256:')
 if not checksum and name=='yt-dlp':
  sums=next(x for x in release['assets'] if x['name']=='SHA2-256SUMS')
  checksum=next(line.split()[0] for line in get(sums['browser_download_url']).read().decode().splitlines() if line.endswith(asset))
 if not checksum: raise RuntimeError('No published checksum for '+name)
 install(name,item['browser_download_url'],checksum)
