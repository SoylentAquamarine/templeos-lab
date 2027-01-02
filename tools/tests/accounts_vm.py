#!/usr/bin/env python3
"""The accounts' files and passwords (src/System/Accounts) in QEMU: python3 -B tools/tests/accounts_vm.py IMAGE [unit] [cut]

unit  Argon2id against OpenSSL's results; add, change, remove; what is refused; damaged, missing and newer files;
      waiting after wrong passwords. Then this program reads the files by itself, as a second opinion.
cut   every disk write of a few changes is replayed one by one: after each, the list of people must be whole, the old
      one or the new one, and everybody in it must have a password.
Nothing loads these sources at the start yet, so the test brings them along: IMAGE may be older than they are.
"""
import hashlib
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import bin_vm as bv, kern_vm as kv, slot_vm as sv  # noqa: E402

SALT = bytes(range(16))
# Password, KiB, rounds, size, result. Made with OpenSSL 4.1.1 (cryptography's Argon2id, one lane) and SALT
VECTORS = [
    ('x', 8, 1, 32, "B2858CD0D28ED8D564E64AB8C010885CF4AF11AC9A70E740166133D9D4D122C7"),
    ('password', 64, 2, 32, "716882821DF77BC6414358B07159FB63CA1C90BEAEB9D0CA0E43BD887DCF2CA9"),
    ('aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', 1027, 3, 32, "EE7EB1EB08B61FED36096AFDF7E73BE68A3F22ED6EB3297B52C2D77DA950C034"),
    ('CalicOS', 256, 4, 100, "446F73FC60B2D36FC06CE4A5D0BA61C0F57F87ECB131771C4C5ACE058E68D60CADB88569FC5241AB56AF172819A5BD1739CB7DB81918D606FD01B964DB6C6B86493AB76E13E8D8813EB9A5A3EC1A7B3459A2266822BBFE16F6D3D91471EBA71B330C2B91"),
    ('two thousand', 600, 1, 64, "682ABFD8411920DA2E5204BDDCC02E242A998F231C7D09019FE2505CFA44DE9EEEC7EB933A622CF04FC94409A66BCEC33B4EE80C1930A62F848BC5FE7A1C5C91"),
    ('correct horse', 19456, 2, 32, "D00B90C40F918CF889780D7D3A9EC3C2B1719DF87DC5E4D4D93EA6163DB04E17"),
]
LOAD = r'''
U0 Bring()
{//The sources, where they belong
  DirMk("C:/System/Accounts");
  Copy("C:/Home/AcA.HC","C:/System/Accounts/Argon2.HC");
  Copy("C:/Home/AcB.HC","C:/System/Accounts/Accounts.HC");
  Copy("C:/Home/AcC.HC","C:/System/Accounts/MakeAccounts.HC");
  Copy("C:/Home/AcD.HC","C:/System/Accounts/Who.HC");
  Copy("C:/Home/AcE.HC","C:/System/Accounts/Login.HC");
  Copy("C:/Home/AcF.HC","C:/System/Accounts/DevMode.HC");
}
Bring;;	//Two: the next line is read before the one in front of it has run
#include "C:/System/Accounts/MakeAccounts"
DirMk("C:/Home/AcT");
acct_dir="C:/Home/AcT";
acct_mark="C:/Home/AcT/Mark.TXT";
'''
UNIT = LOAD + r'''
#define HASH_X "9B43798FF6124B0C784902409FC8BA1D1E0026649D88FF77175C81959A111CA4"
U0 Vector(U8 *pass,I64 mem,I64 rounds,I64 size,U8 *want)
{
  U8 salt[16],out[128],hex[257];
  I64 i;
  F64 t0;
  for (i=0;i<16;i++) salt[i]=i;
  t0=tS;
  Check(Argon2id(pass,StrLen(pass),salt,16,mem,rounds,out,size),"Argon2id runs, %d KiB",mem);
  t0=tS-t0;
  for (i=0;i<size;i++) StrPrint(hex+2*i,"%02X",out[i]);
  Check(!StrCmp(hex,want),"its result is right, %d KiB, %d ms",mem,ToI64(t0*1000));
}
U8 *Path(U8 *name) {return MStrPrint("C:/Home/AcT/%s",name);}
U8 *Get(U8 *name)
{
  U8 *p=Path(name),*b=NULL;
  if (FileFind(p)) b=FileRead(p);
  Free(p);
  return b;
}
U0 Put(U8 *name,U8 *st)
{
  U8 *p=Path(name);
  FileWrite(p,st,StrLen(st));
  Free(p);
}
U0 Lose(U8 *name)
{
  U8 *p=Path(name);
  if (FileFind(p)) Del(p,FALSE,FALSE,FALSE);
  Free(p);
}
U0 Is(I64 got,I64 want,U8 *what)
{
  Check(got==want,what);
  if (got!=want) Say("     it gave %d (%s), not %d",got,AcctErr(got),want);
}
U0 ByHand(U8 *name,U8 *text)
{//As somebody with an editor
  U8 *st=MStrPrint("%ssum by-hand\n",text);
  Put(name,st);
  Free(st);
}
U0 Refused(U8 *text,U8 *what)
{//A list with something wrong in it, and no copy
  ByHand("users.txt",text);
  Lose("users.bak");
  Check(AcctState==ACCTS_DAMAGED,what);
}
U0 Names()
{
  Is(AcctAdd("","pass-1234567"),ACCTE_NAME,"no name");
  Is(AcctAdd("../etc","pass-1234567"),ACCTE_NAME,"a path as a name");
  Is(AcctAdd("Ann Lee","pass-1234567"),ACCTE_NAME,"a space in a name");
  Is(AcctAdd("1Ann","pass-1234567"),ACCTE_NAME,"a digit first");
  Is(AcctAdd("Ann\n","pass-1234567"),ACCTE_NAME,"a new line in a name");
  Is(AcctAdd("ABCDEFGHIJKLMNOPQRSTU","pass-1234567",0),ACCTE_NAME,"21 letters");
  Is(AcctAdd("Ann",""),ACCTE_PASS,"no password");
  Is(AcctAdd("Ann","a tab\tin it"),ACCTE_PASS,"a tab in a password");
  Is(AcctAdd("Ann","seven77"),ACCTE_PASS,"seven letters");
}
Bool (*g_disk)(U8 *buf,I64 blk,I64 cnt,Bool wr);
Bool g_no_read=FALSE,g_no_write=FALSE;
I64 g_failed=0;
CTask *g_me=Fs;
Bool Faulty(U8 *buf,I64 blk,I64 cnt,Bool wr)
{//The disk, but for this task it fails
  if (Fs==g_me && buf && (wr && g_no_write || !wr && g_no_read)) {
    g_failed++;
    return FALSE;
  }
  return (*g_disk)(buf,blk,cnt,wr);
}
U0 DiskErrors()
{
  CDrv *dv=Let2Drv('C');
  CBlkDev *bd=dv->bd;
  Say("a disk with errors");
  g_disk=bd->RAM_dsk;
  bd->RAM_dsk=&Faulty;
  g_no_read=TRUE;
  DskCacheInvalidate(dv);
  Is(AcctAdd("Evil","x-1234567",ACCTL_ADMIN),ACCTE_DAMAGED,"it can't be read: nobody begins anew");
  g_no_read=FALSE;
  Check(g_failed>0,"%d reads failed",g_failed);
  g_failed=0;
  g_no_write=TRUE;
  Is(AcctPass(1,"never kept"),ACCTE_WRITE,"it can't be written: says so");
  g_no_write=FALSE;
  bd->RAM_dsk=g_disk;
  bd->flags&=~BDF_FLUSH_FAILED;	//After a failed write nothing more is written, on purpose
  Check(g_failed>0,"%d writes failed",g_failed);
  Check(!acct_lock && !acct_task,"the lock is open");
  DskCacheInvalidate(dv);
  Is(AcctCheck("Steve","correct horse"),ACCTE_OK,"the old password still counts");
}
U0 Fresh(U8 *dir)
{//An empty folder of its own
  acct_dir=dir;
  DirMk(dir);
  acct_mark=MStrPrint("%s/Mark.TXT",dir);
}
U8 *FilesAs(U8 *name) {return MStrPrint("%s/%s",acct_dir,name);}
U0 PutAs(U8 *name,U8 *st) {FileWrite(FilesAs(name),st,StrLen(st));}
U0 LoseAs(U8 *name) {Del(FilesAs(name),FALSE,FALSE,FALSE);}
U8 *OneSecret(I64 num)
{
  return MStrPrint("secret %d argon2id 8 1 0 000102030405060708090A0B0C0D0E0F "
	HASH_X "\n",num);
}
U0 Review()
{//What the security review of 2 January 2027 found
  I64 i,ms,old=HashFind("AcctCheck",Fs->hash_table,HTT_FUN);
  U8 *st,*s2,*b;
  Say("found in the review");
  ExePutS("#include \"C:/System/Accounts/MakeAccounts\";");
  Check(HashFind("AcctCheck",Fs->hash_table,HTT_FUN)==old,"3: taken in twice, there is still one copy");

  Fresh("C:/Home/AcR1");
  Is(AcctAdd("Steve","one-1234567",ACCTL_ADMIN),ACCTE_OK,"1: an account");
  LoseAs("users.txt");
  LoseAs("users.bak");
  Check(AcctState==ACCTS_DAMAGED,"its list and the copy are lost: damaged");
  Is(AcctAdd("Evil","x-1234567",ACCTL_ADMIN),ACCTE_DAMAGED,"nobody begins anew");
  LoseAs("secrets.txt");
  LoseAs("secrets.bak");
  Check(AcctState==ACCTS_DAMAGED,"all four lost: the mark still says so");
  LoseAs("Mark.TXT");
  Check(AcctState==ACCTS_NONE,"without the mark there are none");
  PutAs("secrets.txt",MStrPrint("CalicOS secrets 1\n%ssum by-hand\n",OneSecret(1)));
  Check(AcctState==ACCTS_NONE,"one secret alone: an unfinished first account");
  PutAs("secrets.txt",MStrPrint("CalicOS secrets 1\n%ssum by-hand\n",OneSecret(2)));
  Check(AcctState==ACCTS_DAMAGED,"a secret of number 2 alone: a list was lost");

  Fresh("C:/Home/AcR2");
  AcctAdd("Steve","one-1234567",ACCTL_ADMIN);
  LoseAs("secrets.bak");
  DirMk(FilesAs("secrets.bak"));
  Is(AcctPass(1,"two-1234567"),ACCTE_COPY,"2: the copy can't be written or deleted: it is said");
  Is(AcctCheck("Steve","two-1234567"),ACCTE_OK,"and the new password counts");

  Fresh("C:/Home/AcR4");
  PutAs("users.txt","CalicOS users 1\nnext 90\nauto 2\nuser 1 administrator on A A\nuser 2 user off B B\nuser 3 administrator on C C\nsum by-hand\n");
  st=StrNew("CalicOS secrets 1\n");
  for (i=0;i<32;i++) {
    if (!i) s2=MStrPrint("%s%s",st,OneSecret(1));
    else s2=MStrPrint("%s%s",st,OneSecret(40+i));
    Free(st);
    st=s2;
  }
  PutAs("secrets.txt",MStrPrint("%ssum by-hand\n",st));
  Is(AcctCheck("A","x"),ACCTE_OK,"4: 32 secrets, and somebody without one");
  Is(AcctDel(1),ACCTE_LAST,"6: an administrator without a password isn't one who is left");
  Is(AcctPass(3,"three-1234567"),ACCTE_OK,"4: a password for who had none");
  Is(AcctCheck("C","three-1234567"),ACCTE_OK,"is right");
  Is(AcctDel(1),ACCTE_OK,"6: now the first can go");
  b=AcctGet;
  Check(!b(CAccts *)->auto,"14: nobody who is switched off logs in by itself");
  AcctFree(b);

  for (i=0;i<6;i++) AcctCheck("C","no-1234567");
  Is(AcctCheck("C","three-1234567",,&ms),ACCTE_WAIT,"5: a wait");
  Is(AcctPass(3,"four-1234567"),ACCTE_OK,"a new password");
  Is(AcctCheck("C","four-1234567"),ACCTE_OK,"ends it");

  PutAs("users.txt","CalicOS users 1\r\nnext 90\r\nauto 0\r\nuser 3 administrator on \x05" "Cleo C\r\nsum by-hand");
  Is(AcctCheck("Cleo","four-1234567"),ACCTE_OK,"7: saved by an editor, with its cursor, \\r and no end of the last line");

  Check(!AcctPut1("users.txt","x"),"9: nobody writes who hasn't got the lock");
  Is(AcctCheck("Cleo","four-1234567"),ACCTE_OK,"nothing was written");

  st=CAlloc(70000);
  StrCpy(st,"CalicOS users 1\nnext 90\nauto 0\nuser 3 administrator on C C\n");
  while (StrLen(st)<65420) CatPrint(st,"color blueblueblueblueblueblueblueblueblue\n");
  CatPrint(st,"sum by-hand\n");
  PutAs("users.txt",st);
  Is(AcctCheck("C","four-1234567"),ACCTE_OK,"11: a list that is nearly too long");
  Is(AcctAdd("Dora","d-1234567"),ACCTE_WRITE,"one more line doesn't fit");
  Is(AcctCheck("C","four-1234567"),ACCTE_OK,"and everybody else still gets in");
  Check(!acct_lock && !acct_task,"the lock is open");
}
U0 Limits()
{
  U8 out[32],*s="0123456789ABCDEF";
  Check(!Argon2id("x",-1,s,16,8,1,out,32) && !Argon2id("x",0x100000000,s,16,8,1,out,32) &&
	!Argon2id("x",1,s,-1,8,1,out,32) && !Argon2id("x",1,s,0x100000000,8,1,out,32),"lengths that don't fit in 32 bits are refused");
  Check(!Argon2id("x",1,s,16,7,1,out,32) && !Argon2id("x",1,s,16,A2_MEM_MAX+1,1,out,32) && !Argon2id("x",1,s,16,8,0,out,32) &&
	!Argon2id("x",1,s,16,8,1,out,3) && !Argon2id("x",1,s,16,8,1,out,1025),"so are wrong memory, rounds and sizes");
  Check(Argon2id("",0,s,0,8,1,out,32),"nothing at all has a length too");
}
U0 Main()
{
  I64 n,m,i,ms;
  U8 *u,*s,*st,*old,big[140];
  CAccts *c;
  F64 t0;
VECTORS
  Limits;
  Check(AcctState==ACCTS_NONE,"no files: no accounts");
  Is(AcctCheck("Steve","x-1234567"),ACCTE_NONE,"nobody can log in where there are no accounts");
  Is(AcctDel(1),ACCTE_NONE,"and nobody can be removed");
  Names;
  Is(AcctAdd("Ann","pass-1234567",ACCTL_USER),ACCTE_FIRST,"the first must be an administrator");
  Check(AcctState==ACCTS_NONE,"all that wrote nothing");
  Is(AcctAdd("Steve","correct horse",ACCTL_ADMIN,&n),ACCTE_OK,"the first administrator");
  Check(n==1,"has number %d",n);
  Is(AcctAdd("steve","other-1234567"),ACCTE_TAKEN,"the same name in small letters");
  Is(AcctAdd("Ann","battery staple",ACCTL_USER,&m),ACCTE_OK,"a user");
  Check(m==2,"has number %d",m);
  Is(AcctAdd("Guest1","x-1234567",ACCTL_GUEST),ACCTE_LEVEL,"no guests yet");
  t0=tS;
  Is(AcctCheck("STEVE","correct horse",&n),ACCTE_OK,"the right password");
  Say("     it took %d ms",ToI64((tS-t0)*1000));
  Check(n==1,"and it says who: %d",n);
  Is(AcctCheck("Steve","Correct horse",&n),ACCTE_WRONG,"a wrong password");
  Check(!n,"and it doesn't say who");
  Is(AcctCheck("Nobody","x-1234567"),ACCTE_WRONG,"a name that isn't there");
  Is(AcctCheck("Ann","correct horse"),ACCTE_WRONG,"somebody else's password");
  Is(AcctCheck("Steve","correct horse"),ACCTE_OK,"right again");
  for (i=0;i<129;i++) big[i]='p';
  big[129]=0;
  Is(AcctPass(2,big),ACCTE_PASS,"129 letters are too many");
  big[128]=0;
  Is(AcctPass(2,big),ACCTE_OK,"128 are not");
  Is(AcctCheck("Ann",big),ACCTE_OK,"and they are right");
  big[127]=0;
  Is(AcctCheck("Ann",big),ACCTE_WRONG,"the last letter counts");
  Is(AcctPass(2,"battery staple"),ACCTE_OK,"a new password");

  Say("the last administrator");
  Is(AcctDel(1),ACCTE_LAST,"can't be removed");
  Is(AcctLevel(1,ACCTL_USER),ACCTE_LAST,"can't be made a user");
  Is(AcctOn(1,FALSE),ACCTE_LAST,"can't be switched off");
  Is(AcctOn(2,FALSE),ACCTE_OK,"a user can");
  Is(AcctCheck("Ann","battery staple",&n),ACCTE_OFF,"who is switched off doesn't get in");
  Check(!n,"not even as a number");
  Is(AcctAuto(2),ACCTE_OFF,"nor by itself");
  Is(AcctOn(2,TRUE),ACCTE_OK,"on again");
  Is(AcctAuto(2),ACCTE_OK,"logs in by itself");
  Is(AcctAuto(7),ACCTE_WHO,"somebody who isn't there can't");
  c=AcctGet;
  Check(c->auto==2 && c->num==2 && !c->secrets && !c->s[0].mem,"the list for a window has no secrets in it");
  AcctFree(c);
  Is(AcctName(2,"Anna"),ACCTE_OK,"another name");
  Is(AcctName(2,"Steve"),ACCTE_TAKEN,"not one that is taken");
  Is(AcctAdd("Ann","x-1234567"),ACCTE_TAKEN,"her old folder isn't given to somebody else");
  Is(AcctCheck("Anna","battery staple",&n),ACCTE_OK,"the password stays");
  Is(AcctLevel(2,ACCTL_ADMIN),ACCTE_OK,"a second administrator");
  Is(AcctLevel(1,ACCTL_USER),ACCTE_OK,"now the first can be a user");
  Is(AcctLevel(1,ACCTL_ADMIN),ACCTE_OK,"and back");
  Is(AcctDel(2),ACCTE_OK,"removed");
  c=AcctGet;
  Check(c->num==1 && !c->auto && c->next==3,"one left, nobody logs in by itself, the next number is %d",c->next);
  AcctFree(c);
  Is(AcctAdd("Ann","second Ann",ACCTL_USER,&n),ACCTE_OK,"a new Ann");
  Check(n==3,"has a number of her own: %d",n);
  s=Get("secrets.txt");
  Check(!StrMatch("secret 2 ",s) && StrMatch("secret 3 ",s),"the old one's secret is gone");
  Check(!StrMatch("second",s) && !StrMatch("horse",s),"no password is in the file");
  Free(s);

  Say("waiting");
  for (i=0;i<3;i++) Is(AcctCheck("Ann","no-1234567"),ACCTE_WRONG,"wrong");
  Is(AcctCheck("Ann","second Ann",,&ms),ACCTE_WAIT,"then even the right one has to wait");
  Check(0<ms<=2000,"at most 2 seconds: %d ms",ms);
  Is(AcctCheck("Steve","correct horse"),ACCTE_OK,"nobody else has to");
  Sleep(ms+50);
  Is(AcctCheck("Ann","no-1234567"),ACCTE_WRONG,"wrong once more");
  Is(AcctCheck("Ann","second Ann",,&ms),ACCTE_WAIT,"a longer wait");
  Check(2000<ms<=4000,"at most 4 seconds: %d ms",ms);
  s=Get("secrets.txt");
  Check(StrMatch("secret 3 argon2id 19456 2 4 ",s)!=NULL,"the file counts along, so a restart doesn't help");
  Free(s);
  Check(AcctWaitMs(3)==2000 && AcctWaitMs(10)==256000 && AcctWaitMs(11)==300000 && AcctWaitMs(999999)==300000,"never longer than 5 minutes");
  Sleep(ms+50);
  Is(AcctCheck("Ann","second Ann"),ACCTE_OK,"after it she gets in");
  Is(AcctCheck("Ann","no-1234567"),ACCTE_WRONG,"and the count begins anew");
  Is(AcctCheck("Ann","second Ann"),ACCTE_OK,"without a wait");

  Say("damage");
  u=Get("users.txt");
  old=Get("users.bak");
  Check(!StrCmp(u,old),"the copy is the same");
  Free(old);
  st=StrNew(u);
  st[StrLen(st)/2]^=1;
  Put("users.txt",st);
  Check(AcctState==ACCTS_OK,"one letter changed: the copy is used");
  Put("users.bak",st);
  Check(AcctState==ACCTS_DAMAGED,"both changed: damaged, not without accounts");
  Is(AcctCheck("Steve","correct horse"),ACCTE_DAMAGED,"nobody gets in by that");
  Is(AcctAdd("Evil","x-1234567",ACCTL_ADMIN),ACCTE_DAMAGED,"and nobody can make a new administrator");
  Is(AcctMend,ACCTE_DAMAGED,"nor can it be mended");
  Put("users.bak",u);
  Is(AcctMend,ACCTE_OK,"with one good copy it can");
  old=Get("users.txt");
  Check(!StrCmp(u,old),"as it was");
  Free(old);
  for (i=0;i<StrLen(u);i++) {
    StrCpy(st,u);
    st[i]=0;
    if (i) Put("users.txt",st);
    Lose("users.bak");
    if (i && AcctState!=ACCTS_DAMAGED) Check(FALSE,"cut off after %d letters",i);
  }
  Say("ok   cut off anywhere, it is damaged");
  Lose("users.txt");
  Put("users.bak",u);
  Check(AcctState==ACCTS_OK,"the file is gone, the copy is there");
  AcctMend;
  s=Get("secrets.txt");
  Lose("secrets.txt");
  Is(AcctCheck("Steve","correct horse"),ACCTE_OK,"the same for the secrets");
  Lose("secrets.bak");
  Check(AcctState==ACCTS_DAMAGED,"no secrets at all: damaged");
  Put("secrets.bak",s);
  AcctMend;
  Free(st);

  Say("what is refused in a list");
  Refused("CalicOS users 1\nnext 2\nauto 0\nuser 1 user on A A\n","no administrator");
  Refused("CalicOS users 1\nnext 2\nauto 0\nuser 1 administrator off A A\n","only one who is off");
  Refused("CalicOS users 1\nnext 3\nauto 0\nuser 1 administrator on A A\nuser 1 user on B B\n","a number twice");
  Refused("CalicOS users 1\nnext 3\nauto 0\nuser 1 administrator on A A\nuser 2 user on a B\n","a name twice");
  Refused("CalicOS users 1\nnext 3\nauto 0\nuser 1 administrator on A A\nuser 2 user on B a\n","a folder twice");
  Refused("CalicOS users 1\nnext 2\nauto 0\nuser 1 administrator on A ../etc\n","a folder elsewhere");
  Refused("CalicOS users 1\nnext 2\nauto 0\nuser 1 king on A A\n","an unknown level");
  Refused("CalicOS users 1\nauto 0\nuser 1 administrator on A A\n","no next number");
  Refused("CalicOS users 1\nnext 2\nauto 0\nuser 99999999999999999999 administrator on A A\n","a number that is too long");
  Refused("Something else\n","another file");
  ByHand("users.txt","CalicOS users 2\nwhatever\n");
  Check(AcctState==ACCTS_NEWER,"a newer form is said to be one");
  Is(AcctAdd("Bob","x-1234567"),ACCTE_NEWER,"and is left alone");
  ByHand("users.txt","CalicOS users 1\nnext 2\nauto 0\ncolor blue\nuser 1 administrator on Steve Steve picture=7\n");
  Is(AcctCheck("Steve","correct horse"),ACCTE_OK,"repaired by hand");
  Is(AcctAdd("Bob","bobs-1234567",ACCTL_USER,&n),ACCTE_OK,"and changed after that");
  Check(n==4,"the secrets know that 3 was given out: %d",n);
  old=Get("users.txt");
  Check(StrMatch("Steve Steve picture=7\n",old) && StrMatch("color blue\n",old) && !StrMatch("by-hand",old),
	"what a newer system wrote is kept, and there is a real checksum again");
  Free(old);
  Free(u);
  Free(s);

  Say("no room");
  for (i=3;i<=32;i++) {
    st=MStrPrint("P%d",i);
    n=AcctAdd(st,"x-1234567");
    if (n) Is(n,ACCTE_OK,st);
    Free(st);
  }
  Is(AcctAdd("P33","x-1234567"),ACCTE_FULL,"32 people, not 33");
  Is(AcctCheck("P32","x-1234567"),ACCTE_OK,"the last one gets in");

  Say("a disk that can't be written");
  DirMk("C:/Home/AcT2");
  DirMk("C:/Home/AcT2/secrets.txt");	//A folder is in the way
  acct_dir="C:/Home/AcT2";
  acct_mark="C:/Home/AcT2/Mark.TXT";
  Is(AcctAdd("Steve","x-1234567",ACCTL_ADMIN),ACCTE_WRITE,"says so");
  Check(AcctState==ACCTS_NONE,"and there is no half account");
  acct_dir="Q:/etc";
  Check(AcctState==ACCTS_DAMAGED,"a disk that can't be read: damaged, not without accounts");
  Is(AcctAdd("Steve","x-1234567",ACCTL_ADMIN),ACCTE_DAMAGED,"and nobody begins anew there");
  acct_dir="C:/Home/AcT";
  acct_mark="C:/Home/AcT/Mark.TXT";
  Check(!acct_lock && !acct_task,"the lock is open");
  DiskErrors;
  Review;
}
'''
CUT = LOAD + r'''
U0 Mark(U8 *name) {FileWrite(name,"x",1);}
Mark("C:/Home/AcT/ACREADY.TXT");
AcctAdd("Steve","one-1234567",ACCTL_ADMIN);
AcctAdd("Ann","two-1234567");
AcctPass(2,"three-1234567");
AcctName(2,"Anna");
AcctCheck("Anna","wrong-1234567");
AcctDel(2);
Mark("C:/Home/AcT/ACDONE.TXT");
Mark("C:/Logs/BINTEND.TXT");
'''


