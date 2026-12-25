#help_index "Devices;Sound"
//SoundWin.HC - what a double-click on the sound card in the Hardware window does. See HwWin.HC.

U0 SoundCardSetup(CHwDev *hw)
{
  I64 choice,v;
  CDoc *doc;
  do {
    doc=DocNew;
    DocPrint(doc,"$$PURPLE$$Sound card$$FG$$\n\nCard     %s\n         %s\n\n"
	  "$$MU,\"Close\",LE=2$$\n$$MU,\"Play a test tone\",LE=1$$\n\nClick, or arrows and SPACE.\n",hw->driver->name,hw->note);
    choice=PopUpMenu(doc);
    DocDel(doc);
    if (choice==1) {
      v=SoundTone(440.0);
      Sleep(700);
      SoundOff(v);
    }
  } while (choice==1);
}

U0 SoundWinInit()
{
  CHwDriver *d=hw_driver_head.next;
  while (d!=&hw_driver_head) {
    if (d->snd_start)
      d->setup=&SoundCardSetup;
    d=d->next;
  }
}
SoundWinInit;
