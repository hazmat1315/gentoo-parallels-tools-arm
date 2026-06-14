#!/usr/bin/env bash
#
# install-parallels-tools.sh  (verbose edition)
# ---------------------------------------------
# Modern, self-contained replacement for the Miriup/parallels-overlay scripts,
# for current Gentoo (no /usr/portage) and Apple Silicon (aarch64) guests.
#
# It drives Parallels' OWN official installer from the Tools CD, with loud,
# streamed output and per-phase timing so you can always see what it is doing.
#
# Run as root.
#
set -u

# ---- verbosity controls -----------------------------------------------------
# VERBOSE=1 (default): stream everything.
# VERBOSE=0: quieter, but still prints phase markers.
VERBOSE="${VERBOSE:-1}"

c_red=$'\e[31m'; c_grn=$'\e[32m'; c_yel=$'\e[33m'; c_blu=$'\e[34m'; c_dim=$'\e[2m'; c_rst=$'\e[0m'
ts()    { date '+%H:%M:%S'; }
info()  { echo "${c_blu}[$(ts)] ::${c_rst} $*"; }
ok()    { echo "${c_grn}[$(ts)] OK:${c_rst} $*"; }
warn()  { echo "${c_yel}[$(ts)] WARN:${c_rst} $*"; }
err()   { echo "${c_red}[$(ts)] ERROR:${c_rst} $*" 1>&2; }
die()   { err "$*"; exit 1; }
step()  { echo; echo "${c_blu}==== $* ====${c_rst}"; }

# run a command, echoing it first, streaming its output, and timing it.
run() {
    echo "${c_dim}[$(ts)] \$ $*${c_rst}"
    local start end
    start=$(date +%s)
    if [ "${VERBOSE}" = "1" ]; then
        "$@"
    else
        "$@" >/dev/null 2>&1
    fi
    local rc=$?
    end=$(date +%s)
    echo "${c_dim}[$(ts)] (exit ${rc}, $((end-start))s)${c_rst}"
    return ${rc}
}

trap 'err "Interrupted by user (Ctrl-C). Nothing left half-mounted should harm you, but re-run cleanly."; exit 130' INT

# ---- 0. sanity --------------------------------------------------------------
step "0. Environment checks"
[ "$(id -u)" -eq 0 ] || die "Run this as root."
ARCH="$(uname -m)";  info "Architecture : ${ARCH}"
KVER="$(uname -r)";  info "Running kernel: ${KVER}"
info "nproc        : $(nproc 2>/dev/null || echo '?') CPU(s) available for building"
if [ "${ARCH}" = "aarch64" ]; then
    warn "ARM (Apple Silicon): Parallels modules may not build against very new kernels."
    warn "If module compilation fails, that is a Parallels-vs-kernel issue -> run troubleshoot-parallels.sh"
fi

# ---- 1. kernel sources ------------------------------------------------------
step "1. Kernel sources"
KSRC="/usr/src/linux"
if [ ! -d "${KSRC}" ]; then
    err "No kernel sources at ${KSRC}."
    err "Install matching sources, e.g.:"
    err "    emerge --ask sys-kernel/gentoo-sources"
    err "    eselect kernel list   &&   eselect kernel set <N>"
    die "Cannot build modules without kernel sources."
fi
ok "Found kernel sources: ${KSRC} -> $(readlink -f "${KSRC}")"

if [ ! -f "${KSRC}/.config" ]; then
    warn "${KSRC}/.config missing; trying /proc/config.gz ..."
    if [ -f /proc/config.gz ]; then
        run sh -c "zcat /proc/config.gz > '${KSRC}/.config'" && ok "Recovered .config" || die "Could not recover .config"
    else
        die "No .config and no /proc/config.gz. Configure kernel sources first."
    fi
else
    ok ".config present"
fi

# modules_prepare: show progress, time it, and warn that first run is the slow one.
step "1b. Preparing kernel source tree (modules_prepare)"
info "First run builds host tools + generated headers; this can take a few minutes."
info "You will see compiler lines stream below. Silence with NO new lines for"
info "more than ~2-3 minutes would be the only real 'stuck' signal."
JOBS="$(nproc 2>/dev/null || echo 1)"
info "Using -j${JOBS}."
# Stream live; do NOT swallow output. Use stdbuf if available for snappier streaming.
if command -v stdbuf >/dev/null 2>&1; then
    run stdbuf -oL -eL make -C "${KSRC}" -j"${JOBS}" modules_prepare
else
    run make -C "${KSRC}" -j"${JOBS}" modules_prepare
fi
if [ $? -ne 0 ]; then
    warn "modules_prepare returned non-zero. Module build may still work; continuing."
else
    ok "Kernel source tree prepared."
fi

# ---- 2. mount the Tools CD --------------------------------------------------
step "2. Locate / mount Parallels Tools CD"
MNT="/mnt/cdrom"; mkdir -p "${MNT}"
if mountpoint -q "${MNT}"; then
    ok "Already mounted at ${MNT}"
else
    DEV=""
    for d in /dev/cdrom /dev/sr0 /dev/sr1; do
        [ -b "$d" ] && { DEV="$d"; break; }
    done
    [ -n "${DEV}" ] || die "No CD device. In Parallels: Actions -> Install Parallels Tools, then re-run."
    info "Mounting ${DEV} ..."
    run mount -o ro "${DEV}" "${MNT}" || die "mount failed. Try manually: mount ${DEV} ${MNT}"
    ok "Mounted ${DEV} at ${MNT}"
fi
info "CD contents:"
run ls -la "${MNT}"

# ---- 3. find Parallels' installer ------------------------------------------
step "3. Find Parallels installer"
PRL_INSTALL=""
for cand in "${MNT}/install" "${MNT}/installer/install"; do
    [ -f "$cand" ] && { PRL_INSTALL="$cand"; break; }
done
[ -n "${PRL_INSTALL}" ] || { err "No 'install' script found on CD (listing above)."; die "Unexpected CD layout."; }
ok "Installer: ${PRL_INSTALL}"

# ---- 4. run it --------------------------------------------------------------
step "4. Run Parallels installer (compiles prl_fs / prl_tg / prl_eth)"
info "Full installer output streams below. Module compilation is the slow part."
echo "${c_dim}-----------------------------------------------------------------------${c_rst}"
run "${PRL_INSTALL}" --install
RC=$?
echo "${c_dim}-----------------------------------------------------------------------${c_rst}"

step "Result"
if [ ${RC} -eq 0 ]; then
    ok "Parallels installer reported success."
    info "Reboot, then verify:  lsmod | grep prl"
else
    err "Installer exited ${RC}."
    err "If it died during module compilation, run:  ./troubleshoot-parallels.sh"
fi
exit ${RC}
