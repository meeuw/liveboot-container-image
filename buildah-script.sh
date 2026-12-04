#!/bin/bash

set -eux

cd "$(dirname "$(readlink -f "$0")")"

TAG=$1
export CONTAINER=$(uuidgen)
buildah from --name=$CONTAINER scratch

# Clone buildah working container using reflinks (if available)
SRC=$(buildah containers -q --filter name=$TAG) DST=$CONTAINER buildah unshare << '@EOF'
set -eu
SRC_MOUNT=$(buildah mount $SRC)
DST_MOUNT=$(buildah mount $DST)
shopt -s dotglob 
cp -ra ${SRC_MOUNT}/* ${DST_MOUNT}/
if selinuxenabled ; then
    chcon --reference ${DST_MOUNT} ${DST_MOUNT} -R
fi
@EOF

buildah run ${CONTAINER} mkdir -p /mksquashfs /cwd
buildah run \
    --mount=type=bind,target=/cwd,Z,source=$(pwd) \
    --mount=type=cache,target=/mksquashfs \
    --mount=type=cache,target=/var/cache \
    --mount=type=cache,target=/run \
    ${CONTAINER} bash << '@EOF'
set -eu
touch /mksquashfs/pseudofile
if command -v setfiles ; then
    setfiles -n -d -r ./ etc/selinux/targeted/contexts/files/file_contexts ./|sh /cwd/setfiles2pseudofile.sh > /mksquashfs/pseudofile
fi
DRACUT_NO_XATTR=1 dracut -v -N --force --add dmsquash-live --kver $(ls /usr/lib/modules/)
for KVER in $(ls /usr/lib/modules/) ; do
    if [ ! -f /boot/vmlinuz-$KVER ] ; then
        cp /usr/lib/modules/$KVER/vmlinuz /boot/vmlinuz-$KVER
    fi
done
@EOF

TAG=${TAG} buildah unshare << '@UNSHARE_EOF'
set -eux
MNT=$(buildah mount $CONTAINER)
FEDORA=$(buildah from fedora:45)
buildah run \
    --env TAG=${TAG} \
    --mount=type=bind,target=/liveboot,Z,source=${MNT} \
    --mount=type=cache,target=/mksquashfs \
    --mount=type=bind,target=/cwd,Z,source=$(pwd) \
    ${FEDORA} bash << '@EOF'
set -eu
touch /cwd/excludefile.local
cat /cwd/excludefile.local /cwd/excludefile.base > /mksquashfs/excludefile
rm -rf /mksquashfs/squashfs-*.img /mksquashfs/boot/
dnf install -y squashfs-tools
cd /liveboot
cp -r boot/ /mksquashfs/
mksquashfs \
    . \
    /mksquashfs/squashfs-${TAG}.img \
    -pf /mksquashfs/pseudofile \
    -xattrs-exclude '^security.selinux' \
    -action "align(4K)@filesize(>=32K)" \
    -ef /mksquashfs/excludefile \
    -wildcards
@EOF
buildah rm $FEDORA
@UNSHARE_EOF
buildah rm $CONTAINER
