#help_index "Devices;Sound"
//SoundWin.HC - sound settings, in the Settings folder and on the sound card in Hardware.

U0 SoundUse()
{
  sound_volume=SetNum("volume",100,0,100);
  Mute(!SetNum("beeps",1,0,1));
}

U0 SoundMenu(I64)
{
  I64 choice,v;
  CDoc *doc;
  U8 *beeps;
  do {
    if (IsMute)
      beeps="off";
    else
      beeps="on";
    if (sound_dev)
      doc=SetMenu("Sound","Card    %s\n        %s\nVolume  %d%%\nBeeps   %s\n",
	    sound_dev->driver->name,sound_dev->note,sound_volume,beeps);
    else
      doc=SetMenu("Sound","Card    none with a driver\nBeeps   %s\n",beeps);
    if (sound_dev)
      DocPrint(doc,"$$MU,\"Louder\",LE=1$$\n$$MU,\"Quieter\",LE=2$$\n$$MU,\"Play a test tone\",LE=3$$\n");
    DocPrint(doc,"$$MU,\"Beeps from old programs on or off\",LE=4$$\n");
    choice=SetMenuRun(doc);
    switch (choice) {
      case 1: SetNumPut("volume",MinI64(100,sound_volume+10)); break;
      case 2: SetNumPut("volume",MaxI64(0,sound_volume-10)); break;
      case 4: SetNumPut("beeps",IsMute); break;	//Muted now, so turn them on
    }
    SoundUse;
    if (1<=choice<=3) {
      v=SoundTone(440.0);
      Sleep(400);
      if (v>=0)
	SoundOff(v);
    }
  } while (choice);
}

U0 SoundCardSetup(CHwDev *)
{
  SoundMenu(0);
}

U0 SoundPic(CDC *dc,I64 x,I64 y,I64)
{//A loudspeaker, with more waves when it is louder
  I64 i;
  IcwBox(dc,x+8,y+13,10,14,BLACK);
  for (i=0;i<14;i++)
    IcwBox(dc,x+18+i,y+13-i*11/14,1,14+i*22/14,BLACK);
  IcwBox(dc,x+9,y+14,8,12,LTGRAY);
  for (i=0;i<12;i++)
    IcwBox(dc,x+18+i,y+14-i*11/14,1,12+i*22/14,DKGRAY);
  for (i=0;i<3;i++)
    if (sound_volume>i*33) {
      IcwBox(dc,x+37+i*8,y+14-i*4,3,12+i*8,BLUE);
      IcwBox(dc,x+35+i*8,y+12-i*4,3,3,BLUE);
      IcwBox(dc,x+35+i*8,y+25+i*4,3,3,BLUE);
    }
}

U0 SoundStatus(U8 *st,I64)
{
  if (sound_dev)
    StrPrint(st,"%d%%",sound_volume);
  else
    StrCpy(st,"beeps only");
}

U0 SoundWinInit()
{
  CHwDriver *d=hw_driver_head.next;
  SoundUse;
  while (d!=&hw_driver_head) {
    if (d->snd_start)
      d->setup=&SoundCardSetup;
    d=d->next;
  }
  SettingAdd("Sound","Volume, beeps, test tone",&SoundPic,&SoundMenu,&SoundStatus);
}
SoundWinInit;
