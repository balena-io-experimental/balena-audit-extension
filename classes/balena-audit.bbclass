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

# Nothing outside /etc/audit is ours to contribute.
prune_etc_to_audit() {
    find ${IMAGE_ROOTFS}/etc -mindepth 1 -maxdepth 1 ! -name audit -exec rm -rf {} +
}
IMAGE_PREPROCESS_COMMAND += "prune_etc_to_audit;"
