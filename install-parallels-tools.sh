#!/usr/bin/env bash
#
# install-parallels-tools.sh  (Apple Silicon / aarch64, v26+ disc)
# ----------------------------------------------------------------
# Bypasses Parallels' own installer (which refuses to run on Gentoo with
# "none of supported package managers found"). On Apple Silicon the Parallels
# guest KERNEL modules (prl_fs, prl_tg, prl_eth) are upstream in mainline
# Linux, so there is NOTHING to compile. This disc ships only userspace:
#   tools-arm64/bin, tools-arm64/sbin, tools-arm64/lib, plus installer scripts.
#
# This script just: verifies the in-kernel modules, copies the userspace
# binaries into place, installs the prltoolsd OpenRC service, and starts it.
#
# Verbose + timed. Run as root.
#
set -u
VERBOSE="${VERBOSE:-1}"
c_red=$'\e[31m'; c_grn=$'\e[32m'; c_yel=$'\e[33m'; c_blu=$'\e[34m'; c_dim=$'\e[2m'; c_rst=$'\e[0m'
ts(){ date '+%H:%M:%S'; }
info(){ echo "${c_blu}[$(ts)] ::${c_rst} $*"; }
ok(){ echo "${c_grn}[$(ts)] OK:${c_rst} $*"; }
warn(){ echo "${c_yel}[$(ts)] WARN:${c_rst} $*"; }
err(){ echo "${c_red}[$(ts)] ERROR:${c_rst} $*" 1>&2; }
die(){ err "$*"; exit 1; }
step(){ echo; echo "${c_blu}==== $* ====${c_rst}"; }
run(){ echo "${c_dim}[$(ts)] \$ $*${c_rst}"; local s e rc; s=$(date +%s)
       if [ "${VERBOSE}" = "1" ]; then "$@"; else "$@" >/dev/null 2>&1; fi
       rc=$?; e=$(date +%s); echo "${c_dim}[$(ts)] (exit ${rc}, $((e-s))s)${c_rst}"; return ${rc}; }

[ "$(id -u)" -eq 0 ] || die "Run as root."
MNT="${MNT:-/mnt/cdrom}"
SRC="${MNT}/tools-arm64"

step "0. Verify disc layout"
[ -d "${SRC}" ] || die "No ${SRC}. Is the Parallels Tools CD mounted at ${MNT}? (expecting an ARM64 disc)"
ok "Found ${SRC}"
run ls -la "${SRC}"

step "1. Check in-kernel Parallels modules (NOTHING is compiled here)"
info "On Apple Silicon these drivers are upstream; we only confirm they exist."
if lsmod | grep -qi prl; then
    ok "Parallels modules already loaded:"
    lsmod | grep -i prl
else
    warn "No prl_* modules currently loaded. Trying to load them..."
    for m in prl_fs prl_fs_freeze prl_tg prl_eth; do
        run modprobe "${m}" 2>/dev/null && ok "loaded ${m}" || warn "could not load ${m} (may be built-in, or not in this kernel)"
    done
    if ! lsmod | grep -qi prl && ! zgrep -qi "PRL\|PARALLELS" /proc/config.gz 2>/dev/null; then
        warn "Could not confirm modules. Shared folders / some features may not work"
        warn "until the Parallels guest drivers are enabled in your kernel config."
        warn "This does NOT block installing the userspace tools below."
    fi
fi

step "2. Install userspace binaries"
# Copy the ARM64 userspace tree into the system. Keep it self-contained under
# /usr/lib/parallels-tools and symlink the binaries onto PATH.
DEST="/usr/lib/parallels-tools"
run mkdir -p "${DEST}"
for sub in bin sbin lib; do
    if [ -d "${SRC}/${sub}" ]; then
        run cp -av "${SRC}/${sub}" "${DEST}/" || die "copy of ${sub} failed"
    fi
done
ok "Copied userspace tree to ${DEST}"

info "Symlinking key binaries onto PATH (/usr/local/bin)"
mkdir -p /usr/local/bin
for b in prlcc prlcp prldnd prl_fsd prlhosttime prl_showvmcfg prlshprint prlshprof prltimesync prltoolsd; do
    if [ -x "${DEST}/bin/${b}" ]; then
        run ln -sf "${DEST}/bin/${b}" "/usr/local/bin/${b}"
    fi
done
for b in prl_nettool prl_snapshot; do
    if [ -x "${DEST}/sbin/${b}" ]; then
        run ln -sf "${DEST}/sbin/${b}" "/usr/local/sbin/${b}" 2>/dev/null || { mkdir -p /usr/local/sbin; ln -sf "${DEST}/sbin/${b}" "/usr/local/sbin/${b}"; }
    fi
done
ok "Symlinks created"

step "3. Install OpenRC service for prltoolsd"
# Gentoo uses OpenRC. The disc's prltoolsd.service is systemd; we write a
# small OpenRC init script instead so the daemon starts at boot.
INIT="/etc/init.d/parallels-tools"
cat > "${INIT}" <<'RC'
#!/sbin/openrc-run
description="Parallels Guest Tools daemon"
command="/usr/lib/parallels-tools/bin/prltoolsd"
command_args="-p /run/prltoolsd.pid"
pidfile="/run/prltoolsd.pid"
command_background="yes"

depend() {
    need localmount
    after bootmisc
}
RC
run chmod +x "${INIT}"
ok "Wrote ${INIT}"
run rc-update add parallels-tools default || warn "rc-update failed; add manually later"

step "4. Start the daemon"
run rc-service parallels-tools start || warn "Could not start prltoolsd; check: rc-service parallels-tools status"

step "Result"
ok "Userspace tools installed."
info "Mouse/resolution/clipboard come from prltoolsd + prlcc once X is running."
info "In your Cinnamon session you can also run:  prlcc &   (clipboard/dnd helper)"
info "Verify daemon:  rc-service parallels-tools status"
info "Verify modules: lsmod | grep prl"
