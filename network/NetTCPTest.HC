//NetTCPTest.HC - tests TCP against real Linux. Run it with tools/net-tcp.sh.
//
//A bad network is imitated INSIDE TempleOS, between the card driver and the Net task: packets are
//lost, repeated and swapped, in both directions. The code under test is not changed for that.
//The other side is tools/net_tcp_server.py, which runs in TempleNet.
//
//Every byte is checked. Byte number i of a file is always TtByte(i).

I64 tt_loss=0,tt_dup=0,tt_swap=0,tt_hurt=0;	//Out of 1000
Bool (*tt_send)(CHwDev *hw,U8 *buf,I64 size);
I64 (*tt_recv)(CHwDev *hw,U8 *dst,I64 max);
U8 tt_held[NET_BUF];
I64 tt_held_len=0;
U8 *tt_why="";			//More about the last failure

I64 TtByte(I64 i)
{
  return (i*7+(i>>8)*13+(i>>16)*31+5)&0xFF;
}

Bool TtSend(CHwDev *hw,U8 *buf,I64 size)
{
  Bool res;
  if (NtRnd(1000)<tt_loss)
    return TRUE;			//"Sent", but it never arrives
  res=(*tt_send)(hw,buf,size);
  if (NtRnd(1000)<tt_dup)
    (*tt_send)(hw,buf,size);
  return res;
}

I64 TtRecv(CHwDev *hw,U8 *dst,I64 max)
{
  I64 n,n2;
  if (tt_held_len) {			//The copy or the late one
    n=tt_held_len;
    tt_held_len=0;
    MemCpy(dst,tt_held,n);
    return n;
  }
  n=(*tt_recv)(hw,dst,max);
  if (n<=0)
    return n;
  if (NtRnd(1000)<tt_loss)
    return -1;
  if (NtRnd(1000)<tt_hurt)
    dst[NtRnd(n)]^=1<<NtRnd(8);		//One wrong bit. The checksum must notice.
  if (NtRnd(1000)<tt_dup) {
    MemCpy(tt_held,dst,n);
    tt_held_len=n;
  } else if (NtRnd(1000)<tt_swap) {
    MemCpy(tt_held,dst,n);
    n2=(*tt_recv)(hw,dst,max);
    if (n2>0) {
      tt_held_len=n;
      return n2;
    }
    MemCpy(dst,tt_held,n);
  }
  return n;
}

U0 TtBad(I64 loss,I64 dup,I64 swap,I64 hurt)
{
  tt_loss=loss;
  tt_dup=dup;
  tt_swap=swap;
  tt_hurt=hurt;
}

U8 *TtGet(I64 len,I64 nap=0)
{//Receive len bytes and check each one. nap: read slowly, so that our window closes.
  U8 buf[5000],st[32];
  I64 c=TCPConnect("10.77.0.1",7001,60000),n,i,got=0;
  if (c<0)
    return TCPError;
  StrPrint(st,"%d\n",len);
  TCPSend(c,st,StrLen(st));
  while ((n=TCPRecv(c,buf,NtRnd(5000)+1,120000))>0) {
    for (i=0;i<n;i++)
      if (buf[i]!=TtByte(got+i)) {
	TCPAbort(c);
	return "WRONG BYTE";
      }
    got+=n;
    if (nap && !NtRnd(4))
      Sleep(nap);
  }
  if (n<0) {
    if (!*TCPError(c)) {
      TCPAbort(c);
      return "nothing came";
    }
    tt_why=TCPError(c);
    TCPClose(c);
    return "broken";
  }
  TCPClose(c);
  if (got!=len)
    return "WRONG LENGTH";
  return "ok";
}

U8 *TtPut(I64 len,I64 port)
{//Send len bytes. The server checks them and says so.
  U8 buf[5000],st[32];
  I64 c=TCPConnect("10.77.0.1",port,60000),n,i,done=0;
  if (c<0)
    return TCPError;
  StrPrint(st,"%d\n",len);
  TCPSend(c,st,StrLen(st));
  while (done<len) {
    n=MinI64(len-done,NtRnd(5000)+1);
    for (i=0;i<n;i++)
      buf[i]=TtByte(done+i);
    if (TCPSend(c,buf,n,120000)!=n) {
      tt_why=TCPError(c);
      TCPAbort(c);
      return "send stopped";
    }
    done+=n;
  }
  n=TCPRecv(c,st,2,120000);
  tt_why=TCPError(c);
  TCPClose(c);
  if (n<1)
    return "no verdict";
  if (*st!='O')
    return "SERVER SAYS WRONG";
  return "ok";
}

I64 tt_fail=0;
U0 TtLine(U8 *what,U8 *res,U8 *want,F64 t0,I64 bytes=0)
{
  U8 *verdict="PASS";
  if (StrCmp(res,want)) {
    verdict="FAIL";
    tt_fail++;
  }
  NtPrint("%-4s %-34s %-22s %6.1f s",verdict,what,res,tS-t0);
  if (bytes)
    NtPrint(" %7d KB/s",ToI64(bytes/1024/(tS-t0)));
  NtPrint("\n");
}

I64 tt_par_done;
U0 TtPar(U8 *)
{
  if (!StrCmp(TtGet(300000),"ok"))
    tt_par_done+=100;
  tt_par_done++;
}

U0 TtStart()
{
  NtSerInit;
  tt_send=net.hw->driver->net_send;
  tt_recv=net.hw->driver->net_recv;
  net.hw->driver->net_send=&TtSend;
  net.hw->driver->net_recv=&TtRecv;
  tt_fail=0;
}

