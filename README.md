# LoongArch64 in CI

Run a **LoongArch64** virtual machine on an **x86_64** GitHub Actions runner (or any standard CI environment) using **QEMU system emulation** — no `--privileged` Docker access required.

---

## Why QEMU System Emulation instead of `docker run --platform linux/loong64`?

The easiest-looking approach for cross-architecture containers is:

```bash
docker run --privileged --rm ghcr.io/loong64/binfmt --install all
docker run --rm --platform linux/loong64 ghcr.io/loong64/debian:trixie-slim bash
```

This works on a local machine, but it has **two hard requirements** that break most CI environments:

1. **`binfmt_misc` must be registered on the *host* kernel.**  
   The registration step (`binfmt --install all`) requires `--privileged`, because it writes to `/proc/sys/fs/binfmt_misc` on the *host*.

2. **Most CI runners do not allow `--privileged` containers.**  
   GitHub Actions `ubuntu-latest`, GitLab's shared runners, and many hosted CI services explicitly forbid privileged Docker access.

### The solution: QEMU *system* emulation

`qemu-system-loongarch64` is a regular user-space process that emulates a complete LoongArch64 machine, including CPU, RAM, and devices. It:

- Runs entirely in user space inside an ordinary (non-privileged) container.
- Does **not** touch `binfmt_misc` or any host kernel interface.
- Works on any x86_64 host where QEMU packages can be installed.

The trade-off is that without KVM (which CI runners also usually lack), QEMU falls back to its software **TCG** translator, which is slower than native execution. For build/test pipelines that do not run frequently or are not latency-critical, this is acceptable.

---

## Repository Layout

```
.
├── Dockerfile                          # amd64 image with qemu-system-loongarch64
├── entrypoint.sh                       # Downloads image, starts VM, waits for SSH
├── .github/
│   └── workflows/
│       └── loongarch-ci.yml            # Example GitHub Actions workflow
└── README.md
```

---

## Building the Runner Image

```bash
docker build -t loongarch-qemu-ci .
```

The image is based on `debian:bookworm` and includes:
- `qemu-system-misc` (provides `qemu-system-loongarch64`)
- `qemu-utils`, `curl`, `wget`, `netcat-openbsd`, `openssh-client`, and other helpers

---

## Running Locally

### With an existing qcow2 image

```bash
docker run --rm \
  -e IMAGE_FILE=/work/my-loongarch.qcow2 \
  -v $(pwd):/work \
  loongarch-qemu-ci
```

### Download the image at startup (default behaviour)

The default `IMAGE_URL` already points to Loongnix Server 23.1, so this is all you need:

```bash
docker run --rm loongarch-qemu-ci
```

### Use a custom image URL

```bash
docker run --rm \
  -e IMAGE_URL="http://pkg.loongnix.cn/loongnix-server/23.1/isos/Loongnix-server-23.1-loongarch64.qcow2" \
  -e IMAGE_FILE=/work/loongarch.qcow2 \
  -v $(pwd):/work \
  loongarch-qemu-ci
```

Once the VM is running you can SSH into it:

```bash
ssh -p 2222 user@127.0.0.1
```

---

## Environment Variables

| Variable           | Default                                              | Description                                      |
|--------------------|------------------------------------------------------|--------------------------------------------------|
| `IMAGE_URL`        | Loongnix-20.6.sp1 cartoon-mini (see below)           | URL to download the qcow2 image (skipped if `IMAGE_FILE` already exists) |
| `IMAGE_FILE`       | `/work/loongarch.qcow2`                              | Local path to the disk image inside the container |
| `BIOS_URL`         | Loongson `edk2-loongarch64-code.fd` (see below)      | URL to download the LoongArch64 UEFI firmware (skipped if `BIOS_FILE` exists) |
| `BIOS_FILE`        | `/work/loongarch-efi.fd`                             | Local path to the UEFI firmware inside the container |
| `MEMORY`           | `4096`                                               | RAM for the VM in MiB                             |
| `SMP`              | `4`                                                  | Number of virtual CPUs                            |
| `SSH_FORWARD_PORT` | `2222`                                               | Host port forwarded to the VM's port 22           |
| `BOOT_TIMEOUT`     | `300`                                                | Seconds to wait for SSH before failing            |

---

## Supplying a LoongArch64 qcow2 Image

### Recommended: Loongnix Server 23.1 (no GUI, ~2 GB)

**Loongnix Server** is the official headless/server edition from the Loongnix project — no desktop environment, just the OS and standard utilities. It is the best choice for a build or CI environment.

| Item | Value |
|------|-------|
| Download URL | `http://pkg.loongnix.cn/loongnix-server/23.1/isos/Loongnix-server-23.1-loongarch64.qcow2` |
| Checksum | `http://pkg.loongnix.cn/loongnix-server/23.1/isos/Loongnix-server-23.1-loongarch64.qcow2.md5` |
| Default user | `root` |
| Default password | `Loongson20` |

This URL is already the default value of `IMAGE_URL`, so you can run the container without setting any extra variables:

```bash
docker run --rm loongarch-qemu-ci
```

### Other Options

- **Loongnix 20.6 SP1 cartoon-mini** — lightweight desktop image (~850 MB). Still contains a minimal GUI (LXDE-based). Less suitable for pure build environments but usable.
  - `http://pkg.loongnix.cn/loongnix/isos/Loongnix-20.6.sp1/Loongnix-20.6.sp1.cartoon.mini.loongarch64.en.qcow2`
- **openEuler LoongArch64** — available from [https://www.openeuler.org/](https://www.openeuler.org/).

Set the `IMAGE_URL` environment variable to any alternative download link, or pre-download and mount the file as `IMAGE_FILE`.

---

## Performance Note: TCG vs KVM

When `/dev/kvm` is not available (the common case on shared CI runners), QEMU automatically falls back to **TCG** (Tiny Code Generator) — pure software translation. This is slower than hardware-accelerated emulation, but it works everywhere and requires no special host configuration. Factor in longer build/test times when designing your pipeline.

---

## GitHub Actions Usage

```yaml
- name: Build runner image
  run: docker build -t loongarch-qemu-ci .

- name: Run LoongArch64 VM
  run: |
    docker run --rm \
      -e MEMORY=4096 \
      -e SMP=4 \
      loongarch-qemu-ci
```

The default `IMAGE_URL` (Loongnix Server 23.1) is used automatically if not overridden.

See [`.github/workflows/loongarch-ci.yml`](.github/workflows/loongarch-ci.yml) for a complete example.
