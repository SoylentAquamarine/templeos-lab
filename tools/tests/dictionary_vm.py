#!/usr/bin/env python3
"""The dictionary: python3 -B tools/tests/dictionary_vm.py build/calicos-REV.raw [--keep]

In QEMU: ACDictGen.HC makes both files again, byte for byte. Each word is looked up and completed, an unknown
one gets its sentence, the three examples find words, and big old files in the other system and on D: are
replaced. About 1 minute.
"""
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import attic, slot_vm as sv  # noqa: E402

SRC = ROOT / "src/System/Adam/AutoComplete"
RUN = r'''
CDoc *dt_out=DocNew("::/Logs/Dict.TXT");
U0 DtSay(Bool ok,U8 *what,U8 *name="")
{
  if (ok) DocPrint(dt_out,"ok %s %s\n",what,name);
  else DocPrint(dt_out,"no %s %s\n",what,name);
  DocWrite(dt_out);
}
Bool DtSame(U8 *a,U8 *b)
{
  I64 n,m;
  U8 *x=FileRead(a,&n),*y=FileRead(b,&m);
  Bool res=x && y && n==m && !MemCmp(x,y,n);
  Free(x);
  Free(y);
  return res;
}
Bool DtHas(CTask *w,U8 *what)
{//Is it in the window's text?
  CDocEntry *e;
  CDoc *d=DocPut(w);
  Bool res=FALSE;
  DocLock(d);
  for (e=d->head.next;e!=d && !res;e=e->next)
    if (e->type_u8==DOCT_TEXT && e->tag && StrFind(what,e->tag)) res=TRUE;
  DocUnlock(d);
  return res;
}
U0 DtWords()
{
  U8 *words="apple\0bridge\0cat\0garden\0island\0lantern\0music\0river\0star\0window\0",*w,*st,*def,part[32];
  I64 i;
  DtSay(acd.num_words==10,"ten words");
  for (w=words;*w;w+=StrLen(w)+1) {
    st=ACDDefsGet(w);
    def=ACDDefGet(w);
    DtSay(st && def && StrLen(def)>20 && !ACDDefGet(w,2),"meaning",w);
    StrCpy(part,w);
    part[2]=0;
    st=ACDWordPtAt(part);
    DtSay(*st==ACD_WORD_CHAR && !StrCmp(st+1,w),"completes",w);
  }
  st=ACDWordPtAt("zebra");
  DtSay(*st==ACD_WORD_CHAR,"completes nothing wrong");
  DtSay(!ACDDefsGet("zebra") && !ACDDefGet("zebra"),"no meaning for an unknown word");
  ACDDefsPut(dt_out,"zebra");
  ACDDefsPut(dt_out,"lantern");
  DocPrint(dt_out,"memory %d %d\n",MSize2(acd.word_lst),AutoCompleteSize);
  DocWrite(dt_out);
}
U0 DtAgain()
{//The generator that comes with it makes what is there
  Copy(ACD_DEF_FILENAME,"::/Home/Defs.BIN");
  Copy(ACD_WORD_FILENAME,"::/Home/Words.BIN.Z");
  Del(ACD_DEF_FILENAME);
  Del(ACD_WORD_FILENAME);
  ExeFile("::/System/Adam/AutoComplete/ACDictGen");
  Cd("::/");
  DtSay(DtSame(ACD_DEF_FILENAME,"::/Home/Defs.BIN"),"generator","meanings");
  DtSay(DtSame(ACD_WORD_FILENAME,"::/Home/Words.BIN.Z"),"generator","words");
}
U0 DtOld()
{
  U8 *big=CAlloc(0x20000),*dirs="C:/SystemB\0D:/System\0",*dir,*st;
  for (dir=dirs;*dir;dir+=StrLen(dir)+1) {
    st=MStrPrint("%s/Adam/AutoComplete",dir);
    DirMk(dir);
    DirMk("C:/SystemB/Adam");
    DirMk(st);
    Free(st);
    st=MStrPrint("%s/Adam/AutoComplete/ACDefs.DATA",dir);
    FileWrite(st,big,0x20000);
    Free(st);
  }
  FileWrite("C:/SystemB/Adam/AutoComplete/ACDefs.DATA.Z",big,100);
  for (dir=big;dir<big+0x20000;dir++) *dir=RandU16;	//So that it stays big packed
  FileWrite("C:/SystemB/Adam/AutoComplete/ACWords.DATA.Z",big,0x20000);
  ACInit;
  for (dir=dirs;*dir;dir+=StrLen(dir)+1) {
    st=MStrPrint("%s/Adam/AutoComplete/ACDefs.DATA",dir);
    DtSay(DtSame(st,ACD_DEF_FILENAME),"old meanings replaced",st);
    Free(st);
  }
  DtSay(!FileFind("C:/SystemB/Adam/AutoComplete/ACDefs.DATA.Z"),"old packed copy gone");
  DtSay(DtSame("C:/SystemB/Adam/AutoComplete/ACWords.DATA.Z",ACD_WORD_FILENAME),"old words replaced");
  DtSay(!FileFind("D:/System/Adam/AutoComplete/ACWords.DATA") &&
	DtSame("D:/System/Adam/AutoComplete/ACWords.DATA.Z",ACD_WORD_FILENAME),"rescue copy's words are ours");
}
U0 DtExample(U8 *name,U8 *typed,U8 *want)
{
  CTask *w=User;
  U8 *st=MStrPrint("#include \"::/Programs/Examples/%s\";\n",name);
  XTalkWait(w,st);
  if (*typed) XTalkWait(w,typed);
  Sleep(1500);
  DtSay(DtHas(w,want),"example",name);
  DeathWait(&w,TRUE);
  Free(st);
}
U0 DtTest()
{
  while (!desktop_drawn || Bt(&ac.flags,ACf_INIT_IN_PROGRESS)) Sleep(500);
  Sleep(3000);
  DtAgain;
  ACInit;
  DtWords;
  DtExample("PhoneNumWords","27753\n\n","apple");
  DtExample("SuggestSpelling","lanturn\n\n","lantern");
  DtExample("SuggestSpelling","qqqq\n\n","No word in the dictionary is like that one.");
  DtExample("WordSearch","","lantern");
  DtOld;
  DocPrint(dt_out,"END\n");
  DocWrite(dt_out);
}
Spawn(&DtTest,NULL,"DictTest",,adam_task);
'''