def sources():
    d = ROOT / "src/System/Accounts"
    return {"Home/AcA.HC": (d / "Argon2.HC").read_bytes(), "Home/AcB.HC": (d / "Accounts.HC").read_bytes(),
            "Home/AcC.HC": (d / "MakeAccounts.HC").read_bytes(), "Home/AcD.HC": (d / "Who.HC").read_bytes(),
            "Home/AcE.HC": (d / "Login.HC").read_bytes(), "Home/AcF.HC": (d / "DevMode.HC").read_bytes()}


def read(c, name):
    """The lines of a file with a right checksum, or None."""
    data = sv.run("mtype", "-i", c, f"::/Home/AcT/{name}", ok=False)
    at = data.rfind(b"sum ")
    if at < 0 or data[at:] != b"sum %s\n" % hashlib.sha256(data[:at]).hexdigest().upper().encode():
        return None
    return data[:at].decode("ascii").split("\n")[:-1]


def people(c, name):
    lines = read(c, name)
    return lines and {m[1]: m[2] for m in (re.match(r"user (\d+) \w+ on (\S+)", x) for x in lines) if m}


def secrets(c, name):
    lines = read(c, name)
    return lines and {x.split()[1]: x.split() for x in lines if x.startswith("secret ")}


def unit(image):
    calls = "\n".join(f'  Vector("{p}",{m},{t},{n},"{h}");' for p, m, t, n, h in VECTORS)
    kv.PARTS["accounts"] = (420, UNIT.replace("VECTORS", calls))
    kv.FILES["accounts"] = sources()
    bad = kv.part(image, "accounts", True)
    raw = ROOT / f"build/kern-{image.stem}-accounts/d.raw"
    c = f"{raw}@@{sv.C*512}"
    for line in sv.run("mtype", "-i", c, "::/Logs/System.log", ok=False).decode("latin-1").split("\n"):
        if "Compile error" in line:
            print("  " + line[:300])
    who, lines = people(c, "users.txt"), secrets(c, "secrets.txt")
    good = bool(who and lines) and len(who) == 32 and who["1"] == "Steve" and set(who) == set(lines)
    print("  ok   this program reads 32 people and their secrets" if good else f"  FAIL read from here: {who} {lines and list(lines)}")
    bad += not good
    try:
        from cryptography.hazmat.primitives.kdf.argon2 import Argon2id
    except ImportError:
        print("  not tested: a password checked from here (no Argon2id in this Python)")
    else:
        if good:
            s = lines["1"]
            k = Argon2id(salt=bytes.fromhex(s[6]), length=32, iterations=int(s[4]), lanes=1, memory_cost=int(s[3])).derive(b"correct horse")
            same = hashlib.blake2b(b"CalicOS login 1" + k, digest_size=32).hexdigest().upper() == s[7]
            print("  ok   the password is right from here too" if same else "  FAIL the password isn't right from here")
            bad += not same
    if not bad:
        raw.unlink()
    return bad


