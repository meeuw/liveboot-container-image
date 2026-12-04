# Liveboot from container image

## Description

These scripts can be used to boot a container image using dracut-live. It requires a container image
which is prepared to boot (init (systemd), kernel and dracut-live) and results in an initramfs,
kernel and squashfs image. These can be used to boot a system from any media.

Features:

* Immutable, read only root filesystem. Any writes are to tmpfs and are lost at reboot!
* Compressed root filesystem (using squashfs)
* Easily switch to a different (older/newer) root filesystem "snapshot" by switching to a different
  squash image.
* Supports SELinux

## Usage

Prepare a buildah working-container, this will usually start with:

```bash
buildah from --name liveboot-working-container scratch
```

Add any files/directories to that shouldn't be added to exclude.local, for example some directory in
/var/cache/.

Run the buildah-script from this repository:

```bash
./buildah-script liveboot-working-container
```

When this script finishes you will find the initramfs, kernel and squashfs image in $TMPDIR (/var/tmp)

Then use the following kernel parameters to boot:

```
root=live:UUID=<UUID-OF-PARTITION-WITH-SQUASHFS> rd.live.dir=/ rd.live.squashimg=squashfs-liveboot-working-container.img
```

## Examples

### Boot a container image using Raspberry Pi OS on a Raspberry Pi

Containerfile (the password hash is for `raspberry`):

```
FROM vascoguita/raspios:arm64-trixie
RUN apt update
RUN mkdir -p /boot
RUN apt purge -y 'linux-*'
RUN apt install -y dracut dracut-live
RUN apt install -y linux-image-rpi-v8
RUN rm -rf /etc/fstab \
    /boot/firmware/ \
    /usr/lib/systemd/system/userconfig.service \
    /usr/lib/systemd/system/rpi-resize-swap-file.service
RUN userdel pi
RUN useradd -G sudo -m -s /bin/bash -p '$y$j9T$XwngnRX9mj8iG.JEO4ah31$ssmFyGggB3QbkWtYynpHZBRXePwwZNkX6e/UlgIdrXA' pi
```

Generate a buildah working container:

```bash
podman build -t raspbian-liveboot.img .
buildah from --name raspbian-liveboot raspbian-liveboot.img
```

Run buildah-script to generate the boot files:

```bash
bash buildah-script.sh raspbian-liveboot
```

Copy the boot files from the buildah-cache to the SDCard (/dev/sde1 is rootfs, /dev/sde2 is bootfs if you use stock Pi OS)

```bash
udiskctl mount -b /dev/sde1
udiskctl mount -b /dev/sde2
cp $TMPDIR/buildah-cache-1000/*/squashfs-raspbian-liveboot.img /run/media/*/rootfs
cp $TMPDIR/buildah-cache-1000/*/boot/*6.18.65+rpt-rpi-v8 /run/media/*/bootfs
udiskctl unmount -b /dev/sde1
udiskctl unmount -b /dev/sde2
```

config.txt:

```
kernel=vmlinuz-6.18.65+rpt-rpi-v8
cmdline=cmdline-liveboot.txt
initramfs initrd.img-6.18.65+rpt-rpi-v8 followkernel
```

cmdline-liveboot.txt (update UUID for the UUID used by rootfs)

```
console=serial0,115200 console=tty1 root=live:UUID=<UUID-OF-PARTITION-WITH-SQUASHFS> rd.live.dir=/ rd.live.squashimg=squashfs-raspbian-liveboot.img rootwait
```
