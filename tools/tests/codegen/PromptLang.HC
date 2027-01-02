//PromptLang.HC - test on the host of the Command Prompt's language (System/Prompt/Language.HC): a line taken
//apart, * and ?, search words and "did you mean". Run by tools/tests/test_prompt_lang.py with host.py.
//It writes C:/Temp/Test.TXT: one line a failure, then PASS or FAILED.

#define CMDP_IN		1024

class CCmdp
{//As much as Language.HC looks at
  I64	col,page_rows;
  Bool	stop,paging;
};

U8 pl_said[0x4000],pl_out[0x2000];
I64 pl_fails=0,pl_checks=0,pl_programs=0;

U0 CmdpPut(CCmdp *c,U8 *s)
{
  if (StrLen(pl_said)+StrLen(s)<0x3F00) StrCpy(pl_said+StrLen(pl_said),s);
}

U0 CmdpPrint(CCmdp *c,U8 *fmt,...)
{
  U8 *st=StrPrintJoin(NULL,fmt,argc,argv);
  CmdpPut(c,st);
  Free(st);
}

#include "/System/Prompt/Language"

U0 CmdpProgram(CCmdp *c,CCmdpLine *a)
{
  pl_programs++;
  CmdpUnknown(c,a->word);
}

U0 PlNothing(CCmdp *c,CCmdpLine *a)
{
  CmdpPrint(c,"<%s %d>",a->word,a->argc);
}

U0 Check(Bool ok,U8 *what)
{
  pl_checks++;
  if (!ok) {
    pl_fails++;
    if (StrLen(pl_out)<0x1F00) CatPrint(pl_out,"FAIL: %s\n",what);
  }
}

U0 Parts(U8 *line,U8 *want)
{//The word, the switches and each argument in < >, or ! and why not
  CCmdpLine *a;
  U8 *why,got[0x800];
  I64 i;
  *got=0;
  if (a=CmdpParse(line,&why)) {
    StrCpy(got,a->word);
    for (i=0;i<27;i++)
      if (Bt(&a->switches,i)) {
	if (i==26) CatPrint(got,"/?");
	else CatPrint(got,"/%c",'a'+i);
      }
    for (i=0;i<a->argc;i++) CatPrint(got,"<%s>",a->argv[i]);
    CmdpLineDel(a);
  } else if (why)
    CatPrint(got,"!%s",why);
  Check(!StrCmp(got,want),line);
  if (StrCmp(got,want) && StrLen(pl_out)<0x1F00) CatPrint(pl_out,"  got %s\n",got);
}

U0 Says(U8 *line,U8 *want)
{
  CCmdp c;
  MemSet(&c,0,sizeof(CCmdp));
  *pl_said=0;
  CmdpRunLine(&c,line);
  Check(StrFind(want,pl_said)!=NULL,line);
  if (!StrFind(want,pl_said) && StrLen(pl_out)<0x1F00) CatPrint(pl_out,"  said %s\n",pl_said);
}

CmdpAdd("cd","chdir",&PlNothing,"","cd [folder]","Goes to a folder.","cd Notes");
CmdpAdd("C:","",&PlNothing,"","C:","Goes to another drive.","D:");
CmdpAdd("cls","",&PlNothing,"","cls","Empties the window.","cls");
CmdpAdd("copy","",&PlNothing,"s","copy from [to] [/s]","Copies files.","copy a D:\\");
CmdpAdd("del","erase",&PlNothing,"","del file","Puts files in the Recycle Bin.","del *.tmp");
CmdpAdd("dir","",&PlNothing,"wp","dir [name] [/w] [/p]","Lists a folder.","dir *.txt /p");
CmdpAdd("find","",&PlNothing,"tp","find words [folder] [/t]","Finds files.","find letter");
CmdpAdd("help","",&CmdpHelp,"","help [command]","Shows the commands.","help dir");

