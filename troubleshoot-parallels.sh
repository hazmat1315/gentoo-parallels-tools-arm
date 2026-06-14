#!/usr/bin/env bash
#
# troubleshoot-parallels.sh  (Apple Silicon / aarch64)
# ----------------------------------------------------
# On ARM there are NO out-of-tree modules to patch (they're upstream in the
# kernel). So this is a DIAGNOSTICS script: it reports what's enabled, what's
# loaded, what's running, and what's missing, so you can pinpoint why a feature
# (shared folders, clipboard, dynamic resolution) isn't working.
#
set -u
c_red=$'\e[31m'; c_grn=$'\e[32m'; c_yel=$'\e[33m'; c_blu=$'\e[34m'; c_rst=$'\e[0m'
ts(){ date '+%H:%M:%S'; }
info(){ echo "${c_blu}[$(ts)] ::${c_rst} $*"; }
ok(){ echo "${c_grn}[$(ts)] OK:${c_rst} $*"; }
warn(){ echo "${c_yel}[$(ts)] WARN:${c_rst} $*"; }
step(){ echo; echo "${c_blu}==== $* ====${c_rst}"; }

[ "$(id -u)" -eq 0 ] || { echo "Run as root for full info."; }

step "1. Kernel & arch"
echo "uname -m : $(uname -m)"
echo "uname -r : $(uname -r)"

step "2. Parallels modules"
if lsmod | grep -qi prl; then
    ok "Loaded modules:"; lsmod | grep -i prl
else
    warn "No prl_* modules loaded."
fi
info "Kernel config (built-in or module?):"
if [ -f /proc/config.gz ]; then
    zgrep -iE "PRL|PARALLELS" /proc/config.gz || warn "No PRL/PARALLELS symbols in kernel config — drivers not enabled in this kernel."
else
    warn "/proc/config.gz not available (CONFIG_IKCONFIG_PROC off); cannot inspect kernel config this way."
fi

step "3. Userspace install"
DEST="/usr/lib/parallels-tools"
if [ -d "${DEST}" ]; then
    ok "${DEST} exists:"; ls -la "${DEST}/bin" 2>/dev/null | head
else
    warn "${DEST} missing — run install-parallels-tools.sh first."
fi

step "4. Daemon status"
if command -v rc-service >/dev/null 2>&1; then
    rc-service parallels-tools status 2>/dev/null || warn "parallels-tools service not installed/running."
fi
pgrep -a prltoolsd || warn "prltoolsd not running."

step "5. Shared folders mount helper"
[ -x "${DEST}/tools/prlfsmountd.sh" ] && ok "prlfsmountd present" || info "prlfsmountd not copied (only needed for auto-mounting shared folders)."

step "Hints"
echo " - No modules in config  -> enable Parallels guest drivers in kernel, or use a kernel that ships them."
echo " - Daemon not running     -> rc-service parallels-tools start"
echo " - Clipboard/dnd missing  -> run 'prlcc &' inside your Cinnamon session."
echo " - Resolution not dynamic -> usually handled by the in-kernel video driver + prltoolsd; confirm both above."
