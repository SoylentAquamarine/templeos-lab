// CalicOS loader: text on the screen, the log and the start menu.

U0 LdrPuts(CHAR16 *s)
{//Show text and add it to the log. A line feed gets its carriage return here.
 //In pieces of 255 units at most: the start menu is longer. The log just stops when it is full.
  CLdr *l=LDR;
  CEfiTextOut *out=l->st->ConOut;
  CHAR16 b[256];
  U64i i;
  while (*s) {
    i=0;
    while (*s && i<254) {
      if (*s=='\n') {
        b[i]='\r';
        i++;
      }
      b[i]=*s;
      i++;
      s++;
    }
    b[i]=0;
    for (i=0;b[i] && l->log_len<LDR_LOG_SIZE;i++) {
      l->log[l->log_len]=b[i];
      l->log_len++;
    }
    if (!l->covered && !l->quiet)
      (*out->OutputString)(out,b);
  }
}

U0 LdrPutDec(U64i v)
{
  CHAR16 b[21];
  U64i i=20;
  b[20]=0;
  do {
    i--;
    b[i]='0'+v%10;
    v/=10;
  } while (v);
  LdrPuts(b+i);
}

U0 LdrPutHex(U64i v)
{//Always 16 digits.
  CHAR16 b[19];
  U64i i,d;
  b[0]='0';
  b[1]='x';
  for (i=0;i<16;i++) {
    d=(v>>(60-4*i))&15;
    if (d<10)
      b[2+i]='0'+d;
    else
      b[2+i]='A'+d-10;
  }
  b[18]=0;
  LdrPuts(b);
}

U0 LdrPutAscii(U8 *s)
{
  CHAR16 b[64];
  U64i i;
  while (*s) {
    for (i=0;i<63 && *s;i++) {
      b[i]=*s;
      s++;
    }
    b[i]=0;
    LdrPuts(b);
  }
}

U0 LdrReveal()
{//Replace the start-up picture by all text so far. Also runs from the timer.
  CLdr *l=LDR;
  CEfiTextOut *out=l->st->ConOut;
  CHAR16 line[256];
  U64i i=0,n;
  if (l->covered) {
    l->covered=0;
    (*out->ClearScreen)(out);
    while (i<l->log_len) {
      for (n=0;i<l->log_len && n<255;n++) {
        line[n]=l->log[i];
        i++;
      }
      line[n]=0;
      (*out->OutputString)(out,line);
    }
  }
}

U0 LdrTextMode()
{//Apple's EFI 1.10 shows no text until its console is switched to text mode,
 //so this comes before the first ClearScreen. Others lack the protocol.
  CLdr *l=LDR;
  CEfiTextOut *out=l->st->ConOut;
  CEfiConsoleControl *cc;
  if (!(*l->bs->LocateProtocol)(EFI_GUID_CONSOLE_CONTROL,0,&cc))
    (*cc->SetMode)(cc,0);
  (*out->ClearScreen)(out);
}

U0 LdrLoud()
{//What was only logged comes on the screen, and from now on everything does.
  if (LDR->quiet) {
    LDR->quiet=0;
    LDR->covered=1;
    LdrReveal;
  }
}

CHAR16 *LdrMenuWords()
{
  return L"\nCalicOS (UEFI)\n\n  1. Start CalicOS\n  2. Command Prompt, no desktop\n  3. Safe mode with Command Prompt, if CalicOS doesn't start\n  4. Safe mode with Calico C Shell\n  5. Simple screen, if the picture is wrong\n  6. Safe mode, simple screen\n\nSelection (Enter = 1, 1 in 5 s): ";
}

U64i LdrMenuText()
{//The menu as text, for a screen LdrMenu can't draw on. Returns 1 to 6.
  CLdr *l=LDR;
  CEfiTextIn *in=l->st->ConIn;
  CEfiInputKey key;
  U64i t;
  LdrPuts(LdrMenuWords);
  for (t=0;t<500;t++) {
    if (!(*in->ReadKeyStroke)(in,&key)) {
      if ('1'<=key.UnicodeChar && key.UnicodeChar<='6')
        return key.UnicodeChar-'0';
      if (key.UnicodeChar=='\r')
        return 1;
    }
    (*l->bs->Stall)(10000);
  }
  return 1;
}

U0 LdrWho()
{//Firmware, and where it put this image and the stack.
  CLdr *l=LDR;
  CHAR16 *v=l->st->FirmwareVendor,b[64];
  U64i i=0;
  LdrPuts(L"\nFirmware: ");
  if (v)
    while (i<63 && v[i]) {
      b[i]=v[i]&255; //The log is bytes: keep both the same
      i++;
    }
  b[i]=0;
  LdrPuts(b);
  LdrPuts(L" rev ");
  LdrPutHex(l->st->FirmwareRevision);
  LdrPuts(L", UEFI ");
  LdrPutHex(l->st->Hdr.Revision);
  LdrPuts(L"\nLoader at ");
  LdrPutHex(l->self_lo);
  LdrPuts(L", stack ");
  LdrPutHex(l->stack_at);
}
