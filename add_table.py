from pathlib import Path
from zipfile import ZipFile
import re
def build(ipa,cin):
    raw=cin.read_bytes()
    try: text=raw.decode('utf-8-sig')
    except UnicodeDecodeError: text=raw.decode('cp950')
    if not re.search(r'(?ims)^%chardef[ \t]+begin\s+\S+[ \t]+\S+.*?^%chardef[ \t]+end\b',text):
        raise ValueError('Invalid CIN chardef')
    data=text.encode('utf-8')
    target=ipa.with_name('MiProbe-personal.ipa')
    paths={'Payload/MiKey.app/liu.cin','Payload/MiKey.app/PlugIns/MiKeyboard.appex/liu.cin'}
    with ZipFile(ipa) as src:
        if not paths.issubset(src.namelist()) or any('_CodeSignature/' in x for x in src.namelist()):
            raise ValueError('Use the original unsigned MiProbe IPA')
        with ZipFile(target,'x') as out:
            for info in src.infolist():
                out.writestr(info,data if info.filename in paths else src.read(info))
    with ZipFile(target) as check:
        if check.testzip() or any(check.read(x)!=data for x in paths): raise ValueError('Verification failed')
    return target
if __name__=='__main__':
    from tkinter import Tk, filedialog, messagebox
    root=Tk()
    root.withdraw()
    a=filedialog.askopenfilename(title='選取未簽署 MiProbe IPA',filetypes=[('IPA','*.ipa')])
    if a:
        b=filedialog.askopenfilename(title='選取私人 LIU.CIN')
        if b:
            try: path=build(Path(a),Path(b))
            except Exception as exc: messagebox.showerror('處理失敗',str(exc))
            else: messagebox.showinfo('完成','請保留鍵盤擴充並重新簽署。請勿公開此檔案。\n'+str(path))
