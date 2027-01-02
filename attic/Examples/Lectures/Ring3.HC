/*CalicOS and its programs run in ring 0.
A program in ring 3 has only its own
memory and the system calls the kernel
gives it.  See $LK,"Ring3.HC",A="FI:::/System/Kernel/Ring3.HC"$.

The first program prints a line with a
system call and ends with the number 42.
The second reads kernel memory: a page
fault (14) ends it, and nothing else.
*/

U8 r3d_hello[54]={
  0x48,0x8D,0x35,0x1D,0,0,0,	//LEA RSI,[text]
  0xBF,1,0,0,0,			//MOV EDI,1	Output
  0xBA,18,0,0,0,		//MOV EDX,18	Length
  0xB8,1,0,0,0,			//MOV EAX,1	Write
  0x0F,0x05,			//SYSCALL
  0xBF,42,0,0,0,		//MOV EDI,42
  0xB8,60,0,0,0,		//MOV EAX,60	Exit
  0x0F,0x05,			//SYSCALL
  'h','e','l','l','o',' ','f','r','o','m',' ','r','i','n','g',' ','3','\n'};

U8 r3d_peek[8]={0x48,0x8B,0x04,0x25,0,0,0x10,0}; //MOV RAX,[0x100000]

U0 Ring3Demo()
{
  "Result:%d\n",R3Run(r3d_hello,sizeof(r3d_hello));
  "Result:%d\n",R3Run(r3d_peek,sizeof(r3d_peek));
}

Ring3Demo;
