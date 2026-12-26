"""Build a standalone asset converter with the pinned TH08 tools."""
import argparse
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--thtk", type=Path, required=True, help="Directory with thdat.exe and thtk.dll")
    parser.add_argument("--vgaudio", type=Path, required=True, help="Directory with VGAudio.dll and its MIT notice")
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--dist", type=Path, required=True)
    args = parser.parse_args()
    csc = Path(r"C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe")
    work = args.work.resolve()
    out = args.dist.resolve()
    work.mkdir(parents=True, exist_ok=True)
    out.mkdir(parents=True, exist_ok=True)
    # PyInstaller embeds the complete helper directory. Never reuse an old
    # work/helper that might contain unrelated or stale private files.
    with tempfile.TemporaryDirectory(prefix="helper-", dir=work) as temporary:
        helper = Path(temporary)
        notices = helper / "licenses"
        notices.mkdir(exist_ok=True)
        for name in ("thdat.exe", "thtk.dll"):
            shutil.copy2(args.thtk / name, helper / name)
        for notice in args.thtk.glob("COPYING*.txt"):
            shutil.copy2(notice, notices / ("thtk-" + notice.name))
        if not (notices / "thtk-COPYING.txt").is_file():
            raise ValueError("Include thtk's COPYING.txt.")
        shutil.copy2(args.vgaudio / "VGAudio.dll", helper / "VGAudio.dll")
        shutil.copy2(args.vgaudio / "VGAudio-MIT.txt", notices / "VGAudio-MIT.txt")
        subprocess.run([str(csc), "/nologo", "/platform:x64", "/optimize+",
                        f"/out:{helper / 'PrepareMusic.exe'}", f"/reference:{helper / 'VGAudio.dll'}",
                        str(ROOT / "tools/PrepareMusic.cs")], check=True)
        subprocess.run([sys.executable, "-m", "PyInstaller", "--noconfirm", "--onefile", "--windowed",
                        "--name", "TH08-Asset-Converter", "--add-data", f"{helper};helper",
                        "--distpath", str(out), "--workpath", str(work / "pyinstaller"),
                        "--specpath", str(work), str(ROOT / "tools/convert_assets.py")], check=True)
        shutil.copytree(notices, out / "converter-licenses", dirs_exist_ok=True)


if __name__ == "__main__":
    main()
