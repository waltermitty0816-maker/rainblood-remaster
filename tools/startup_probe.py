"""Run a short process-level smoke check in a fresh copy. No user saves, no input.
The executable can create its own window even when Windows requests a hidden start.
"""
from pathlib import Path
from hashlib import sha256
import subprocess
import tempfile
import csv
import shutil
import json
import time
import os
import sys
import ctypes
from ctypes import wintypes as wt
import datetime
import platform

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / 'Game'
WORK = ROOT / 'work'

def run():
    if sys.platform != 'win32' or sys.argv[1:] != ['--run']:
        raise SystemExit('Explicit launch on Windows only: python tools/startup_probe.py --run')
    user = ctypes.WinDLL('user32', use_last_error=True)
    getpid = user.GetWindowThreadProcessId
    getpid.argtypes = [wt.HWND, ctypes.POINTER(wt.DWORD)]
    getpid.restype = wt.DWORD
    close = user.PostMessageW
    close.argtypes = [wt.HWND, wt.UINT, wt.WPARAM, wt.LPARAM]
    close.restype = wt.BOOL
    user.GetClassNameW.argtypes = [wt.HWND, wt.LPWSTR, ctypes.c_int]
    user.GetWindowTextW.argtypes = [wt.HWND, wt.LPWSTR, ctypes.c_int]
    user.GetClientRect.argtypes = [wt.HWND, ctypes.POINTER(wt.RECT)]
    user.IsWindowVisible.argtypes = [wt.HWND]
    user.IsHungAppWindow.argtypes = [wt.HWND]
    cbtype = ctypes.WINFUNCTYPE(wt.BOOL, wt.HWND, wt.LPARAM)
    user.EnumWindows.argtypes = [cbtype, wt.LPARAM]
    def wins(pid):
        result = []
        @cbtype
        def collect(hwnd, data):
            owner = wt.DWORD()
            getpid(hwnd, ctypes.byref(owner))
            if owner.value == pid:
                cn, title, rc = ctypes.create_unicode_buffer(256), ctypes.create_unicode_buffer(256), wt.RECT()
                user.GetClassNameW(hwnd, cn, 256)
                user.GetWindowTextW(hwnd, title, 256)
                user.GetClientRect(hwnd, ctypes.byref(rc))
                if cn.value in ('RGSS Player','#32770') or user.IsWindowVisible(hwnd):
                    result.append((hwnd,dict(kind=cn.value,title=title.value,
                        client=[rc.right,rc.bottom],visible=bool(user.IsWindowVisible(hwnd)),
                        hung=bool(user.IsHungAppWindow(hwnd)))))
            return True
        user.EnumWindows(collect, 0)
        return result
    WORK.mkdir(exist_ok=True)
    report = dict(os=platform.platform(),local_time=datetime.datetime.now().astimezone().isoformat(timespec="seconds"),
                  saves_copied=0,samples=[])
    with tempfile.TemporaryDirectory(dir=WORK, prefix='startup-') as folder:
        path = Path(folder)
        with (ROOT/'baseline-sha256.csv').open(encoding='utf-8-sig') as stream:
            expected = {r['Path'].replace('\\','/'):r['SHA256'].lower() for r in csv.DictReader(stream)}
        count=0
        for src in GAME.rglob('*'):
            rel=src.relative_to(GAME)
            if rel.parts[0].casefold() == 'save' or not src.is_file():
                continue
            dest=path/rel
            if expected.get(rel.as_posix()) != sha256(src.read_bytes()).hexdigest():
                raise ValueError(f"Unexpected file or mismatch: {rel}")
            dest.parent.mkdir(parents=True,exist_ok=True)
            shutil.copyfile(src,dest)
            count+=1
        (path/'Save').mkdir()
        report['copied']=count
        opts=subprocess.STARTUPINFO()
        opts.dwFlags|=subprocess.STARTF_USESHOWWINDOW
        opts.wShowWindow=subprocess.SW_HIDE
        start=time.monotonic()
        proc=subprocess.Popen([str(path/'Game.exe')],cwd=path,startupinfo=opts)
        try:
            for delay in [0.5,2,5,8]:
                time.sleep(max(0,start+delay-time.monotonic()))
                rc=proc.poll()
                sample = dict(elapsed=round(time.monotonic()-start,2),exit=rc,
                              windows=[w for _,w in wins(proc.pid)] if rc is None else [])
                report["samples"].append(sample)
                if rc is not None: break
        finally:
            if proc.poll() is None:
                for handle,w in wins(proc.pid):
                    if w['kind']=='RGSS Player':
                        close(handle, 0x10, 0, 0)
                report['close']='WM_CLOSE'
                try: proc.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    proc.terminate()
                    proc.wait(timeout=5)
                    report['close']='test timeout'
            report['exit_after_close']=proc.returncode
            report['save_files_created']=len(list((path/'Save').iterdir()))
            output=json.dumps(report, ensure_ascii=False, indent=2)
            (WORK/'startup-result.json').write_text(output,encoding='utf-8')
            print(output)

if __name__ == '__main__':
    run()
