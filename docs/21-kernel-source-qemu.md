# 21 — Kernel source 260128, QEMU testbed e `bcmdhd`

## Pacote LG

- Pedido: `https://opensource.lge.com/product/list?ctgr=024&subCtgr=051&keyword=IAH1483SKDG+260128`
- Modelo `IAH1483SKDG`, descrição `IAH1483SKDG 260128`, `osSeq=512772`.
- Ficheiro: `IAH1483SKDG_260128.zip` (527 766 206 bytes, 504 MB).
- OSS Notice: `OSSNotice-20810_IAH1483SKDG_260128_261217.html` (17/12/2026, 393 KB).
- Conteúdo de kernel:
  - `GPL-2.0/kernel-apl.tar 1.7z` → `kernel-apl.tar.gz` → `kernel-apl/`
    (667 MB extraído). **Linux 4.1.27**, x86_64,
    `CONFIG_LOCALVERSION="-abl"` (bate com o `4.1.27-abl` do carro),
    defconfig LG `arch/x86/configs/apl_x86_64_lge_abl_defconfig`
    (Apollo Lake / Intel, plataforma Gen5W).
  - `GPL-2.0/intel_qv_iqvlinux/iqvlinux-1.1.5.3.zip` — driver Intel QV
    (NAL/PCI/CardBus, GPL-2.0; separado; **não é** Wi-Fi/BT).
- **Não há `bcmdhd`/`dhd`/Broadcom em lado nenhum do pacote.** O OSS Notice
  lista `Linux Kernel` (GPL-2.0) e `Intel QV Linux kernel driver`; não lista
  Broadcom. O `bcmdhd` carregado no carro (visto em `/sys/module/bcmdhd`,
  logs `dhd_*`, `WLC_E_DEAUTH`; versão `1.363.68`, firmware `9.40.112.10`)
  é um módulo out-of-tree que não vem nesta fonte.
- Config LG relevante: `CONFIG_IKCONFIG=y`, `IKCONFIG_PROC=y`,
  `MODULES=y`, `MODULE_SIG=n`, `CAN/RAW/BCM/GW=y`,
  `SERIAL_8250_CONSOLE=y`, `DEVTMPFS=y`, `EXT4_FS=y`;
  mas `CONFIG_BT=n`, `CONFIG_BRCMFMAC=n`, `CONFIG_BCMA=n`,
  `CONFIG_ANDROID=n`, `CONFIG_BLK_DEV_INITRD=n`, `VIRTIO_PCI/MMIO=n`,
  `ATA_PIIX=m`, `SATA_AHCI=m`, `BLK_DEV_SD=m`.
- O `CONFIG_BT=n` explica o `vbtd`: o Bluetooth é a stack Broadcom BSA em
  userspace por cima do `bcmdhd`, não o Bluetooth do kernel.
- `ir`/`wpa_supplicant`: o Notice lista `wpa_supplicant` (BSD, copyright
  2002-2015, Jouni Malinen) e `android-external-wpa_supplicant_8` (BSD,
  2002-2017); o zip não traz essas fontes (são BSD, fora dos diretórios
  GPL/LGPL/MPL). O carro usa `/usr/sbin/wpa_supplicant` no AP
  (`scripts/ap-up.sh:105`) e no cliente (`reference/daemon/wifi_daemon.c:1160/1163`).

## Testbed QEMU (já arranca)

Fonte de teste: `/tmp/opencode/kernel260128/extracted/src/kernel-apl`.
Build dir: `/tmp/opencode/kernel260128/build-qemu`.

Para um kernel de teste **só QEMU** (não deployar no carro):

1. `KCFLAGS=-fno-pie` (GCC 14 faz PIE por omissão; o kernel 4.1 falha com
   `code model kernel does not support PIC mode`).
2. Ferramentas: `bc`, `gzip`; **trocar LZ4 por gzip**
   (`CONFIG_KERNEL_GZIP=y`, `KERNEL_LZ4=n`) porque o `lz4` 1.10 gera frame
   LZ4 e o 4.1 espera o formato legacy.
3. `arch/x86/tools/relocs.c`: `case R_X86_64_PLT32:` junto a
   `case R_X86_64_PC32:` (binutils novo emite PLT32 nas chamadas).
4. `CONFIG_RELOCATABLE=y`, `CONFIG_RANDOMIZE_BASE=y` (necessário para o
   mapa identidade do decompressor; sem KASLR o `parse_elf` faulta em
   0x186e000).
5. `arch/x86/boot/compressed/misc.c`: ignorar entradas out-of-range das
   relocations (só teste QEMU; a tabela com binutils novo tem relocations
   inválidas).
