// Minimal UEFI definitions for the TempleOS loader (only what it uses).
#pragma once
typedef unsigned long long UINT64;
typedef long long INT64;
typedef unsigned int UINT32;
typedef unsigned short UINT16;
typedef unsigned char UINT8;
typedef UINT64 UINTN;
typedef UINT16 CHAR16;
typedef UINT64 EFI_STATUS;
typedef void *EFI_HANDLE;
typedef void *EFI_EVENT;
#define EFIAPI __attribute__((ms_abi))
#define EFI_SUCCESS 0
#define EFI_BUFFER_TOO_SMALL (0x8000000000000000ULL | 5)

typedef struct { UINT32 a; UINT16 b, c; UINT8 d[8]; } EFI_GUID;

typedef struct {
  UINT64 Signature;
  UINT32 Revision, HeaderSize, CRC32, Reserved;
} EFI_TABLE_HEADER;

typedef struct { UINT16 ScanCode; CHAR16 UnicodeChar; } EFI_INPUT_KEY;

typedef struct EFI_SIMPLE_TEXT_INPUT_PROTOCOL {
  void *Reset;
  EFI_STATUS(EFIAPI *ReadKeyStroke)(struct EFI_SIMPLE_TEXT_INPUT_PROTOCOL *, EFI_INPUT_KEY *);
  EFI_EVENT WaitForKey;
} EFI_SIMPLE_TEXT_INPUT_PROTOCOL;

typedef struct EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL {
  void *Reset;
  EFI_STATUS(EFIAPI *OutputString)(struct EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *, CHAR16 *);
  void *TestString, *QueryMode, *SetMode, *SetAttribute;
  EFI_STATUS(EFIAPI *ClearScreen)(struct EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *);
} EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL;

typedef struct {
  UINT32 Type;
  UINT64 PhysicalStart, VirtualStart, NumberOfPages, Attribute;
} EFI_MEMORY_DESCRIPTOR;

enum {
  EfiReservedMemoryType, EfiLoaderCode, EfiLoaderData, EfiBootServicesCode,
  EfiBootServicesData, EfiRuntimeServicesCode, EfiRuntimeServicesData,
  EfiConventionalMemory, EfiUnusableMemory, EfiACPIReclaimMemory,
  EfiACPIMemoryNVS, EfiMemoryMappedIO, EfiMemoryMappedIOPortSpace,
  EfiPalCode, EfiPersistentMemory
};
enum { AllocateAnyPages, AllocateMaxAddress, AllocateAddress };

typedef struct {
  EFI_TABLE_HEADER Hdr;
  void *RaiseTPL, *RestoreTPL;
  EFI_STATUS(EFIAPI *AllocatePages)(UINTN Type, UINTN MemType, UINTN Pages, UINT64 *Addr);
  EFI_STATUS(EFIAPI *FreePages)(UINT64 Addr, UINTN Pages);
  EFI_STATUS(EFIAPI *GetMemoryMap)(UINTN *Size, EFI_MEMORY_DESCRIPTOR *Map, UINTN *Key,
                                   UINTN *DescSize, UINT32 *DescVer);
  EFI_STATUS(EFIAPI *AllocatePool)(UINTN MemType, UINTN Size, void **Buf);
  EFI_STATUS(EFIAPI *FreePool)(void *Buf);
  void *CreateEvent, *SetTimer, *WaitForEvent, *SignalEvent, *CloseEvent, *CheckEvent;
  void *InstallProtocolInterface, *ReinstallProtocolInterface, *UninstallProtocolInterface;
  EFI_STATUS(EFIAPI *HandleProtocol)(EFI_HANDLE, EFI_GUID *, void **);
  void *Reserved, *RegisterProtocolNotify, *LocateHandle, *LocateDevicePath,
      *InstallConfigurationTable;
  void *LoadImage, *StartImage, *Exit, *UnloadImage;
  EFI_STATUS(EFIAPI *ExitBootServices)(EFI_HANDLE, UINTN MapKey);
  void *GetNextMonotonicCount;
  EFI_STATUS(EFIAPI *Stall)(UINTN Microseconds);
  EFI_STATUS(EFIAPI *SetWatchdogTimer)(UINTN, UINT64, UINTN, CHAR16 *);
  void *ConnectController, *DisconnectController;
  void *OpenProtocol, *CloseProtocol, *OpenProtocolInformation;
  void *ProtocolsPerHandle, *LocateHandleBuffer;
  EFI_STATUS(EFIAPI *LocateProtocol)(EFI_GUID *, void *, void **);
} EFI_BOOT_SERVICES;