def main():
    args = [a for a in sys.argv[1:] if a != "--keep"]
    image = Path(args[0]).resolve()
    folder = ROOT / "build/dictionary"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    raw = folder / "d.raw"
    sv.tagged(image, raw)
    c = f"{raw}@@{sv.C*512}"
    once = sv.run("mtype", "-i", c, "::/System/StartUp/Once.HC")
    if once.count(sv.MARK) != 1:
        raise RuntimeError("Once.HC has changed: no place for the test")
    sv.run("mcopy", "-o", "-i", c, "-", "::/System/StartUp/Once.HC",
           data=once.replace(sv.MARK, b'Adam("#include \\"::/Home/Dt\\";");\n' + sv.MARK))
    sv.run("mcopy", "-o", "-i", c, "-", "::/Home/Dt.HC", data=RUN.encode("latin-1"))
    attic.put(c, ["PhoneNumWords.HC", "SuggestSpelling.HC", "WordSearch.HC"])
    said = lambda: sv.run("mtype", "-i", c, "::/Logs/Dict.TXT", ok=False).decode("latin-1")  # noqa: E731
    sv.start(raw, folder, 240, lambda s, w: "\nEND" in said())
    text = said()
    print(text)
    bad = [line for line in text.splitlines() if line.startswith("no ")]
    for name in ("ACDefs.DATA", "ACWords.DATA"):
        if len((SRC / name).read_bytes()) > 4096:
            bad.append(name + " is big")
    if "isn't in the dictionary" not in text:
        bad.append("no sentence for an unknown word")
    if "END" not in text:
        bad.append("it didn't finish")
    for line in bad:
        print("FAIL", line)
    print("FAILED" if bad else "all passed")
    if not bad and "--keep" not in sys.argv:
        shutil.rmtree(folder)
    return int(bool(bad))


if __name__ == "__main__":
    sys.exit(main())