U0 TtStop()
{
  TtBad(0,0,0,0);
  net.hw->driver->net_send=tt_send;
  net.hw->driver->net_recv=tt_recv;
}

U0 NetTCPTest1()
{//A good network
  F64 t0;
  I64 i,ok;
  U8 *r;
  TtStart;
  t0=tS; r=TtGet(0);		TtLine("receive nothing",r,"ok",t0);
  t0=tS; r=TtGet(1);		TtLine("receive 1 byte",r,"ok",t0);
  t0=tS; r=TtGet(5000000);	TtLine("receive 5 MB",r,"ok",t0,5000000);
  t0=tS; r=TtPut(0,7002);	TtLine("send nothing",r,"ok",t0);
  t0=tS; r=TtPut(1,7002);	TtLine("send 1 byte",r,"ok",t0);
  t0=tS; r=TtPut(5000000,7002);	TtLine("send 5 MB",r,"ok",t0,5000000);
  t0=tS; r=TtGet(400000,30);	TtLine("we read slowly",r,"ok",t0);
  t0=tS; r=TtPut(300000,7003);	TtLine("the other side reads slowly",r,"ok",t0);
  t0=tS;
  for (i=ok=0;i<30;i++)
    if (!StrCmp(TtGet(100+i),"ok"))
      ok++;
  if (ok==30)
    r="ok";
  else
    r="some failed";
  TtLine("30 short connections in a row",r,"ok",t0);
  t0=tS;
  tt_par_done=0;
  for (i=0;i<4;i++)
    Spawn(&TtPar,NULL,"TtPar",,Fs,0x20000);
  for (i=0;i<60000 && tt_par_done%100<4;i++)
    Sleep(1);
  if (tt_par_done==404)
    r="ok";
  else
    r="some failed";
  TtLine("4 connections at once",r,"ok",t0);
  t0=tS; i=TCPConnect("10.77.0.1",7999);
  TtLine("a port where nobody listens",TCPError,"The other machine refused the connection.",t0);
  t0=tS; i=TCPConnect("10.77.0.200",80);
  TtLine("an address nobody has",TCPError,"That machine doesn't answer.",t0);
  t0=tS; i=TCPConnect("8.8.8.8",80);
  TtLine("outside the fence",TCPError,"That address is outside the test network.",t0);
  t0=tS; i=TCPConnect("10.77.0.1",7004);
  Sleep(500);
  TtLine("the other side breaks it off",TCPError(i),"The other machine broke the connection.",t0);
  TCPClose(i);
  NtPrint("FAILED %d\nDONE\n",tt_fail);
  TtStop;
}

U0 NetTCPTest2(I64 kb=300)
{//Bad networks
  F64 t0;
  U8 *r;
  TtStart;
  TtBad(10,10,10,0);
  t0=tS; r=TtGet(kb*1024);	TtLine("receive, 1% lost, twice, swapped",r,"ok",t0,kb*1024);
  t0=tS; r=TtPut(kb*1024,7002);	TtLine("send, 1% lost, twice, swapped",r,"ok",t0,kb*1024);
  TtBad(50,50,50,0);
  t0=tS; r=TtGet(kb*1024);	TtLine("receive, 5% of each",r,"ok",t0,kb*1024);
  t0=tS; r=TtPut(kb*1024,7002);	TtLine("send, 5% of each",r,"ok",t0,kb*1024);
  TtBad(0,0,0,50);
  t0=tS; r=TtGet(kb*1024);	TtLine("receive, 5% with a wrong bit",r,"ok",t0,kb*1024);
  TtBad(150,50,50,20);
  t0=tS; r=TtGet(100000);	TtLine("receive 100 KB, 15% lost",r,"ok",t0,100000);
  t0=tS; r=TtPut(100000,7002);	TtLine("send 100 KB, 15% lost",r,"ok",t0,100000);
  NtPrint("FAILED %d\nDONE\n",tt_fail);
  TtStop;
}

U0 NetTCPTest3()
{//While Linux sends forged resets. See net-tcp.sh.
  F64 t0;
  U8 *r;
  TtStart;
  t0=tS; r=TtGet(60000000,1);	TtLine("receive 60 MB under forged resets",r,"ok",t0,60000000);
  NtPrint("FAILED %d\nDONE\n",tt_fail);
  TtStop;
}

U0 NetTCPTest4(I64 cnt=1000)
{//Many connections on a poor network. Memory in use must be the same before and after.
  F64 t0;
  I64 i,ok=0,mem0,mem1;
  U8 *r;
  TtStart;
  TtBad(5,5,5,0);
  for (i=0;i<20;i++)			//The first ones may set things aside for good
    TtGet(1000);
  mem0=sys_code_bp->used_u8s;
  t0=tS;
  for (i=0;i<cnt;i++) {
    if (i&1)
      r=TtPut(NtRnd(3000),7002);
    else
      r=TtGet(NtRnd(3000));
    if (!StrCmp(r,"ok"))
      ok++;
    else
      NtPrint("  number %d: %s. %s\n",i,r,tt_why);
  }
  mem1=sys_code_bp->used_u8s;
  r="ok";
  if (ok!=cnt)
    r="some failed";
  TtLine("many connections, 0.5% of each fault",r,"ok",t0);
  r="ok";
  if (mem1-mem0>=0x10000)
    r="MEMORY LEAK";
  TtLine("memory in use afterwards",r,"ok",t0);
  NtPrint("  %d connections, %d right, memory grew by %d bytes\n",cnt,ok,mem1-mem0);
  NtPrint("FAILED %d\nDONE\n",tt_fail);
  TtStop;
}
