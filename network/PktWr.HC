#help_index "Network;Network/Packet Writer"
//PktWr.HC - writes the bytes of a packet we are building. The partner of PktRd.HC.
//
//It knows how big the buffer is and refuses to write past it. "bad" is sticky, as in PktRd.HC:
//write everything, then check "bad" once before sending.

public class CPktWr
{//One packet being built.
  U8	*buf;
  I64	max,		//Size of the buffer, never more than PKT_MAX
	pos;		//Bytes written
  Bool	bad;		//TRUE after any attempt to write too much
};

public U0 PktWrInit(CPktWr *w,U8 *buf,I64 max)
{//Begin. "max" is the real size of the buffer.
  if (max>PKT_MAX)
    max=PKT_MAX;
  w->buf=buf;
  w->max=max;
  w->pos=0;
  w->bad=!buf || max<0;
}

public Bool PktRoom(CPktWr *w,I64 n)
{//Is there room for n more bytes? Every write goes through here.
  if (w->bad || n<0 || n>w->max-w->pos) {
    w->bad=TRUE;
    return FALSE;
  }
  return TRUE;
}

public U0 PktPut8(CPktWr *w,I64 val)
{//Write 1 byte.
  if (PktRoom(w,1)) {
    w->buf[w->pos]=val;
    w->pos+=1;
  }
}

public U0 PktPut16(CPktWr *w,I64 val)
{//Biggest byte first, as networks want it.
  if (PktRoom(w,2)) {
    PktPut8(w,val>>8);
    PktPut8(w,val);
  }
}

public U0 PktPut32(CPktWr *w,I64 val)
{//Write 4 bytes, biggest first.
  if (PktRoom(w,4)) {
    PktPut16(w,val>>16);
    PktPut16(w,val);
  }
}

public U0 PktPutMAC(CPktWr *w,I64 val)
{//Write a 6-byte network card address.
  if (PktRoom(w,6)) {
    PktPut16(w,val>>32);
    PktPut32(w,val);
  }
}

public U0 PktPutBytes(CPktWr *w,U8 *src,I64 n)
{//Copy n bytes into the packet.
  if (PktRoom(w,n)) {
    MemCpy(w->buf+w->pos,src,n);
    w->pos+=n;
  }
}

public U0 PktPatch16(CPktWr *w,I64 at,I64 val)
{//Fill in a length or checksum in a part that is already written.
  if (at<0 || at+2>w->pos)
    w->bad=TRUE;
  else {
    w->buf[at]=val>>8;
    w->buf[at+1]=val;
  }
}

public U0 PktPad(CPktWr *w,I64 size)
{//Add zeros up to "size". Zeros, so that no old memory contents leak onto the network.
  while (!w->bad && w->pos<size)
    PktPut8(w,0);
}