6. `CONFIG_DRM_I915=n` e em `mm/oom_kill.c` condicionar
   `i915_gem_object_info_lge()` a `CONFIG_DRM_I915` (link LG do GPU).
7. Drivers LG: `LGE_DRIVER=y`, `LGE_LCD=y`, `LGE_MICOM=y`,
   `TOUCHSCREEN_LGE_DH19MY=y`, `TOUCHSCREEN_MELFAS_MIP4=y`; desligar
   `LGE_GPS/GPIO_CTL/USB/FAN/TTY_HOOK/MFD/CARPLAY/FASTBOOT`.
   `lge_lcd_init()` retorna 0 em QEMU (não há painel/I2C LG) mas o
   ficheiro fica compilado; `LGE_MICOM` fornece `get_car_type()`/`get_cam_type()`.
8. Fragmento QEMU: `BLK_DEV_INITRD`, `RD_GZIP`, `VIRTIO`,
   `VIRTIO_PCI`, `VIRTIO_BLK`, `VIRTIO_NET`, `SERIAL_8250_CONSOLE`,
   `DEVTMPFS`, `EXT4_FS`, `E1000`, `9P_FS`, `9P_FS_POSIX_ACL`.
9. Build: `make O=build-qemu ARCH=x86_64 KCFLAGS=-fno-pie -j4 bzImage`.
10. Initramfs busybox mínimo com `/init` (escreve em `/dev/ttyS0`).
    QEMU (TCG, sem KVM no host):
    ```
    qemu-system-x86_64 -accel tcg -cpu max -m 512 -smp 2 \
      -kernel build-qemu/arch/x86/boot/bzImage \
      -initrd initramfs.cpio.gz \
      -append "earlyprintk=serial,ttyS0,115200 console=ttyS0 panic=-1" \
      -nographic -no-reboot
    ```
    Resultado: `Linux (none) 4.1.27-abl #14 x86_64` +
    `=== QEMU_BOOT_OK ===`; log em
    `/tmp/opencode/kernel260128/qemu-boot15.log`.

Limitações: o kernel de teste tem config diferente do carro; não tem
`bcmdhd`/BCM4359, nem o hardware Intel/APL/HUD/CAN/câmara. Serve para
testar **pacotes userspace** (glibc 2.25/ABI, wpa_supplicant, OpenSSL,
BusyBox, D-Bus, scripts) e builds/patches do kernel base, não os drops
Wi-Fi/AP/BT reais.

## Pacote candidato para o AP/AA

- `wpa_supplicant`: é o userspace que corre o AP (`ap_scan=2`, 5 GHz
  ch149, `max_num_sta=1`, `dtim_period=1`) e o cliente; uma versão antiga
  do Android `wpa_supplicant_8` pode contribuir para deauth/roaming.
- O `bcmdhd`/firmware continua a ser o suspeito principal dos
  `WLC_E_DEAUTH`/`ap_clients:0`; o fonte desse driver **não está** no
  pacote. Pedir à LG/Broadcom o fonte `bcmdhd`/BCM4359 (GPL).
- Outros pacotes: OpenSSL/BusyBox (segurança/geral), libnl/glibc (ABI),
  ConnMan (não é usado no AP). Testar sempre primeiro em QEMU/rootfs e
  só depois no carro com backup/bind-mount reversível.

## Rascunho de pedido LG (bcmdhd)

Modelo `IAH1483SKDG`, software `260128` (`osSeq=512772`). O zip
`IAH1483SKDG_260128.zip` inclui `kernel-apl` (Linux 4.1.27-abl) e
`iqvlinux-1.1.5.3`, mas **não inclui** o driver `bcmdhd`/`dhd` da
Broadcom (BCM4359) usado pelo produto; o carro carrega `bcmdhd` 1.363.68
(firmware 9.40.112.10). Solicitar:
1. código-fonte GPL do `bcmdhd`/`dhd` correspondente ao 260128 (ou
   pacote/modelo onde esteja);
2. versão/fonte do `wpa_supplicant` e `android-external-wpa_supplicant_8`
   usados no 260128 (BSD; o Notice lista-os mas o zip não os contém);
3. confirmar se existe outro pacote LG Open Source para o mesmo
   modelo/versão que contenha os módulos out-of-tree em falta.

Quando o carro abrir: puxar `/proc/config.gz`, `modinfo bcmdhd`/
`/sys/module/bcmdhd/*`, caminho/vermagic do `.ko` e
`/usr/sbin/wpa_supplicant -v`.
