#help_index "DolDoc"

U0 DocStrangeRun(U8 *_macro,Bool popup,Bool in_str)
{//A click on a macro that didn't come with the system. What was to run in a window of its own runs behind walls, if
//it can: Ring3/Macro.HC. For anything else the person sees the text, and says yes or no. No lock is held here
  U8 *macro=StrNew(_macro),*st;	//The document can change while a question is open
  Bool full;
  if (popup) {
    if (!Unattended("what a document starts")) {
      if (HashFind("R3Macro",adam_task->hash_table,HTT_FUN)) {
	st=MStrPrint("WinTallNew;WinTitle(\"From a document\");R3Macro(0x%X);",macro);
	full=PopUp(st,Fs)==TRUE;
	Free(st);
      } else
	full=FullRightsText("Run this from a document",macro);
      if (full) PopUp(macro,Fs);
    }
  } else if (!in_str && Fs->r3_proc) {//Typed at a command line in ring 3: behind walls there
    for (st=macro;*st;st++)
      if (*st<CH_SPACE && *st!='\n') *st=CH_SPACE;	//Some are keys
    In("%s",macro);
  } else if (FullRightsText("Type this from a document into the window",macro)) {
    if (in_str) InStr("%s",macro);
    else In("%s",macro);
  }
  Free(macro);
}

Bool DocChosen(CDoc *doc,CDocEntry *doc_e)
{//A document closes with this under the cursor: is it to run? A stranger's only after a click, not because of Esc
  return LBtr(&doc->flags,DOCf_CHOSEN) || !(doc_e->de_flags&DOCEF_STRANGE);
}

public I64 DocEntryRun(CDoc *doc,CDocEntry *doc_e,
	Bool exited,I64 *_has_action=NULL)
{//Do action on final entry sel by user.
//Sometimes returns locked, sometimes unlocked
  U8 ch=doc->cmd_U8,*st;
  I64 res=DOCM_CANCEL,has_action=FALSE;
  CHashDefineStr *tmph;
  DocLock(doc);
  if (ch=='\n' && doc->flags&DOCF_FORM && !(doc_e->de_flags&(DOCEF_LINK|DOCEF_RIGHT_EXP|DOCEF_RIGHT_CB|
	DOCEF_RIGHT_MACRO)))
    ch=CH_SPACE;	//In a list, Enter chooses too
  if (!exited) {
    if (doc_e->de_flags & DOCEF_ESC) {
      doc->flags|=DOCF_CHOSEN;
      Msg(MSG_KEY_DOWN,CH_ESC,0,1<<JOBf_DONT_FILTER);
      has_action=TRUE;
      goto er_done;
    } if (doc_e->de_flags & DOCEF_QUIT) {
      Msg(MSG_KEY_DOWN,CH_SHIFT_ESC,0,1<<JOBf_DONT_FILTER);
      has_action=TRUE;
      goto er_done;
    } else if (doc_e->de_flags & DOCEF_CHECK_COLLAPSABLE) {
      doc_e->de_flags^=DOCEF_CHECKED_COLLAPSED;
      has_action=TRUE;
    }
  }
  try {
    if (ch==CH_SPACE) {
      if (doc_e->de_flags & DOCEF_LINK && doc->left_click_link) {
	res=(*doc->left_click_link)(doc,doc_e);
	has_action=TRUE;
      }
      if (doc_e->de_flags & DOCEF_LEFT_EXP) {
	res=doc_e->left_exp;
	has_action=TRUE;
	Msg(MSG_CMD,res,0,1<<JOBf_DONT_FILTER);
      }
      if (doc_e->de_flags & DOCEF_LEFT_CB && doc_e->left_cb) {
	DocUnlock(doc);
	res=(*doc_e->left_cb)(doc,doc_e);
	has_action=TRUE;
	Msg(MSG_CMD,res,0,1<<JOBf_DONT_FILTER);
      }
      if (doc_e->de_flags & DOCEF_LEFT_MACRO) {
	if (doc_e->de_flags & DOCEF_STRANGE) {
	  DocUnlock(doc);
	  DocStrangeRun(doc_e->left_macro,Bt(&doc_e->de_flags,DOCEf_POPUP),Bt(&doc_e->de_flags,DOCEf_LEFT_IN_STR));
	} else if (doc_e->de_flags & DOCEF_POPUP) {
	  st=StrNew(doc_e->left_macro);
	  DocUnlock(doc);
	  PopUp(st,Fs);
	  Free(st);
	} else {
	  if (doc_e->de_flags & DOCEF_LEFT_IN_STR)
	    InStr("%s",doc_e->left_macro);
	  else
	    In("%s",doc_e->left_macro);
	}
	has_action=TRUE;
      }
      if (!exited && doc_e->de_flags & DOCEF_LST &&
	    doc_e->de_flags & DOCEF_DEFINE &&
	    (tmph=HashFind(doc_e->define_str,
	    doc->win_task->hash_table,HTT_DEFINE_STR)) &&
	    (res=PopUpPickLst(tmph->data))!=DOCM_CANCEL) {
	DocDataFmt(doc,doc_e,res);
	DocDataScan(doc,doc_e);
	has_action=TRUE;
      }
    } else if (ch=='\n') {
      if (doc_e->de_flags & DOCEF_LINK && doc->right_click_link) {
	res=(*doc->right_click_link)(doc,doc_e);
	has_action=TRUE;
      }
      if (doc_e->de_flags & DOCEF_RIGHT_EXP) {
	res=doc_e->right_exp;
	has_action=TRUE;
	Msg(MSG_CMD,res,0,1<<JOBf_DONT_FILTER);
      }
      if (doc_e->de_flags & DOCEF_RIGHT_CB && doc_e->right_cb) {
	DocUnlock(doc);
	res=(*doc_e->right_cb)(doc,doc_e);
	has_action=TRUE;
	Msg(MSG_CMD,res,0,1<<JOBf_DONT_FILTER);
      }
      if (doc_e->de_flags & DOCEF_RIGHT_MACRO) {
	if (doc_e->de_flags & DOCEF_STRANGE) {
	  DocUnlock(doc);
	  DocStrangeRun(doc_e->right_macro,Bt(&doc_e->de_flags,DOCEf_POPUP),Bt(&doc_e->de_flags,DOCEf_RIGHT_IN_STR));
	} else if (doc_e->de_flags & DOCEF_POPUP) {
	  st=StrNew(doc_e->right_macro);
	  DocUnlock(doc);
	  PopUp(st,Fs);
	  Free(st);
	} else {
	  if (doc_e->de_flags & DOCEF_RIGHT_IN_STR)
	    InStr("%s",doc_e->right_macro);
	  else
	    In("%s",doc_e->right_macro);
	}
	has_action=TRUE;
      }
    }
  }
  catch
    DocBottom(doc);
  doc->cmd_U8=CH_SPACE;
er_done:
  if (_has_action) *_has_action=has_action;
  return res;
}
