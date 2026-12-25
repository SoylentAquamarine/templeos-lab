#help_index "Network;Network/Packet Reader"
//PktRd.HC - the only code allowed to read bytes out of a received packet.
//
//WHY: most break-ins on small network stacks come from trusting a length written inside a
//packet. So no other file may touch packet bytes directly. They ask this reader, and the
//reader knows where the packet really ends.
//
//HOW TO USE:
//  CPktRd rd;
//  PktRdInit(&rd,buf,size);
//  a=PktU16(&rd);
//  b=PktU32(&rd);
//  if (rd.bad) return an error;	//One check covers every read above
//
//THE RULE: "bad" is sticky. After one read past the end, every later read returns 0 and
//"bad" stays TRUE. Always check it BEFORE acting on what you read.
//
//HOLYC TRAPS: >> and << come before *, and & | ^ come before + and -. That differs from C,
//so everything here has brackets. There is no "continue" and no "? :".
//"reg", "start", "end" and "offset" are reserved words.

#define PKT_MAX	1514	//Largest Ethernet frame we accept, without its 4 check bytes

public class CPktRd
{//One place in one packet.
  U8	*buf;		//First byte this reader may read
  I64	size,		//How many bytes it may read
	pos;		//How many it has read
  Bool	bad;		//TRUE after any attempt to read too much
};

public U0 PktRdInit(CPktRd *rd,U8 *buf,I64 size)
{//Start reading. "size" must come from the network card, never from the packet.
  rd->buf=buf;
  rd->size=0;
  rd->pos=0;
  rd->bad=TRUE;
  if (buf && size>=0 && size<=PKT_MAX) {
    rd->size=size;
    rd->bad=FALSE;
  }
}

public I64 PktLeft(CPktRd *rd)
{//Bytes not read yet.
  return rd->size-rd->pos;
}

public Bool PktHas(CPktRd *rd,I64 n)
{//Are there n more bytes? Every read goes through here. This is the key check.
//It compares n with what is left. Adding pos and n instead could overflow.
  if (rd->bad || n<0 || n>rd->size-rd->pos) {
    rd->bad=TRUE;
    return FALSE;
  }
  return TRUE;
}

public I64 PktU8(CPktRd *rd)
{//Read 1 byte. 0 if there is none.
  I64 res;
  if (!PktHas(rd,1))
    return 0;
  res=rd->buf[rd->pos];
  rd->pos+=1;
  return res;
}

public I64 PktU16(CPktRd *rd)
{//Read 2 bytes. Networks send the biggest byte first, PCs keep the smallest first.
  I64 res;
  if (!PktHas(rd,2))
    return 0;
  res=(rd->buf[rd->pos]<<8)|rd->buf[rd->pos+1];
  rd->pos+=2;
  return res;
}

public I64 PktU32(CPktRd *rd)
{//Read 4 bytes. The result is never negative.
  I64 hi,lo;
  if (!PktHas(rd,4))
    return 0;
  hi=PktU16(rd);
  lo=PktU16(rd);
  return (hi<<16)|lo;
}

public I64 PktMAC(CPktRd *rd)
{//Read a 6-byte network card address into one number.
  I64 hi,lo;
  if (!PktHas(rd,6))
    return 0;
  hi=PktU16(rd);
  lo=PktU32(rd);
  return (hi<<32)|lo;
}

public U0 PktSkip(CPktRd *rd,I64 n)
{//Step over n bytes.
  if (PktHas(rd,n))
    rd->pos+=n;
}

public U0 PktSub(CPktRd *rd,CPktRd *inner,I64 n)
{//Make a smaller reader for the next n bytes, and step over them here.
//Use it when a header says how long the next part is: the inner reader can't leave that part.
  inner->buf=NULL;
  inner->size=0;
  inner->pos=0;
  inner->bad=TRUE;
  if (PktHas(rd,n)) {
    inner->buf=rd->buf+rd->pos;
    inner->size=n;
    inner->bad=FALSE;
    rd->pos+=n;
  }
}

public U0 PktSeek(CPktRd *rd,I64 pos)
{//Go to another place in the same part. Only DNS names need this.
  if (pos<0 || pos>rd->size)
    rd->bad=TRUE;
  else
    rd->pos=pos;
}

public U0 PktInit2(CPktRd *rd2,CPktRd *rd,I64 pos)
{//A second reader for the same part, at another place.
  PktRdInit(rd2,rd->buf,rd->size);
  PktSeek(rd2,pos);
}

public I64 PktSum(CPktRd *rd,I64 sum0=0)
{//Internet checksum (RFC 1071) of all bytes not read yet. Doesn't move the reader.
//A part that includes its own correct checksum gives 0xFFFF.
  I64 i=rd->pos,res=sum0;
  if (rd->bad)
    return 0;
  while (i+1<rd->size) {
    res+=(rd->buf[i]<<8)|rd->buf[i+1];
    i+=2;
  }
  if (i<rd->size)	//Odd length: the last byte counts as the high half
    res+=rd->buf[i]<<8;
  while (res>>16)	//Add what overflowed 16 bits back in
    res=(res&0xFFFF)+(res>>16);
  return res;
}
