#!/usr/bin/env bash
#
# install-parallels-tools.sh
# ---------------------------
# A modern, self-contained replacement for the Miriup/parallels-overlay
# scripts, adapted for current Gentoo (no /usr/portage paths) and for
# Apple Silicon (aarch64) guests.
#
# It does NOT use the dead x86 overlay. Instead it mounts the Parallels
# Tools CD that Parallels itself attaches, and runs Parallels' own
# official ARM installer, with clear checkpoints so you see exactly
# where things succeed or fail.
#
# Run as root.
#
set -u  # treat unset vars as errors; we deliberately do NOT use -e so we
        # can print friendly messages on failure instead of dying silently.

# ---- pretty output helpers --------------------------------------------------
c_red=$'\e[31m'; c_grn=$'\e[32m'; c_yel=$'\e[33m'; c_blu=$'\e[34m'; c_rst=$'\e[0m'
info()  { echo "${c_blu}::${c_rst} $*"; }
ok()    { echo "${c_grn}OK:${c_rst} $*"; }
warn()  { echo "${c_yel}WARN:${c_rst} $*"; }
err()   { echo "${c_red}ERROR:${c_rst} $*" 1>&2; }
die()   { err "$*"; exit 1; }

# ---- 0. sanity checks -------------------------------------------------------
[ "$(id -u)" -eq 0 ] || die "Run this as root (e.g. with sudo or as root)."

ARCH="$(uname -m)"
KVER="$(uname -r)"
info "Detected architecture: ${ARCH}"
info "Detected running kernel: ${KVER}"

if [ "${ARCH}" = "aarch64" ]; then
    warn "You are on ARM (Apple Silicon). Parallels ARM tools are proprietary"
    warn "and may fail to build kernel modules against very new kernels."
    warn "If the module build fails, that is a Parallels-vs-kernel issue, not"
    warn "this script. See troubleshoot-parallels.sh afterwards."
fi

# ---- 1. locate kernel sources (needed to build modules) ---------------------
# The Parallels installer compiles kernel modules, so it needs configured
# kernel sources matching the running kernel.
KSRC="/usr/src/linux"
if [ ! -d "${KSRC}" ]; then
    err "No kernel sources at ${KSRC}."
    err "On a *-dist-bin (distribution kernel) install you likely need the"
    err "matching sources. Install them, e.g.:"
    err "    emerge --ask sys-kernel/gentoo-sources"
    err "    eselect kernel list   # then: eselect kernel set <N>"
    err "and make sure /usr/src/linux/.config exists and matches ${KVER}."
    die "Cannot continue without kernel sources."
fi
if [ ! -f "${KSRC}/.config" ]; then
    warn "${KSRC}/.config is missing. Trying to recover it from /proc..."
    if [ -f /proc/config.gz ]; then
        zcat /proc/config.gz > "${KSRC}/.config" && ok "Recovered .config from /proc/config.gz"
    else
        die "No ${KSRC}/.config and no /proc/config.gz. Configure your kernel sources first."
    fi
fi
# Prepare the source tree so external modules can build against it.
info "Preparing kernel source tree (modules_prepare)..."
make -C "${KSRC}" modules_prepare >/dev/null 2>&1 \
    && ok "Kernel source tree prepared." \
    || warn "modules_prepare returned non-zero; continuing, but module build may fail."

# ---- 2. find / mount the Parallels Tools CD ---------------------------------
MNT="/mnt/cdrom"
mkdir -p "${MNT}"

is_mounted() { mountpoint -q "${MNT}"; }

if ! is_mounted; then
    info "Parallels Tools CD not mounted at ${MNT}. Attempting to mount..."
    DEV=""
    for d in /dev/cdrom /dev/sr0 /dev/sr1; do
        [ -b "$d" ] && { DEV="$d"; break; }
    done
    if [ -z "${DEV}" ]; then
        err "No CD device found (/dev/cdrom, /dev/sr0...)."
        err "In the Parallels menu on the Mac: Actions -> Install Parallels Tools,"
        err "which attaches the tools ISO as a virtual CD, then re-run this script."
        die "No Parallels Tools media available."
    fi
    mount -o ro "${DEV}" "${MNT}" 2>/dev/null \
        && ok "Mounted ${DEV} at ${MNT}" \
        || die "Failed to mount ${DEV}. Try: mount ${DEV} ${MNT}"
else
    ok "Parallels Tools CD already mounted at ${MNT}"
fi

# ---- 3. locate the official Parallels installer -----------------------------
# Parallels ships an 'install' script at the root of the CD that picks the
# right arch automatically. We just call it.
PRL_INSTALL=""
for cand in "${MNT}/install" "${MNT}/installer/install"; do
    [ -f "$cand" ] && { PRL_INSTALL="$cand"; break; }
done

if [ -z "${PRL_INSTALL}" ]; then
    err "Could not find Parallels' own 'install' script on the CD."
    err "Contents of ${MNT}:"
    ls -la "${MNT}" 1>&2
    die "Unexpected CD layout. Tell the human what the listing above shows."
fi
ok "Found Parallels installer: ${PRL_INSTALL}"

# ---- 4. run the official installer ------------------------------------------
info "Launching Parallels' official installer."
info "This compiles kernel modules (prl_fs, prl_tg, prl_eth) against ${KVER}."
info "Watch for any compile errors near the end."
echo "-----------------------------------------------------------------------"
"${PRL_INSTALL}" --install
RC=$?
echo "-----------------------------------------------------------------------"

if [ ${RC} -eq 0 ]; then
    ok "Parallels installer reported success."
    info "Reboot the VM, then check with: lsmod | grep prl"
else
    err "Parallels installer exited with code ${RC}."
    err "If it failed during module compilation, run troubleshoot-parallels.sh"
    err "to apply the common newer-kernel source patch and retry."
fi

exit ${RC}