Parts("","");
Parts("   \t ","");
Parts("dir","dir");
Parts("  DIR   Notes  ","DIR<Notes>");
Parts("dir/w","dir/w");
Parts("dir /w /p *.txt","dir/p/w<*.txt>");
Parts("dir /Home","dir</Home>");
Parts("cd..","cd<..>");
Parts("cd\\","cd<\\>");
Parts("cd/","cd</>");
Parts("copy \"my letter.txt\" D:\\","copy<my letter.txt><D:\\>");
Parts("type \"a","!A quote isn't closed.");
Parts("\"dir","!A quote isn't closed.");
Parts("copy a\"b c\"d","copy<ab cd>");
Parts("del \"/w\"","del</w>");
Parts("help dir /?","help/?<dir>");
Parts("find /t \"dear Anna\"","find/t<dear Anna>");
Parts("C:\\Games\\Maze.HC","C:\\Games\\Maze.HC");	//Not C: and something behind it
Parts("d:/x.hc","d:/x.hc");
Parts("maze.hc","maze.hc");
Parts("a b c d e f g h i j k l m n o p q","a<b><c><d><e><f><g><h><i><j><k><l><m><n><o><p><q>");
Parts("a b c d e f g h i j k l m n o p q r",
      "!That line has too many words.\nA name with spaces goes in double quotes.");

Check(CmdpMatch("*","x"),"* fits x");
Check(CmdpMatch("*","") && !CmdpMatch("?",""),"an empty name");
Check(CmdpMatch("*.txt","A.TXT"),"capital letters don't count");
Check(!CmdpMatch("*.txt","a.txt.bak"),"the end has to fit");
Check(CmdpMatch("a?c","abc") && !CmdpMatch("a?c","ac"),"? is one letter");
Check(CmdpMatch("*a*b*","xxaxxbxx") && !CmdpMatch("*a*b*","bxxa"),"several *");
Check(CmdpMatch("!a","!a") && !CmdpMatch("!a","b"),"! is only a letter");

U8 *pl_words[3];
pl_words[0]="letter";
Check(CmdpNameRank(pl_words,1,"Letter.TXT")==0,"the whole name");
Check(CmdpNameRank(pl_words,1,"letters.TXT")==1,"its beginning");
Check(CmdpNameRank(pl_words,1,"My letter.TXT")==2,"inside");
Check(CmdpNameRank(pl_words,1,"notes.TXT")==-1,"not there");
pl_words[0]="anna";
pl_words[1]="LETTER";
Check(CmdpNameRank(pl_words,2,"Letter to Anna.TXT")==2,"words in any order");
Check(CmdpNameRank(pl_words,2,"Letter to Ben.TXT")==-1,"all of them");
pl_words[0]="*.hc";
Check(CmdpNameRank(pl_words,1,"Maze.HC")>=0 && CmdpNameRank(pl_words,1,"Maze.HC.bak")==-1,"a mask is the whole name");

Check(CmdpDistance("dri","dir")==1,"two letters swapped are one fault");
Check(CmdpDistance("copy","copy")==0 && CmdpDistance("","abc")==3,"distances");
Says("dri","Did you mean dir?");
Says("cpoy a","Did you mean copy?");
Says("hlep","Did you mean help?");
Says("ls","Did you mean dir?");
Says("cat a","Did you mean type?");
Says("xyzzy","There is no command or program called \"xyzzy\".\nType help for the list.");
Says("Dir(\"x\");","without brackets or semicolons");
Says("help cpy","Did you mean help copy?");
Says("dir /z","dir has no /z.");
Says("dir /?","Type:     dir [name] [/w] [/p]");
Says("erase x","<erase 1>");
Says("d:","<d: 0>");
Check(pl_programs==7,"an unknown word is looked for as a program");

CatPrint(pl_out,"%d checks, %d failed\n",pl_checks,pl_fails);
if (pl_fails) CatPrint(pl_out,"FAILED\n");
else CatPrint(pl_out,"PASS\n");
FileWrite("C:/Temp/Test.TXT",pl_out,StrLen(pl_out));
