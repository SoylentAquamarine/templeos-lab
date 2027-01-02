//Song.HC - a song that a program plays for the person (docs/ring3/README.md, "Songs").
//A song is a source, and a source can do anything its program may do. So Calico Music doesn't take it
//in: it hands over the text, and the song runs as a program of its own, in its own window and memory,
//with fewer system calls than any other (R3SongMay): no files, numbers, settings, network, no questions.
//All its program hears of it is whether it still runs. It goes when it is stopped, and with its program.
#define R3_SONG_DIR	"~/Ring3/Songs"	//A source may #include what is in its folder: nothing else is in here
#define R3_SONG_NAME	"~/Ring3/Songs/S_%X.HC"

Bool R3SongMay(I64 num,I64 what)
{//A song draws, prints, makes notes and sees the keys and the mouse in its own window. That is all.
//Not even the title: it stays "Song: NAME", so it can't look like a window of the system
  switch (num) {
    case 1:
    case R3S_FRAME:
    case R3S_MSG:
    case R3S_TIME:
    case R3S_SND:
    case R3S_SLEEP:
      return TRUE;
    case R3S_WIN:
      switch (what) {
	case R3W_MAX:
	case R3W_HORZ:
	case R3W_VERT:
	case R3W_BORDER:
	case R3W_CLEAR:
	case R3W_CURSOR:
	case R3W_WORDS:
	case R3W_PUSH:
	case R3W_POP:
	case R3W_THEME:
	case R3W_TALL:
	case R3W_SIZE:
	case R3W_VIEW:
	case R3W_MESH:
	  return TRUE;
      }
  }
  return FALSE;
}

Bool R3SongRuns(CR3Win *w)
{
  return w->song_task && TaskValidate(w->song_task) && w->song_task->task_num==w->song_num;
}

U0 R3SongStop(CR3Win *w)
{//At any moment: while it is compiled, plays or waits
  U8 *st;
  if (!w->song_task) return;
  if (R3SongRuns(w)) Kill(w->song_task);
  st=MStrPrint(R3_SONG_NAME,w->song_task);	//If it was ended before it could
  w->song_task=NULL;
  R3DelSafe(st);
  Free(st);
}

U0 R3SongsClean()
{//What was left when the computer was switched off, or a program ended with its song
  CDirEntry *list=FilesFind(R3_SONG_DIR "/*"),*d;
  U8 *end;
  I64 n;
  for (d=list;d;d=d->next)
    if (!(d->attr&RS_ATTR_DIR) && !StrNCmp(d->name,"S_",2)) {
      n=Str2I64(d->name+2,16,&end);
      if (end>d->name+2 && !StrCmp(end,".HC") && !TaskValidate(n)) R3DelSafe(d->full_name);
    }
  DirTreeDel(list);
}

public U0 R3SongRun()
{//In the song's own task
  U8 *st=MStrPrint(R3_SONG_NAME,Fs);
  I64 res=R3App(st,,,,TRUE);
  R3DelSafe(st);	//It couldn't be compiled
  if (res==R3_FAULTED || res==R3_NOT_THERE) Sleep(8000);	//Time to read why
  Free(st);
}

I64 R3Song(CR3Proc *p,I64 what,I64 user)
{
  CR3Win *w=p->win;
  CR3Picked io;
  U8 *buf,*name,*st;
  CTask *task,*was=sys_focus_task;
  Bool ok=FALSE,stop=FALSE,front=Fs==sys_focus_task;
  switch (what) {
    case R3G_RUNS: return R3SongRuns(w);
    case R3G_STOP:
      R3SongStop(w);
      return 0;
    case R3G_START:
      if (!R3UserOk(p,user,sizeof(CR3Picked))) return R3_EFAULT;
      MemCpy(&io,user,sizeof(CR3Picked));	//Once
      if (!(0<io.size<=R3_SONG_SIZE) || !R3UserOk(p,io.buf,io.size)) return R3_EFAULT;
      buf=MAlloc(io.size);
      MemCpy(buf,io.buf,io.size);
      if (!(st=R3Copy(p,io.name,R3K_NAME_MAX))) {
	Free(buf);
	return R3_EFAULT;
      }
      name=R3Plain(st,24);
      Free(st);
      st=NULL;
      try {
	R3SongStop(w);		//One at a time
	R3DirMk("~/Ring3");
	R3DirMk(R3_SONG_DIR);
	R3SongsClean;
	task=Spawn(&SrvCmdLine,NULL,"Song",,Fs);	//Ends with this task
	w->song_num=task->task_num;
	w->song_task=task;
	st=MStrPrint(R3_SONG_NAME,task);
	ok=FileWrite(st,buf,io.size)!=0;
      } catch {	//No room: below its task goes too, it would wait for ever
	stop=Fs->except_ch=='Break';
	R3Caught(TRUE);
	ok=FALSE;
      }
      Free(st);
      Free(buf);
      if (ok) {
	StrPrint(task->task_title,"Song: %s",name);
	task->title_src=TTS_LOCKED_CONST;
	TaskExe(task,Fs,";",1<<JOBf_WAKE_MASTER|1<<JOBf_FREE_ON_COMPLETE);	//Until it has its window
	WinHorz(task->win_left,task->win_left+50,task);
	WinVert(MaxI64(2,Fs->win_bottom-9),MaxI64(2,Fs->win_bottom-9)+8,task);	//At the bottom: the top has the list
	task->win_inhibit=WIG_NO_FOCUS_TASK_DFT;
	if (front) WinFocus(Fs);	//A new window comes to the front, and the keys are for the program
	else if (was!=wmTopTask && TaskValidate(was)) WinFocus(was);	//Or for whatever the person has in front
	TaskExe(task,NULL,"R3SongRun;",1<<JOBf_EXIT_ON_COMPLETE|1<<JOBf_FREE_ON_COMPLETE);
	if (DocPut(task)) DocPut(task)->max_entries=100;
      } else
	R3SongStop(w);
      Free(name);
      if (stop) throw('Break');
      if (ok) return 1;
      return 0;
  }
  return R3_ENOSYS;
}
;
