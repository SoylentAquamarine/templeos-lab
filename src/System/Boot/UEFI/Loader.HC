// The CalicOS UEFI loader in Calico C (docs/CALICO-C-UEFI.md, M4 to M6). It
// asks, chooses the video mode, shows the picture, reads the kernel, saves
// \TOSLOAD.TXT, leaves the firmware, tells the kernel what it needs to know and
// starts it. tools/build.sh compiles it into every image as EFI/BOOT/BOOTX64.EFI
// (docs/BUILD.md). The same source must give the same file: no date or number of
// the build in here.
//
// EfiCompile("::/System/Boot/UEFI/Loader.HC","::/Temp/Loader.EFI","efi_main");
//
// Like the C loader it changes the boot list of the computer it runs on, except
// when started from a removable disk. Try it in a virtual machine.
#include "::/System/Boot/UEFI/EFI.HH"
#include "::/System/Boot/UEFI/LayoutCheck.HC"
#include "::/System/Boot/UEFI/SplashArt.HC"
#include "::/System/Boot/UEFI/LdrKernel.HH"
#include "::/System/Boot/UEFI/LdrState.HC"
#include "::/System/Boot/UEFI/LdrMachine.HC"
#include "::/System/Boot/UEFI/LdrText.HC"
#include "::/System/Boot/UEFI/LdrFiles.HC"
#include "::/System/Boot/UEFI/LdrVideo.HC"
#include "::/System/Boot/UEFI/LdrSplash.HC"
#include "::/System/Boot/UEFI/LdrMenu.HC"
#include "::/System/Boot/UEFI/LdrVars.HC"
#include "::/System/Boot/UEFI/LdrNext.HC"
#include "::/System/Boot/UEFI/LdrKernel.HC"
#include "::/System/Boot/UEFI/LdrMap.HC"
#include "::/System/Boot/UEFI/LdrExit.HC"

#include "::/System/Boot/UEFI/LdrSlot.HC"

EFI_STATUS efiapi efi_main(EFI_HANDLE image,CEfiSystem *st)
{
  CLdr *l=LDR;
  CEfiLoadedImage *self;
  CHAR16 *bad;
  CLdrCpu cpu;
  U64i mode,trying,top,shell;
  l->st=st;
  l->bs=st->BootServices;
  l->rt=st->RuntimeServices;
  l->image=image;
  l->calls=LDR_CALLS;
  (*l->bs->SetWatchdogTimer)(0,0,0,0); //Or it resets the computer after 5 min
  LdrOwnHint; //Before LdrTextMode, which can change the mode
  LdrTextMode;
  l->stack_at=&mode;
  if (!(*l->bs->HandleProtocol)(image,EFI_GUID_LOADED_IMAGE,&self)) {
    l->self_lo=self->ImageBase;
    l->self_hi=l->self_lo+self->ImageSize;
  }
  l->quiet=1; //The boot list goes in the log only
  LdrOpenRoot;
  LdrStartRead;
  LdrPartNote;
  if (!l->start_keep)
    LdrAppleClear;
  LdrBootList;
  LdrNextBoot; //Another system, once? Then it restarts here
  mode=LdrMenu;
  //The kernel only knows 1, 2 and 3: what else was chosen goes in the mode word
  shell=mode==4;
  if (shell)
    mode=3;
  if (mode>=5) { //640x480 drawing, whatever \VIDEO.TXT says
    l->want_scaled=1;
    l->video_forced=1;
    if (mode==6)
      mode=3;
    else
      mode=1;
  }
  if (mode==1)
    l->own_ok=1;
  if (mode!=1 || l->start_text)
    LdrLoud; //These start with the text on the screen
  LdrVideoRead;
  l->quiet=mode==1 && !l->start_text; //No flash of text before the picture
  LdrVideoSet;
  l->quiet=0;
  if (mode==1) {
    if (!l->start_text)
      LdrSplash;
    if (!l->covered) { //Asked for the text, or no safe way to cover it
      l->covered=1;
      LdrReveal;
    }
  }
  LdrWho;
  trying=LdrSlotLoad(mode);
  if (l->start_dog && !trying && !(l->inf.mode&LDRm_SLOT_TRY)) {
    if (!l->inf.sig) //The kernel couldn't see the flag, and nobody would stop it
      LdrPuts(L"No picture handoff: no watchdog\n");
    else if (LdrDogArm(300)) {
      l->inf.mode|=LDRm_DOG;
      LdrPuts(L"Watchdog: restart in 5 minutes unless the desktop comes up\n");
    } else
      LdrPuts(L"STARTUP.TXT asks for a watchdog, but there is none here\n");
  }
  if (bad=LdrMapAlloc)
    LdrFail(bad,l->bad);
  if (bad=LdrPlacesCheck)
    LdrFail(bad,l->bad);
  // Where the firmware keeps its own tables, for computers that fail later.
  (*l->calls->cpu_tables)(&cpu);
  LdrPuts(L"CR3 ");
  LdrPutHex(cpu.cr3);
  LdrPuts(L" GDT ");
  LdrPutHex(cpu.gdt.base);
  LdrPuts(L" IDT ");
  LdrPutHex(cpu.idt.base);
  LdrPuts(L"\n");
  if (!LdrMapGet) { //For the log. The kernel gets the last one before the exit
    if (l->map_stride<sizeof(CEfiMemory))
      LdrFail(L"memory map entry too short",l->map_stride);
    top=LdrMapBuild(l->map,l->map_size,l->map_stride,l->kernel_at);
    LdrMapLog(l->kernel_at,top);
  }
  if (bad=LdrTablesBuild(LdrTop))
    LdrFail(bad,l->bad);
  LdrPuts(L"Own page tables at ");
  LdrPutHex(l->tables);
  LdrPuts(L"\nMap buffer ");
  LdrPutHex(l->map);
  LdrPuts(L", exiting boot services.\n");
  if (shell)
    l->inf.mode|=LDRm_SHELL;
  LdrLogSave;
  LdrSplashEnd;
  LdrExit;
  LdrStart(mode,trying);
  return EFI_ABORTED; //Never comes here
}

#include "::/System/Boot/UEFI/Sections.HC"
