//Compiler initializes glbls in AOT bin modules to zero.
//$LK,"Globals Set to Zero Here",A="FF:::/System/Compiler/PrsStmt.HC,Init AOT glbl to zero"$.

CJob sys_macro_head;
CTask *sys_macro_task;
CDoc *sys_clip_doc;

CTask *adam_task;
I64 sys_num_spawned_tasks;

CTask *sys_winmgr_task,*sys_task_being_scrn_updated;
U8 *rev_bits_table, //Table with U8 bits revd
   *set_bits_table; //Table with count of set bits in a U8
CDate local_time_offset;
Bool clock_utc=FALSE,		//The clock chip holds UTC, not local time. These three: see ClockLocal in KDate.HC
	clock_summer=TRUE;	//Summer time, by the rule of the US
I64 clock_zone=-300;		//Minutes from UTC
F64	*pow10_I64,
	sys_os_version=5.030;

CAutoCompleteDictGlbls acd;
CAutoCompleteGlbls ac;
CBlkDevGlbls	blkdev;
CCntsGlbls	cnts={1,0,2676302000,2676302,2676302000,0,0,0,FALSE};
CDbgGlbls	dbg;
CDevGlbls	dev;
CGridGlbls	ms_grid; //See $LK,"::/Programs/Examples/Graphics/Grid.HC"$.
CMsStateGlbls	ms,ms_last;
CKbdStateGlbls	kbd;
CKeyDevGlbls	keydev;
CMsHardStateGlbls ms_hard,ms_hard_last;
I64 ms_l_ups;	//Left button releases so far, counted by the driver: none is missed between frames
CScrnCastGlbls	scrncast;
CTextGlbls	text;
U8 *r3_stubs,*r3_timer_entry;	//Ring 3: the stubs in front of the interrupt handlers
CTask **r3_tbuf;		//Who was running at each of the last 1024 ticks, per processor
I64 r3_tpos[R3_TCPUS];
I64 (*fp_r3_sys)(CR3Proc *p,I64 *f);	//System calls of programs with a window (Ring3/Host.HC)
CBlkPool sys_high_pool;	//Memory above 2 GB
CBlkPool *sys_high_bp=NULL;	//It, or NULL if there is none
CHeapCtrl *sys_high_heap=NULL;
I64 gr_width=640,gr_height=480; //The drawing size. See GrSizeInit

U8  *(*fp_getstr2)(I64 flags=0);
//Not 0: the old timer (PIT) doesn't count. The ticks come from the local APIC then, and the time from
//the time stamp counter, which counts this often a second. See TimerFromApic in KMain.HC
I64 timer_tsc_hz=0,timer_tsc_0=0;

U0 (*fp_update_ctrls)(CTask *task);
CDoc *(*fp_doc_put)(CTask *task=NULL);
U0 (*fp_set_std_palette)();
