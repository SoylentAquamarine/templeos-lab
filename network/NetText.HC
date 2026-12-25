#help_index "Network"
//NetText.HC - show text from the network without letting it do anything.
//
//WHY: on the TempleOS screen, a dollar sign begins a command. Text can contain buttons and macros
//that run code when clicked, or even draw over other things. So a web page or a message printed
//the normal way could plant a trap. All text from outside MUST be shown with NetShow().

public I64 NetTextSafe(U8 *dst,U8 *src,I64 n)
{//Make n bytes harmless: only plain characters, new lines and tabs. Dollar signs are doubled, which
//means "a real dollar sign". dst needs 2*n+1 bytes. Returns the length.
  U8 *start0=dst;
  I64 ch;
  while (n-->0) {
    ch=*src++;
    if (ch=='$$') {
      *dst++='$$';
      *dst++='$$';
    } else if (ch=='\n' || ch=='\t' || 32<=ch<=126)
      *dst++=ch;
    else if (ch!='\r')
      *dst++='.';			//Also ends of strings: they can't hide what follows
  }
  *dst=0;
  return dst-start0;
}

public U0 NetShow(U8 *src,I64 n)
{//Print text that came from the network, safely.
  U8 *st=MAlloc(2*n+1);
  NetTextSafe(st,src,n);
  "%s",st;				//Never as the format itself: that would obey % signs
  Free(st);
}

public I64 NetFetch(U8 *name,U8 *path="/",I64 port=80,I64 most=20000)
{//Show what a web server answers, as plain text, up to "most" bytes. Not a browser yet: no links, no
//pictures, no encryption. Returns the number of bytes, or -1.
  I64 c,n,res=0;
  U8 *ask,*buf;
  if ((c=TCPConnect(name,port))<0) {
    "%s\n",TCPError;
    return -1;
  }
  ask=MStrPrint("GET %s HTTP/1.0\r\nHost: %s\r\nConnection: close\r\n\r\n",path,name);
  TCPSend(c,ask,StrLen(ask));
  Free(ask);
  buf=MAlloc(4096);
  while (res<most && (n=TCPRecv(c,buf,4096))>0) {
    NetShow(buf,n);
    res+=n;
  }
  if (n<0)
    "\n%s\n",TCPError(c);
  Free(buf);
  TCPClose(c);
  return res;
}
