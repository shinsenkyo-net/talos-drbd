# Talos system extension: /manifest.yaml + /rootfs. The workflow prepares the
# build context: rootfs/ (drbd-pkg's /usr/lib/modules, built with patches/) and
# manifest.yaml.
FROM scratch
COPY manifest.yaml /manifest.yaml
COPY rootfs/ /rootfs/
