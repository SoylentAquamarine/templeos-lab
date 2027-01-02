//The calls of a program with a window: saved numbers, full colour, and addresses that aren't its own
U0 Must(U8 *what,I64 got,I64 want)
{
  if (got!=want) "BAD %s: %d, not %d\n",what,got,want;
}
#define NOT_MINE	0x100000
#define FAULT		-14
U0 Test()
{
  CR3Io io;
  I64 i;
  Must("no number yet",SetNum("a",77),77);
  SetNumPut("a",5);
  SetNumPut("b",-7);
  SetNumPut("aa",9);
  SetNumPut("a",6);
  r3_nums=NULL;		//Read them again
  Must("a",SetNum("a",0),6);
  Must("b",SetNum("b",0),-7);
  Must("aa",SetNum("aa",0),9);
  Must("b outside",SetNum("b",3,0,10),3);
  Must("letters that could be commands",R3Sys(R3S_WIN,R3W_NUMS_PUT,"x=$$$$BK,1$$$$"),FAULT);
  Must("numbers to the kernel",R3Sys(R3S_WIN,R3W_NUMS,NOT_MINE),FAULT);
  Must("numbers from the kernel",R3Sys(R3S_WIN,R3W_NUMS_PUT,NOT_MINE),FAULT);
  Must("theme to the kernel",R3Sys(R3S_WIN,R3W_THEME,NOT_MINE),FAULT);
  Must("message from the kernel",R3Sys(R3S_WIN,R3W_ONCE,NOT_MINE,100),FAULT);
  MemCpy(&io,&r3_io,sizeof(CR3Io));
  io.buf=gr.dc2->body;
  io.stride=gr.dc2->width_internal;
  io.w=GR_WIDTH;
  io.h=GR_HEIGHT;
  io.nowait=TRUE;
  io.full=NOT_MINE;
  Must("full colour from the kernel",R3Sys(R3S_FRAME,&io),FAULT);
  io.full=0x7FFFFFFFFFFFF000;
  Must("full colour from nowhere",R3Sys(R3S_FRAME,&io),FAULT);
  io.full=NULL;
  io.stride=-1;
  Must("a negative stride",R3Sys(R3S_FRAME,&io),FAULT);
  if (Gr32On) {
    Gr32Rect(gr.dc2,10,10,4,4,0x123456);
    Must("a dot in full colour",gr.dc2->body[11*gr.dc2->width_internal+11],TC_MARK);
    Must("its colour",gr32[11*GR_WIDTH+11],0x123456);
  } else "no full colour here\n";
  Must("the nearest of 16",Gr32Near(0xAA0000),RED);
  for (i=0;i<TH_NUM;i++)
    if (th_rgb[i]>0xFFFFFF) "BAD theme colour %d\n",i;
  MenuPush("File { New(,'a'); }");
  Must("a mark at an entry",MenuMark("File/New",TRUE),TRUE);
  Must("a mark at no entry",MenuMark("File/Old",TRUE),FALSE);
  Must("a mark at no name",MenuMark("",TRUE),FALSE);	//It was set behind the menu itself, in the kernel's memory
  MenuPop;
  WinSize(-5,900,70000,-1);	//Nonsense, but the window stays on the screen
  //A page's name gets into a line that the system runs
if (R3Sys(R3S_WIN,R3W_HELP,"C:/Games/\");Beep;(\".DD")) "BAD help\n";
if (R3Sys(R3S_WIN,R3W_HELP,"C:/Programs/Span/Help.DD")!=1) "BAD help name\n";
"end\n";
}
Test;
;
