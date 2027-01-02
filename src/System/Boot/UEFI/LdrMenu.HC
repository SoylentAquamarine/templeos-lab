// CalicOS loader: the start menu, drawn on the start-up picture's background so
// that nothing flashes when the picture follows. Arrow keys and Enter, or a
// number. Without a screen it can draw on: the plain text menu in LdrText.HC.
#define MENU_N          6
#define MENU_PAPER      0xFFF6E7 //The picture's background
#define MENU_INK        0x2B2B2E
#define MENU_SOFT       0x7A7068
#define MENU_ORANGE     0xF0A050
#define SCAN_UP         1
#define SCAN_DOWN       2

CHAR16 *LdrMenuName(U64i i)
{
  if (i==1)
    return L"1  Start CalicOS";
  if (i==2)
    return L"2  Command Prompt";
  if (i==3)
    return L"3  Safe mode";
  if (i==4)
    return L"4  Safe mode, C Shell";
  if (i==5)
    return L"5  Simple screen";
  return L"6  Safe mode, simple screen";
}

CHAR16 *LdrMenuHelp(U64i i)
{
  if (i==1)
    return L"The desktop";
  if (i==2)
    return L"No desktop";
  if (i==3)
    return L"Command Prompt, if CalicOS doesn't start";
  if (i==4)
    return L"For repairs by experts";
  if (i==5)
    return L"If the picture is wrong";
  return L"If safe mode has no good picture either";
}

U0 LdrBox(U64i x,U64i y,U64i w,U64i h,U64i rgb)
{
  CLdrEfiInfo *f=&LDR->inf;
  U32i *line,color=LdrPixel(rgb,f->format);
  U64i i;
  while (h) {
    line=f->fb;
    line+=y*f->pitch+x;
    for (i=0;i<w;i++)
      line[i]=color;
    y++;
    h--;
  }
}

U0 LdrLetters(CHAR16 *s,U64i x,U64i y,U64i scale,U64i rgb)
{//8x16 dots a letter, each SCALE wide and high. ASCII only.
  U8 *glyph;
  U64i i,j;
  while (*s) {
    if (' '<=*s && *s<='~') {
      glyph=LDR_FONT;
      glyph+=(*s-' ')*16;
      for (i=0;i<16;i++)
        for (j=0;j<8;j++)
          if (glyph[i]&(128>>j))
            LdrBox(x+j*scale,y+i*scale,scale,scale,rgb);
    }
    x+=8*scale;
    s++;
  }
}

U64i LdrLen(CHAR16 *s)
{
  U64i n=0;
  while (s[n])
    n++;
  return n;
}

U64i LdrMenuScreen()
{//Fill l->inf with the screen as it is now. 0: can't draw on it.
  CLdr *l=LDR;
  CLdrEfiInfo *f=&l->inf;
  CEfiGop *g;
  CEfiGopInfo *mi;
  if ((*l->bs->LocateProtocol)(EFI_GUID_GOP,0,&g))
    return 0;
  mi=g->Mode->Info;
  f->fb=g->Mode->FrameBufferBase;
  f->width=mi->HorizontalResolution;
  f->height=mi->VerticalResolution;
  f->pitch=mi->PixelsPerScanLine;
  f->format=mi->PixelFormat;
  return f->fb && f->format<=1 && f->width>=640 && f->height>=480 &&
        f->pitch>=f->width;
}

U0 LdrMenuItem(U64i i,U64i on,U64i big)
{//One choice with its line of help. BIG is the scale of the letters.
  CLdrEfiInfo *f=&LDR->inf;
  U64i small=big-1,row=big*16+small*16+8*big,w=300*big,x,y,ink=MENU_SOFT;
  x=(f->width-w)/2;
  y=(f->height-MENU_N*row)/2+8*big+(i-1)*row;
  if (on) {
    LdrBox(x,y,w,row-2*big,MENU_ORANGE);
    ink=MENU_INK;
  } else
    LdrBox(x,y,w,row-2*big,MENU_PAPER);
  LdrLetters(LdrMenuName(i),x+8*big,y+2*big,big,MENU_INK);
  LdrLetters(LdrMenuHelp(i),x+32*big,y+18*big,small,ink);
}

U0 LdrMenuFoot(CHAR16 *s,U64i scale)
{//A line at the bottom, in the middle
  CLdrEfiInfo *f=&LDR->inf;
  U64i y=f->height-24*scale;
  LdrBox(0,y,f->width,16*scale,MENU_PAPER);
  LdrLetters(s,(f->width-LdrLen(s)*8*scale)/2,y,scale,MENU_SOFT);
}

U0 LdrMenuCount(U64i left,U64i scale)
{//"Starting CalicOS in 5"
  CHAR16 b[24],*s=L"Starting CalicOS in ";
  U64i i;
  for (i=0;s[i];i++)
    b[i]=s[i];
  b[i]='0'+left;
  b[i+1]=0;
  LdrMenuFoot(b,scale);
}

U64i LdrMenu()
{//Returns 1 to 6. Enter: the marked one. Five seconds without a key: 1.
  CLdr *l=LDR;
  CEfiTextIn *in=l->st->ConIn;
  CEfiInputKey key;
  U64i t=0,big=2,at=1,was,waiting=1;
  if (!LdrMenuScreen) {
    LdrLoud; //What the log has so far, then the menu below it
    return LdrMenuText;
  }
  LdrPuts(LdrMenuWords); //In the log only
  if (l->inf.width>=1200 && l->inf.height>=800)
    big=3;
  LdrBox(0,0,l->inf.width,l->inf.height,MENU_PAPER);
  LdrLetters(L"CalicOS",(l->inf.width-56*(big+1))/2,8*big,big+1,MENU_INK);
  for (was=1;was<=MENU_N;was++)
    LdrMenuItem(was,was==at,big);
  while (1) {
    if (waiting && !(t%100)) {
      if (t==500)
        return 1;
      LdrMenuCount(5-t/100,big-1);
    }
    if (!(*in->ReadKeyStroke)(in,&key)) {
      if ('1'<=key.UnicodeChar && key.UnicodeChar<='6')
        return key.UnicodeChar-'0';
      if (key.UnicodeChar=='\r')
        return at;
      was=at;
      if (key.ScanCode==SCAN_UP && at>1)
        at--;
      if (key.ScanCode==SCAN_DOWN && at<MENU_N)
        at++;
      if (key.ScanCode==SCAN_UP || key.ScanCode==SCAN_DOWN) {
        if (waiting)
          LdrMenuFoot(L"Arrow keys and Enter, or a number",big-1);
        waiting=0;
      }
      if (at!=was) {
        LdrMenuItem(was,0,big);
        LdrMenuItem(at,1,big);
      }
    }
    (*l->bs->Stall)(10000);
    t++;
  }
  return 1;
}
