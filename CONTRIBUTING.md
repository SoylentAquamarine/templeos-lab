# How changes are made

- `main` always holds the last version that passed its tests.
- Each change to TempleOS gets its own branch, with one topic per branch and small commits that say what changed and why.
- Before merging: rebuild the kernel and compiler, boot the result, and run the programs in [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md). Anything that worked on the original must still work.
- Changes are merged through a pull request, so the reason and the test results stay on record.
- Known good versions are tagged. The matching virtual machine is saved as a snapshot.
- History is never rewritten. Mistakes are undone with a new commit (`git revert`), so they can be learned from.

## Checkpoints

| Git tag | VM snapshot | What it is |
|---|---|---|
| `baseline-5.03` | `clean-install`, `rebuilt-stock` | Unmodified TempleOS 5.03, with test results |

To return the virtual machine to a checkpoint:

```bash
VBoxManage snapshot TempleOS restore rebuilt-stock
```
