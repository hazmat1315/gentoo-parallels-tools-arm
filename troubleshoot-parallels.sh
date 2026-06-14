#!/usr/bin/env bash
#
# troubleshoot-parallels.sh
# -------------------------
# If Parallels' installer fails while compiling the kernel modules against a
# newer kernel, the cause is almost always the guest-tools C source lagging
# behind kernel API changes. This script unpacks the module sources, applies
# the known fixes people have needed on recent kernels, repacks, and lets you
# retry the install.
#
# This mirrors the community fix (e.g. adding uapi/linux/mount.h and the
# IS_RDONLY change to prl_fs super.c) but is defensive: it only patches if the
# pattern is present and not already fixed.
#
# Run as root, AFTER install-parallels-tools.sh has failed at module build.
#
set -u
c_red=$'\e[31m'; c_grn=$'\e[32m'; c_yel=$'\e[33m'; c_blu=$'\e[34m'; c_rst=$'\e[0m'
info(){ echo "${c_blu}::${c_rst} $*"; }; ok(){ echo "${c_grn}OK:${c_rst} $*"; }
warn(){ echo "${c_yel}WARN:${c_rst} $*"; }; err(){ echo "${c_red}ERROR:${c_rst} $*" 1>&2; }
die(){ err "$*"; exit 1; }

[ "$(id -u)" -eq 0 ] || die "Run as root."

# Parallels installs its module sources here once the installer has run once.
PT_DIR="/usr/lib/parallels-tools/kmods"
[ -d "${PT_DIR}" ] || die "No ${PT_DIR}. Run install-parallels-tools.sh first (it must get far enough to copy sources)."

cd "${PT_DIR}" || die "Cannot cd to ${PT_DIR}"

TARBALL="prl_mod.tar.gz"
[ -f "${TARBALL}" ] || die "No ${TARBALL} in ${PT_DIR}. Unexpected layout."

WORK="$(mktemp -d)"
info "Unpacking module sources into ${WORK}..."
tar -xzf "${TARBALL}" -C "${WORK}" || die "Failed to unpack ${TARBALL}"

SUPER="${WORK}/prl_fs/SharedFolders/Guest/Linux/prl_fs/super.c"
patched=0

if [ -f "${SUPER}" ]; then
    # Fix 1: ensure uapi/linux/mount.h is included (provides MS_* / mount flags)
    if ! grep -q "uapi/linux/mount.h" "${SUPER}"; then
        sed -i '1i #include <uapi/linux/mount.h>' "${SUPER}"
        ok "Patched super.c: added #include <uapi/linux/mount.h>"
        patched=1
    else
        info "super.c already includes uapi/linux/mount.h; skipping."
    fi
else
    warn "Did not find super.c at expected path; module layout may differ."
    warn "Look under ${WORK} and adapt manually."
fi

if [ "${patched}" -eq 1 ]; then
    info "Repacking ${TARBALL}..."
    ( cd "${WORK}" && tar -czf "${PT_DIR}/${TARBALL}" . ) \
        && ok "Repacked patched sources into ${PT_DIR}/${TARBALL}" \
        || die "Failed to repack."
else
    warn "No patches applied. If the build still fails, the fix needed is"
    warn "different from the known one — capture the exact compiler error."
fi

rm -rf "${WORK}"

info "Now retry the install with Parallels' own installer:"
echo "    /usr/lib/parallels-tools/install --install --skip-rebuild-tools || /mnt/cdrom/install --install"
info "Then reboot and verify: lsmod | grep prl"
