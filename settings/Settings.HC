#help_index "Settings"
//Settings.HC - the Settings folder: one place with an icon for everything you can set.
//
//  Settings;		//Double-click an icon. ESC closes.
//
//HOW TO ADD AN ICON: call SettingAdd(). Parts of the system add their own icon when they are
//loaded, so an icon is there only if the thing behind it is.
//
//SAVED VALUES are plain numbers in C:/Home/Settings.TXT, one "name=number" on each line. The file
//is read as text and never run. SetNum("volume",100) reads one, SetNumPut("volume",80) saves one.

#define SETTINGS_FILE	"C:/Home/Settings.TXT"
#define SET_ICON_MAX	24
#define SET_VAL_MAX	32

CIcon set_icons[SET_ICON_MAX];
I64 set_icon_num=0;

public U0 SettingAdd(U8 *name,U8 *info,U0 (*pic)(CDC *dc,I64 x,I64 y,I64 data),
	U0 (*open)(I64 data),U0 (*status)(U8 *st,I64 data)=NULL,I64 data=0)
{//Add an icon. One with the same name is replaced, so a file can be loaded twice.
  I64 i;
  for (i=0;i<set_icon_num;i++)
    if (!StrCmp(set_icons[i].name,name))
      break;
  if (i==SET_ICON_MAX)
    return;
  set_icons[i].name=name;
  set_icons[i].info=info;
  set_icons[i].pic=pic;
  set_icons[i].open=open;
  set_icons[i].status=status;
  set_icons[i].data=data;
  if (i==set_icon_num)
    set_icon_num++;
}

public U0 Settings()
{//"About" goes last, whatever was added after it.
  CIconWin w;
  I64 i,pass;
  MemSet(&w,0,sizeof(CIconWin));
  w.title="Settings";
  w.icons=CAlloc(sizeof(CIcon)*SET_ICON_MAX);
  for (pass=0;pass<2;pass++)
    for (i=0;i<set_icon_num;i++)
      if ((!StrCmp(set_icons[i].name,"About"))==pass)
	MemCpy(&w.icons[w.num++],&set_icons[i],sizeof(CIcon));
  IconWinRun(&w);
  Free(w.icons);
}

//================================ Saved values

class CSetVal
{
  U8	name[16];
  I64	val;
};

CSetVal set_vals[SET_VAL_MAX];
I64 set_val_num=0;

U0 SetNumKeep(U8 *name,I64 val)
{
  I64 i;
  for (i=0;i<set_val_num;i++)
    if (!StrCmp(set_vals[i].name,name))
      break;
  if (i==SET_VAL_MAX || StrLen(name)>15)
    return;
  StrCpy(set_vals[i].name,name);
  set_vals[i].val=val;
  if (i==set_val_num)
    set_val_num++;
}

public I64 SetNum(U8 *name,I64 dft,I64 lo=I64_MIN,I64 hi=I64_MAX)
{//A saved value, or dft if there is none or it is outside lo to hi.
  I64 i;
  for (i=0;i<set_val_num;i++)
    if (!StrCmp(set_vals[i].name,name)) {
      if (lo<=set_vals[i].val<=hi)
	return set_vals[i].val;
      return dft;
    }
  return dft;
}

public U0 SetNumPut(U8 *name,I64 val)
{//Change a value and save them all.
  U8 *st=StrNew(""),*st2;
  I64 i;
  SetNumKeep(name,val);
  for (i=0;i<set_val_num;i++) {
    st2=MStrPrint("%s%s=%d\n",st,set_vals[i].name,set_vals[i].val);
    Free(st);
    st=st2;
  }
  FileWrite(SETTINGS_FILE,st,StrLen(st));
  Free(st);
}

U0 SetNumLoad()
{//Lines that don't look like name=number are skipped.
  U8 *file,*ptr,name[16];
  I64 n,val;
  Bool minus;
  set_val_num=0;
  if (!FileFind(SETTINGS_FILE) || !(file=FileRead(SETTINGS_FILE)))
    return;
  ptr=file;
  while (*ptr) {
    n=0;
    while (n<15 && ('a'<=*ptr<='z' || '0'<=*ptr<='9' || *ptr=='_'))
      name[n++]=*ptr++;
    name[n]=0;
    if (n && *ptr=='=') {
      ptr++;
      minus=*ptr=='-';
      if (minus)
	ptr++;
      if ('0'<=*ptr<='9') {
	val=0;
	for (n=0;n<9 && '0'<=*ptr<='9';n++)
	  val=val*10+*ptr++-'0';
	if (minus)
	  val=-val;
	SetNumKeep(name,val);
      }
    }
    while (*ptr && *ptr!='\n')
      ptr++;
    if (*ptr)
      ptr++;
  }
  Free(file);
}
SetNumLoad;

//================================ Menus

public CDoc *SetMenu(U8 *title,U8 *fmt,...)
{//Begin a small menu. "Close" is first and marked, because in TempleOS ESC chooses the marked
//line. Then add lines with DocPrint() and call SetMenuRun().
  U8 *st=StrPrintJoin(NULL,fmt,argc,argv);
  CDoc *doc=DocNew;
  DocPrint(doc,"$$PURPLE$$%s$$FG$$\n\n%s\n$$MU,\"Close\",LE=0$$\n",title,st);
  Free(st);
  return doc;
}

public I64 SetMenuRun(CDoc *doc)
{//Show it. Returns the chosen LE number, 0 for Close.
  I64 res;
  DocPrint(doc,"\nClick, or arrows and SPACE.\n");
  res=PopUpMenu(doc);
  DocDel(doc);
  if (res<0)				//SHIFT-ESC
    return 0;
  return res;
}