def cut(image):
    folder = ROOT / "build/accounts-cut"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    raw = folder / "disk.raw"
    sv.tagged(image, raw)
    c = f"{raw}@@{sv.C*512}"
    once = sv.run("mtype", "-i", c, "::/System/StartUp/Once.HC")
    assert once.count(kv.HOOK) == 1
    for name, data in {**sources(), "Home/Cut.HC": CUT.encode(),
                       "System/StartUp/Once.HC": once.replace(kv.HOOK, b'User("#include \\"::/Home/Cut\\";\\n");\n' + kv.HOOK)}.items():
        sv.run("mcopy", "-o", "-i", c, "-", "::/" + name, data=data)
    log, entries = bv.record(raw, folder)
    ready = done = False
    bad, writes, seen = 0, 0, []
    with log.open("rb") as source, raw.open("r+b", buffering=0) as disk:
        for entry in entries:
            if not entry.write or done:
                continue
            source.seek(entry.offset)
            data = source.read(entry.blocks*512)
            disk.seek(entry.sector*512)
            disk.write(data)
            ready |= b"ACREADY TXT" in data
            done = b"ACDONE  TXT" in data
            if not ready:
                continue
            writes += 1
            who = people(c, "users.txt")
            have = who or people(c, "users.bak")
            lines = secrets(c, "secrets.txt") or secrets(c, "secrets.bak")
            if seen and seen[-1] and not have:
                bad += 1
                print(f"  FAIL write {writes}: no list of people")
            elif have and not set(have) <= set(lines or {}):
                bad += 1
                print(f"  FAIL write {writes}: {have} but secrets for {list(lines or {})}")
            if not seen or have != seen[-1]:
                seen.append(have)
    steps = [None, {"1": "Steve"}, {"1": "Steve", "2": "Ann"}, {"1": "Steve", "2": "Anna"}, {"1": "Steve"}]
    print("cut:")
    if not done or [x or None for x in seen] != steps:
        bad += 1
        print(f"  FAIL the lists, one after the other: {seen}")
    else:
        print(f"  ok   after each of {writes} writes: the old list or the new one, whole, and a password for everybody")
    part = folder / "part"
    with raw.open("rb") as f, part.open("wb") as out:
        f.seek(sv.C*512)
        out.write(f.read(307200*512))
    check = subprocess.run(["fsck.fat", "-n", part], capture_output=True, text=True).stdout
    lost = [x for x in check.split("\n") if "eclaimed" in x or "unused" in x or "orphan" in x]
    print("  FAIL " + "; ".join(lost) if lost else "  ok   fsck.fat finds no lost space")
    bad += bool(lost)
    if not bad:
        shutil.rmtree(folder)
    return bad


def main():
    image, which = Path(sys.argv[1]).resolve(), sys.argv[2:] or ["unit", "cut"]
    bad = sum({"unit": unit, "cut": cut}[name](image) for name in which)
    print(f"FAILED: {bad}" if bad else "PASSED")
    return int(bool(bad))


if __name__ == "__main__":
    sys.exit(main())
