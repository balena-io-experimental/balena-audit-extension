# balena-audit.bbclass
#
# The Linux Audit userspace payload.

# :append so inherit order cannot clobber an IMAGE_INSTALL set by the recipe.
IMAGE_INSTALL:append = " auditd audispd-plugins"

# The payload's configuration lives under ${sysconfdir}/audit, so 'etc' has to
# come off balena-hostapp-extension's strip list or the extension ships inert —
# the build succeeds either way.
# :remove rather than a plain assignment, so this composes with any other entry
# an image's other classes add.
HOSTAPP_EXTENSION_REMOVE_PATHS:remove = "etc"

# Everything under /etc that the payload needs, and nothing else:
#   audit/                      config and the ruleset
#   tmpfiles.d/audit-volatile.conf
#                               creates /var/log/audit, which auditd opens at
#                               startup and exits 6 without. /var/log is a
#                               symlink to a tmpfs, so it cannot come from the
#                               overlay and has to be created each boot.
#   multi-user.target.wants/    the enablement symlink. Not a package file:
#                               systemd's preset pass writes it during do_rootfs,
#                               and this runs afterwards, so it is deletable here
#                               and auditd would ship installed but disabled.
AUDIT_ETC_KEEP ?= " \
    audit \
    tmpfiles.d/audit-volatile.conf \
    systemd/system/multi-user.target.wants/auditd.service \
"

prune_etc_to_audit() {
    keep="${WORKDIR}/audit-etc-keep"
    rm -rf "$keep"

    for p in ${AUDIT_ETC_KEEP}; do
        # An extension composes into a read-only rootfs, so anything missing here
        # cannot be fixed on the device: fail the build instead of shipping inert.
        if [ ! -e "${IMAGE_ROOTFS}/etc/$p" ] && [ ! -L "${IMAGE_ROOTFS}/etc/$p" ]; then
            bbfatal "audit payload expects /etc/$p in the extension rootfs, but it is not there"
        fi
        mkdir -p "$keep/$(dirname "$p")"
        cp -a "${IMAGE_ROOTFS}/etc/$p" "$keep/$p"
    done

    rm -rf ${IMAGE_ROOTFS}/etc
    mkdir -p ${IMAGE_ROOTFS}/etc
    cp -a "$keep/." ${IMAGE_ROOTFS}/etc/
    rm -rf "$keep"
}
IMAGE_PREPROCESS_COMMAND += "prune_etc_to_audit;"
