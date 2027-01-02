U8 *quiz_word[4],*quiz_def[4];
I64 quiz_num,quiz_top,quiz_rows,quiz_bottom,quiz_y[4],quiz_answer;

U8 *FirstMeaning(U8 *s)
{
  while (*s) {
    if (*s==ACD_DEF_CHAR && s[1]) return s+1;
    s+=StrLen(s)+1;
  }
  return NULL;
}

I64 QuizText(CDC *dc,U8 *s,I64 row,I64 width)
{//Wrap at spaces, keeping the numbers and heading clear
  I64 n,i;
  U8 line[128];
  while (*s) {
    for (n=0;n<width && s[n] && s[n]!='\n';n++);
    if (n==width && s[n]) {
      for (i=n;i && s[i]!=' ';i--);
      if (i) n=i;
    }
    if (quiz_top<=row<quiz_top+quiz_rows) {
      MemCpy(line,s,n);
      line[n]=0;
      GrPrint(dc,6*FONT_WIDTH,(row-quiz_top+3)*FONT_HEIGHT,"%s",line);
    }
    s+=n;
    if (*s==' ' || *s=='\n') s++;
    row++;
  }
  return row+1;
}

U0 QuizDraw(CTask *task,CDC *dc)
{
  I64 i,row=0,width=ClampI64(task->pix_width/FONT_WIDTH-8,1,120);
  U8 *s;
  quiz_rows=MaxI64(1,task->pix_height/FONT_HEIGHT-4);
  dc->color=WHITE;
  GrRect(dc,0,0,task->pix_width,task->pix_height);
  dc->color=BLUE;
  GrPrint(dc,FONT_WIDTH,FONT_HEIGHT,"%s    Up/Down scroll",quiz_word[quiz_num]+1);
  if (quiz_answer==quiz_num+1) GrPrint(dc,FONT_WIDTH,2*FONT_HEIGHT,"Correct   Esc for next word");
  else if (quiz_answer) GrPrint(dc,FONT_WIDTH,2*FONT_HEIGHT,"Incorrect   Esc for next word");
  else GrPrint(dc,FONT_WIDTH,2*FONT_HEIGHT,"Choose 1-4");
  if (!quiz_answer) {
    for (i=0;i<4;i++) {
      quiz_y[i]=(row-quiz_top+3)*FONT_HEIGHT;
      dc->color=GREEN;
      if (quiz_top<=row<quiz_top+quiz_rows)
	GrPrint(dc,FONT_WIDTH,quiz_y[i],"[%d]",i+1);
      dc->color=BLACK;
      row=QuizText(dc,quiz_def[i],row,width);
    }
  } else {
    s=quiz_word[quiz_num];
    while (*s) {
      dc->color=BLUE;
      if (*s==ACD_DEF_CHAR) dc->color=BLACK;
      if (*s!=ACD_WORD_CHAR) row=QuizText(dc,s+1,row,width);
      s+=StrLen(s)+1;
    }
  }
  quiz_bottom=MaxI64(0,row-quiz_rows);
}

Bool QuizAsk()
{
  I64 a,b,i,msg;
  quiz_answer=quiz_top=0;
  Fs->draw_it=&QuizDraw;
  while (TRUE) {
    Refresh;
    msg=GetMsg(&a,&b,1<<MSG_KEY_DOWN|1<<MSG_MS_L_DOWN);
    if (msg==MSG_MS_L_DOWN) {
      if (quiz_answer) return TRUE;
      i=4;
      if (FONT_WIDTH<=a<4*FONT_WIDTH && b>=3*FONT_HEIGHT)
	for (i=0;i<4;i++)
	  if (quiz_y[i]<=b<quiz_y[i]+FONT_HEIGHT) {
	    a='1'+i;
	    break;
	  }
      if (i!=4 && '1'<=a<='4') b=0;
      else continue;
    }
    if (a==CH_SHIFT_ESC) return FALSE;
    if (a==CH_ESC) return quiz_answer!=0;
    switch (b.u8[0]) {
      case SC_CURSOR_UP: quiz_top=MaxI64(0,quiz_top-1); break;
      case SC_CURSOR_DOWN: quiz_top=MinI64(quiz_bottom,quiz_top+1); break;
      case SC_PAGE_UP: quiz_top=MaxI64(0,quiz_top-quiz_rows); break;
      case SC_PAGE_DOWN: quiz_top=MinI64(quiz_bottom,quiz_top+quiz_rows); break;
      default:
	if (quiz_answer) return TRUE;
	if ('1'<=a<='4') {
	  quiz_answer=a-'0';
	  if (quiz_answer==quiz_num+1) {
	    "Correct\n";
	    Snd(74);
	  } else {
	    "Incorrect\n";
	    Snd(46);
	  }
	  Sleep(500);
	  Snd;
	  quiz_top=0;
	}
    }
  }
}

U0 VocabQuiz()
{
  I64 i,j,k;
  Bool more=TRUE;
  WinMax;
  DocClear;
  while (more) {
    for (i=0;i<4;i++) {
      for (j=0;j<32;j++) {
	if (!(quiz_word[i]=DictRecord(RandU32))) continue;
	for (k=0;k<i;k++)
	  if (!StrICmp(quiz_word[k],quiz_word[i])) break;
	if (k==i && (quiz_def[i]=FirstMeaning(quiz_word[i]))) break;
	Free(quiz_word[i]);
      }
      if (j==32) {
	PopUpOk("The quiz needs a dictionary with at least four words, and there isn't one.");
	return;
      }
    }
    quiz_num=RandU32&3;
    "Word: %s\n",quiz_word[quiz_num]+1;
    more=QuizAsk;
    Fs->draw_it=NULL;
    for (i=0;i<4;i++) Free(quiz_word[i]);
  }
}
