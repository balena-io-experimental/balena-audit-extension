DESCRIPTION = "Audit hostapp extension: the Linux Audit userspace, wired to the host journal"
LICENSE = "MIT"

inherit balena-hostapp-extension balena-audit

# No HOSTAPP_EXTENSION_LABEL_OVERRIDE: unset means extend-only. The payload adds
# files under /etc/audit, /usr and /lib and never needs to shadow the hostapp.
HOSTAPP_EXTENSION_LABEL_REQUIRES_REBOOT = "1"
