# Doctor Mobile for OpenWrt — 2.4.5-openwrt.186

<div dir="rtl">

## نصب یا به‌روزرسانی با یک دستور

روی روتر (SSH، کاربر root) این دستور را اجرا کنید. اگر برنامه نصب نیست، نسخهٔ مناسب پردازندهٔ روتر را خودش پیدا و نصب می‌کند؛ اگر نصب است، به آخرین نسخه به‌روز می‌کند. تنظیمات حفظ می‌شوند.

</div>

```sh
wget -qO- https://raw.githubusercontent.com/PoriyaVali/drmobile-updates/main/openwrt/get.sh | sh
```

<div dir="rtl">

در ایران، اگر GitHub در دسترس نیست:

</div>

```sh
wget -qO- https://drmobjay.com/updates/openwrt/get.sh | sh
```

<div dir="rtl">

بعد از نصب، روی روتر:

- `drmobile-update` : به‌روزرسانی به آخرین نسخه (اگر نسخهٔ جدیدتری منتشر شده باشد)
- `drmobile-update --check` : فقط نسخهٔ نصب‌شده و نسخهٔ منتشرشده را نشان می‌دهد
- `drmobile-update --force` : نسخهٔ منتشرشده را دوباره نصب می‌کند

به‌روزرسانی از LuCI (Services → Doctor Mobile → Update) و از اپ Dr.OpenWRT هم انجام می‌شود؛ روتر هر ۶ ساعت نسخهٔ جدید را بررسی می‌کند.

روی OpenWrt 19.07 یک بار قبل از دستور بالا: `opkg update && opkg install ca-bundle libustream-mbedtls`

## اپ گوشی Dr.OpenWRT

نسخهٔ 2.4.5+186: [دانلود APK](https://github.com/PoriyaVali/drmobile-updates/releases/download/2.4.5/DrOpenWRT-2.4.5-android.apk) — از سرور ایران: [دانلود](https://drmobjay.com/updates/latest/dropenwrt)

اپ وقتی نسخهٔ جدید خودش یا نسخهٔ جدید دکتر موبایل برای روتر منتشر شود، اعلان می‌دهد.

</div>

## Install or update

On the router as root: `wget -qO- https://raw.githubusercontent.com/PoriyaVali/drmobile-updates/main/openwrt/get.sh | sh` installs the build for its CPU, or updates it to the latest release; settings are kept. Afterwards `drmobile-update` updates, `drmobile-update --check` only reports, `drmobile-update --force` reinstalls. Inside Iran use `https://drmobjay.com/updates/openwrt/get.sh`.

Dr.OpenWRT (phone app) 2.4.5+186: [APK](https://github.com/PoriyaVali/drmobile-updates/releases/download/2.4.5/DrOpenWRT-2.4.5-android.apk) (inside Iran: [https://drmobjay.com/updates/latest/dropenwrt](https://drmobjay.com/updates/latest/dropenwrt))

## Files

The installer picks the right file itself. Each archive also comes in 4 MB pieces (`.000`, `.001`, …) for unstable connections.

| CPU | OpenWrt architecture | Archive | Size | SHA-256 |
|---|---|---|---|---|
| arm64 | aarch64 (ARMv8: Raspberry Pi 4/5, NanoPi R4S/R5S/R6S, MediaTek Filogic, Qualcomm IPQ807x) | [DoctorMobile-2.4.5-openwrt.186-arm64.tar.gz](https://github.com/PoriyaVali/drmobile-updates/releases/download/2.4.5/DoctorMobile-2.4.5-openwrt.186-arm64.tar.gz) | 43.8 MB | `c03634a55021c04b…` |
| armv7 | arm_cortex-a7/a9/a15 (ARMv7: IPQ40xx, MT7623, i.MX6, Raspberry Pi 2/3 32-bit) | [DoctorMobile-2.4.5-openwrt.186-armv7.tar.gz](https://github.com/PoriyaVali/drmobile-updates/releases/download/2.4.5/DoctorMobile-2.4.5-openwrt.186-armv7.tar.gz) | 41.1 MB | `0ec3dd4114f472e3…` |
| armv5 | arm_arm926ej-s and other ARMv5/v6 (Kirkwood, older NAS) | [DoctorMobile-2.4.5-openwrt.186-armv5.tar.gz](https://github.com/PoriyaVali/drmobile-updates/releases/download/2.4.5/DoctorMobile-2.4.5-openwrt.186-armv5.tar.gz) | 41.2 MB | `6e4de45f6c2d98db…` |
| amd64 | x86_64 (PC, virtual machine) | [DoctorMobile-2.4.5-openwrt.186-amd64.tar.gz](https://github.com/PoriyaVali/drmobile-updates/releases/download/2.4.5/DoctorMobile-2.4.5-openwrt.186-amd64.tar.gz) | 48.2 MB | `a992a3ea0dfa8524…` |
| 386 | i386 (32-bit PC) | [DoctorMobile-2.4.5-openwrt.186-386.tar.gz](https://github.com/PoriyaVali/drmobile-updates/releases/download/2.4.5/DoctorMobile-2.4.5-openwrt.186-386.tar.gz) | 41.7 MB | `e6fd1e067036b221…` |
| mipsle | mipsel_24kc / mipsel_74kc (MediaTek MT7621, MT7628/MT7688) | [DoctorMobile-2.4.5-openwrt.186-mipsle.tar.gz](https://github.com/PoriyaVali/drmobile-updates/releases/download/2.4.5/DoctorMobile-2.4.5-openwrt.186-mipsle.tar.gz) | 39.5 MB | `5c7345678e98110b…` |
| mips | mips_24kc (Atheros/Qualcomm ATH79, older TP-Link) | [DoctorMobile-2.4.5-openwrt.186-mips.tar.gz](https://github.com/PoriyaVali/drmobile-updates/releases/download/2.4.5/DoctorMobile-2.4.5-openwrt.186-mips.tar.gz) | 40.2 MB | `a8dd73933d5daa07…` |
| mips64 | mips64 (Octeon) | [DoctorMobile-2.4.5-openwrt.186-mips64.tar.gz](https://github.com/PoriyaVali/drmobile-updates/releases/download/2.4.5/DoctorMobile-2.4.5-openwrt.186-mips64.tar.gz) | 39.1 MB | `fb33e0d34f462b12…` |
| mips64le | mips64el | [DoctorMobile-2.4.5-openwrt.186-mips64le.tar.gz](https://github.com/PoriyaVali/drmobile-updates/releases/download/2.4.5/DoctorMobile-2.4.5-openwrt.186-mips64le.tar.gz) | 38.3 MB | `2bd5bfdcddcada15…` |
| riscv64 | riscv64 | [DoctorMobile-2.4.5-openwrt.186-riscv64.tar.gz](https://github.com/PoriyaVali/drmobile-updates/releases/download/2.4.5/DoctorMobile-2.4.5-openwrt.186-riscv64.tar.gz) | 41.0 MB | `5b6c622873bc166f…` |
| loongarch64 | loongarch64 | [DoctorMobile-2.4.5-openwrt.186-loongarch64.tar.gz](https://github.com/PoriyaVali/drmobile-updates/releases/download/2.4.5/DoctorMobile-2.4.5-openwrt.186-loongarch64.tar.gz) | 41.7 MB | `14cce5547ab32b34…` |

This page is written by the release workflow of Doctor Mobile from `openwrt/version.json`.
