#!/usr/bin/env bash
#
# troubleshoot-parallels.sh  (verbose edition)
# --------------------------------------------
# Run AFTER install-parallels-tools.sh fails during kernel-module compilation.
# Unpacks Parallels' module sources, applies known newer-kernel patches,
# repacks, and tells you the retry command. Loud and timed throughout.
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

step "1. Locate Parallels module sources"
PT_DIR="/usr/lib/parallels-tools/kmods"
[ -d "${PT_DIR}" ] || die "No ${PT_DIR}. Run install-parallels-tools.sh first (it must get far enough to copy sources)."
ok "Found ${PT_DIR}"
run ls -la "${PT_DIR}"
cd "${PT_DIR}" || die "cannot cd ${PT_DIR}"
TARBALL="prl_mod.tar.gz"
[ -f "${TARBALL}" ] || die "No ${TARBALL} in ${PT_DIR}."

step "2. Back up and unpack"
run cp -v "${TARBALL}" "${TARBALL}.bak.$(date +%s)" || warn "backup failed (continuing)"
WORK="$(mktemp -d)"; info "Work dir: ${WORK}"
run tar -xzvf "${TARBALL}" -C "${WORK}" | tail -n 20 || die "unpack failed"
ok "Unpacked."

step "3. Apply known newer-kernel patches"
SUPER="${WORK}/prl_fs/SharedFolders/Guest/Linux/prl_fs/super.c"
patched=0
if [ -f "${SUPER}" ]; then
    info "Inspecting $(basename "${SUPER}")"
    if ! grep -q "uapi/linux/mount.h" "${SUPER}"; then
        run sed -i '1i #include <uapi/linux/mount.h>' "${SUPER}"
        ok "Added #include <uapi/linux/mount.h>"
        patched=1
    else
        info "uapi/linux/mount.h already present; skipping."
    fi
    info "First 5 lines now:"
    run sed -n '1,5p' "${SUPER}"
else
    warn "super.c not at expected path. Listing prl_fs tree so you can adapt:"
    run find "${WORK}/prl_fs" -name '*.c' -maxdepth 6
fi

step "4. Repack (if patched)"
if [ "${patched}" -eq 1 ]; then
    run sh -c "cd '${WORK}' && tar -czf '${PT_DIR}/${TARBALL}' ." && ok "Repacked patched sources." || die "repack failed"
else
    warn "No patch applied; tarball untouched. If build still fails, capture the EXACT compiler error."
fi
run rm -rf "${WORK}"

step "5. Retry"
info "Re-run the installer:"
echo "    /usr/lib/parallels-tools/install --install   ||   /mnt/cdrom/install --install"
info "Then reboot and verify:  lsmod | grep prl"
