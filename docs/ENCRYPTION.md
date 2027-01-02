# Drive encryption, TPM and key backup

Asked for by Steve, 30 December 2026. Roadmap item 13a. A first design, meant to be simple and to change. Nothing is built yet, and there is no TPM driver in CalicOS so far.

## What it is for

Someone takes the drive out, or finds the stick, and puts it in another computer. They should see nothing but noise.

**What it doesn't do:** it doesn't protect a computer that is on and unlocked. That is the work of ring 3 and accounts ([PROTECTION.md](PROTECTION.md)). Each person's own vault, planned there, stays: the drive's encryption keeps strangers out, the vault keeps people on the same computer apart.

## In plain words

- The drive is locked with a long random key, made once. That key never changes and is never typed.
- The key itself is kept on the drive in locked boxes. Each box holds the same key and has its own way to open it: a password, a recovery code, or the TPM. Opening one is enough.
- Changing a password makes a new box. The drive doesn't have to be encrypted again.

**The TPM** is a small safe inside the computer. It can hold the key and give it out only on the same computer, started with the same unchanged CalicOS. Put the drive in another computer and there is no key.

| Computer | TPM |
|---|---|
| HP (Ryzen 7) | Expected, inside the processor. To check in its firmware settings |
| MacBook Pro (Core 2 Duo) | None. It uses a password at start-up |
| QEMU | Yes, with the separate program [swtpm](https://qemu.readthedocs.io/en/master/specs/tpm.html) |
| VirtualBox | From version 7, a setting of the virtual computer. To check on ours |

## The choices

| Part | Choice | Why |
|---|---|---|
| Where | Between the file system and the disk drivers, in `BlkRead` and `BlkWrite` (`Kernel/BlkDev/DskBlk.HC`) | One place. Works for SATA, NVMe and USB, and for every file system we have |
| Cipher | AES-256-XTS, the usual one for drives | Known, with published test values. Never one of our own. To write in Calico C: we have no AES yet |
| If that is too slow on the MacBook | [Adiantum](https://source.android.com/docs/security/features/encryption/adiantum), made for processors without AES instructions | Mostly ChaCha and Poly1305, which our SSH server already has. Measure first |
| Password to key | Argon2id, the same as for accounts | One copy of the code |
| Start-up | The small start partition with loader and kernel stays readable. The kernel asks for the password, or the TPM, before it opens C | The loader needs no encryption of its own |
| Format | One page at the start of the drive, written down here exactly, with a second copy at the end | A damaged first page must not cost the whole drive |

**A rescue tool comes with it:** a small Python script in `tools/` that opens such a drive on Linux with the password. So the data can be reached even when CalicOS doesn't start, and it proves that the format is what this page says.

## Order

Sticks first, the start-up drive last, because a mistake there costs the whole system.

1. [ ] AES-256-XTS and Argon2id in Calico C, each tested with its published values. Random numbers good enough for keys, or it refuses (`NetRand.HC`)
2. [ ] **Encrypt a USB stick:** choose the stick, choose a password, and it is wiped and made new. Plug it in and a window asks for the password
3. [ ] The Python rescue tool
4. [ ] **Key backup**, see below
5. [ ] Encrypt a second drive or partition, such as D
6. [ ] **TPM driver**, for version 2.0. Two kinds of connection: CRB, usual for the ones inside processors, and [TIS](https://docs.kernel.org/6.16/security/tpm/tpm_tis.html), used by separate chips. The ACPI tables say which. First only: find it, say so, get random numbers from it. QEMU has both kinds
7. [ ] Encrypt C on a fresh install, first with a password at start-up. In QEMU, then on a spare disk
8. [ ] The TPM opens C, with the password always there as the second way
9. [ ] Encrypt a drive that already has files on it, without losing them when the power goes. The hardest one, so last

The HP and the MacBook stay unencrypted until step 7 has worked for a while on a spare disk. Before anyone trusts it with real data: the storage review in the [roadmap](../docs/ROADMAP-BACKGROUND.md#file-system-review).

## Backing up the keys

Steve's idea: an encrypted USB stick that holds the keys.

- **Make it:** Control Panel > Encryption > Back up keys. Put in a stick, choose a password for it, and it is encrypted and gets a copy of the key of each drive you pick
- **Use it:** when a drive doesn't open, put in the stick, give the stick's password, and the drive opens. Then choose a new password for the drive
- **The stick's password must be one you still know when everything else is lost.** Otherwise it is a locked box with its own key inside. The window says this in plain words
- **As a second way, a recovery code** on paper, shown once when a drive is encrypted. A stick can break, paper doesn't
- Encrypting isn't finished until one of the two has been made **and tried**. The program asks for the code or the stick once, to see that it works
- The stick opens those drives for whoever has it and its password. So it isn't kept with the computer
- A drive that was wiped or given away is taken off the stick

## Control Panel > Encryption

- [ ] Every drive and stick, with its state: open, locked, not encrypted
- [ ] Encrypt, lock now, change password
- [ ] The ways a drive can be opened, and remove or add one. The last one can't be removed
- [ ] Back up keys, restore, and when the last backup was made
- [ ] TPM: found or not, in use or not
- [ ] Only an administrator can use this page. A person can still encrypt their own stick

## Things to watch

- **An update changes CalicOS, so the TPM no longer recognises it.** The updater tells the TPM about the new version before the restart. If that goes wrong, the password is asked for. Nobody is locked out by an update. While we change CalicOS every day, the TPM is only used in tests
- **The TPM alone means the computer opens its drive by itself.** Someone who steals the whole computer gets as far as the login screen. For a laptop, TPM and a short code together is the better choice
- For the TPM to know that CalicOS is unchanged, the loader has to report the kernel to it before starting it. That is a small addition to the UEFI loader
- Keys are wiped from memory when a drive is locked and when the computer shuts down. They never go into a log, a crash screen or a report
- No password and no recovery means the data is gone. There is no back door, and the window says so before it starts
