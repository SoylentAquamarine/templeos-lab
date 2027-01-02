// CalicOS loader: where the kernel goes, and the places in Kernel.BIN.C the
// loader reads or fills in. Offsets count from the start of the file, which
// is 32 bytes (CBinFile) before SYS_KERNEL.
//
// They repeat CKernel in KernelA.HH, KStart16.HC and KStart32.HC, which an EFI
// project can't include. tools/check_kernel.py compares them on each build.
#define LDR_LOW_AT              0x1000  //First byte the kernel's start needs
#define LDR_KERNEL_AT           0x7C00  //BOOT_RAM_BASE
#define LDR_KERNEL_END          0x95000 //LDR_LOW_END less 0x2000 headroom
#define LDR_LOW_END             0x97000 //BOOT_RAM_LIMIT, the kernel's first stack
#define LDR_LOW_CLEAR           0x100000  //The kernel wants zeros from here
#define LDR_LOW_CLEAR_END       0x1000000 //at most up to here

#define LDRK_FILE_HDR           32   //sizeof(CBinFile)
#define LDRK_PATCH_OFF          16   //U64: the patch table's place in the file
#define LDRK_FILE_SIZE          24   //U64
#define LDRK_BOOT_SRC           36   //U32
#define LDRK_BOOT_BLK           40   //U32: the menu's digit
#define LDRK_PATCH_BASE         44   //U32: address of the patch table
#define LDRK_RUN_LEVEL          48   //U32
#define LDRK_BOOT_BASE          60   //U32: address of SYS_KERNEL
#define LDRK_E801               64   //2 x U16
#define LDRK_E820               68   //48 x CLdrE820
#define LDRK_PHYS               1028 //U64: end of physical memory
#define LDRK_GDT_PTR            1036 //CLdrGdtr
#define LDRK_PCI                1046 //U16: number of buses
#define LDRK_GDT                1056
#define LDRK_BOOT_DS            0x10 //Selectors
#define LDRK_BOOT_CS            0x20
#define LDRK_CS32               0x30 //Flat, for the way down from 64 bits
#define LDRK_CS64               0x40
#define LDRK_DS                 0x60 //Flat
#define LDRK_CS64_VAL           0x00209A0000000000 //Never patched: a mark

// KStart32.HC begins, aligned to 8, with ten U64 MEM_ variables that are 0 in
// the file. Behind them:
#define LDRK_MEM_SIZE           80
#define LDRK_MEM_INIT_FLAG      80   //U8
#define LDRK_MEM_INIT_VAL       81   //U8

// The kernel's table has 48 entries. The last two hold CLdrEfiInfo, the one
// before them the partition we were started from: U32 LDR_PART_SIG, then its 16
// bytes from the GPT. At least one zero entry before that ends the table.
#define LDR_E820_MAX            44
#define LDR_E820_PART           45
#define LDR_PART_SIG            0x54524150 //'PART'
#define LDR_E820_INFO           46
// CLdrEfiInfo.mode, also copied when GOP is absent (sig zero).
// Bits 0..2 remain video flags. Older loaders imply A and no slot trial.
#define LDRm_SLOT_B             8
#define LDRm_SLOT_TRY           16
#define LDRm_SLOT_OK            32 //This loader follows the record, and could read it
#define LDRm_LAYOUT             64 //Understands Boot layout 1
#define LDRm_HALF               128 //Understands "1920x1080/2" in VIDEO.TXT
#define LDRm_DOG                256 //The watchdog runs: stop it when the desktop is there
#define LDRm_SHELL              512 //Safe mode with the Calico C Shell, not the Command Prompt
#define LDR_RANGES              256  //Ranges taken from the firmware's map

#define LDR_SRC_HARDDRV         3    //BOOT_SRC_HARDDRV
#define LDR_RUN_16BIT           1    //RLF_16BIT
#define LDR_RUN_VGA             2    //RLF_VGA: there is a screen to draw on
