//DevMode.HC - the one switch for development mode (docs/PROTECTION.md, "Development mode"). On: nobody is asked for a
//password at the start. It is a file, and only these very bytes in it mean on: a file that isn't there, is damaged or can't
//be read means off. Programs in ring 3 can't write in ::/etc, whatever somebody allows them.
//tools/release_check.py looks for the file in every image that other people get. So the whole line stands nowhere in here
#define DEV_FILE	"::/etc/Developer.TXT"
#define DEV_LINE	"CalicOS development mode 1: %s\n"

public Bool DevMode()
{
  U8 *want=MStrPrint(DEV_LINE,"on"),*buf=NULL;
  I64 size=0;
  Bool res=FALSE;
  try {
    if (FileFind(DEV_FILE,,FUF_JUST_FILES) && (buf=FileRead(DEV_FILE,&size)))
      if (size==StrLen(want)) res=!MemCmp(buf,want,size);
  } catch {
    Fs->catch_except=TRUE;
    res=FALSE;
  }
  Free(buf);
  Free(want);
  return res;
}

public Bool DevModePut(Bool on)
{//TRUE: it is now as asked for
  U8 *st;
  try {
    if (on) {
      st=MStrPrint(DEV_LINE,"on");
      FileWrite(DEV_FILE,st,StrLen(st));
      Free(st);
    } else if (FileFind(DEV_FILE)) Del(DEV_FILE);
  } catch
    Fs->catch_except=TRUE;
  LogPut(LP_PERMISSION,LL_WARNING,"Accounts: development mode is %z",DevMode,"off\0on\0");
  return DevMode==on;
}
;
