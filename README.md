# Parallels Tools on modern Gentoo (Apple Silicon / aarch64)

These replace the old Miriup/parallels-overlay scripts, which were written for
x86 + Parallels Tools v12 (2017) and the pre-2020 `/usr/portage` layout. They
do NOT use that dead overlay. Instead they drive Parallels' OWN official ARM
installer (the one on the Tools CD), with checkpoints.

## Why not just rewrite the overlay's import script?
The overlay's `import-parallels-tools.sh` only *copies* files off the Tools CD
so version-locked ebuilds can build them. It is pinned to one exact tools
version and to x86. On Apple Silicon there is no matching ebuild, so the glue
script has nothing useful to feed. The actual hard part — and the only part
that matters — is compiling Parallels' kernel modules against your kernel.
That's what these scripts focus on.

## Order of use

1. In the Parallels app on the Mac:  Actions -> Install Parallels Tools
   (this attaches the Tools ISO as a virtual CD).

2. In the Gentoo VM, as root:

       ./install-parallels-tools.sh

   It will: check arch/kernel, ensure kernel sources are present and prepared,
   mount the Tools CD, find Parallels' `install` script, and run it.

3. If it FAILS during kernel-module compilation (common on new kernels):

       ./troubleshoot-parallels.sh

   It applies the known newer-kernel source patch to prl_fs and repacks, then
   tells you the retry command.

4. Reboot, then verify:

       lsmod | grep prl

## Honest expectations
- You are on kernel 6.18, which is very new. Proprietary Parallels modules
  often lag kernel API changes; the build may fail with an error the known
  patch does not cover. If so, capture the EXACT compiler error — that's the
  only way to find the next patch.
- If all you want is dynamic resolution and a working mouse, you may already
  have most of that from Parallels' virtio/virtual GPU support under Xorg,
  without the proprietary tools. Worth confirming before fighting the modules.
- These scripts run third-party proprietary code (Parallels' installer). That's
  inherent to what Parallels Tools is; nothing here changes that.

## Credit
Inspired by the original (x86, Parallels Tools v12) overlay by Miriup:
https://github.com/Miriup/parallels-overlay
This project is a ground-up rewrite for modern Gentoo and Apple Silicon and
shares no code with it.

## License & disclaimer
These scripts are released under the MIT License (see LICENSE).

Parallels(R) and Parallels Tools are proprietary software owned by Parallels
International GmbH. This project does NOT include, redistribute, or modify
Parallels Tools binaries — it only automates running Parallels' own installer
that ships on the Tools CD. You must have a valid Parallels Desktop license.
Provided as-is, with no warranty; running proprietary kernel modules against
unsupported kernels can fail or misbehave. Use at your own risk.