typedef struct {
  EFI_TABLE_HEADER Hdr;
  CHAR16 *FirmwareVendor;
  UINT32 FirmwareRevision;
  EFI_HANDLE ConsoleInHandle;
  EFI_SIMPLE_TEXT_INPUT_PROTOCOL *ConIn;
  EFI_HANDLE ConsoleOutHandle;
  EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *ConOut;
  EFI_HANDLE StandardErrorHandle;
  void *StdErr;
  void *RuntimeServices;
  EFI_BOOT_SERVICES *BootServices;
  UINTN NumberOfTableEntries;
  void *ConfigurationTable;
} EFI_SYSTEM_TABLE;

typedef struct {
  UINT32 Revision;
  EFI_HANDLE ParentHandle;
  EFI_SYSTEM_TABLE *SystemTable;
  EFI_HANDLE DeviceHandle;
  void *FilePath, *Reserved;
  UINT32 LoadOptionsSize;
  void *LoadOptions, *ImageBase;
  UINT64 ImageSize;
} EFI_LOADED_IMAGE_PROTOCOL;

typedef struct EFI_FILE_PROTOCOL {
  UINT64 Revision;
  EFI_STATUS(EFIAPI *Open)(struct EFI_FILE_PROTOCOL *, struct EFI_FILE_PROTOCOL **, CHAR16 *,
                           UINT64 Mode, UINT64 Attr);
  EFI_STATUS(EFIAPI *Close)(struct EFI_FILE_PROTOCOL *);
  void *Delete;
  EFI_STATUS(EFIAPI *Read)(struct EFI_FILE_PROTOCOL *, UINTN *, void *);
  void *Write, *GetPosition, *SetPosition;
  EFI_STATUS(EFIAPI *GetInfo)(struct EFI_FILE_PROTOCOL *, EFI_GUID *, UINTN *, void *);
} EFI_FILE_PROTOCOL;

typedef struct EFI_SIMPLE_FILE_SYSTEM_PROTOCOL {
  UINT64 Revision;
  EFI_STATUS(EFIAPI *OpenVolume)(struct EFI_SIMPLE_FILE_SYSTEM_PROTOCOL *, EFI_FILE_PROTOCOL **);
} EFI_SIMPLE_FILE_SYSTEM_PROTOCOL;

typedef struct {
  UINT64 Size, FileSize, PhysicalSize;
  UINT8 times[48];
  UINT64 Attribute;
} EFI_FILE_INFO;

typedef struct {
  UINT32 Version, HorizontalResolution, VerticalResolution, PixelFormat;
  UINT32 RedMask, GreenMask, BlueMask, ReservedMask;
  UINT32 PixelsPerScanLine;
} EFI_GOP_MODE_INFO;

typedef struct {
  UINT32 MaxMode, Mode;
  EFI_GOP_MODE_INFO *Info;
  UINTN SizeOfInfo;
  UINT64 FrameBufferBase;
  UINTN FrameBufferSize;
} EFI_GOP_MODE;

typedef struct EFI_GOP {
  EFI_STATUS(EFIAPI *QueryMode)(struct EFI_GOP *, UINT32, UINTN *, EFI_GOP_MODE_INFO **);
  EFI_STATUS(EFIAPI *SetMode)(struct EFI_GOP *, UINT32);
  void *Blt;
  EFI_GOP_MODE *Mode;
} EFI_GOP;
