# pterodactyl-installer-plus

Installer Bash lengkap untuk **Pterodactyl Panel**, **Wings**, fork Panel
Nookure, uninstall, dan tema berbasis Blueprint. Proyek ini merupakan
fork/modifikasi GPLv3 dari
[`pterodactyl-installer`](https://github.com/pterodactyl-installer/pterodactyl-installer)
dan **tidak berafiliasi dengan Pterodactyl Project resmi**.

## Fitur

- Instalasi Panel beserta dependency, database, Nginx, cronjob, dan pteroq.
- Instalasi Wings, Docker, dan service systemd.
- Instalasi Panel + Wings sekaligus.
- Dukungan menu stable/canary dan uninstall Panel/Wings.
- Update Panel v1 yang sudah ada ke fork Panel Nookure resmi, dengan backup
  wajib dan pembersihan maintenance mode.
- Instalasi Blueprint dan sembilan tema gratis: Darkenate, Lumen, Lutheme,
  Techtyl, Abyss Purple, Emerald Abyss, Crimson Abyss, Amber Abyss, NeverPanel,
  tema custom, serta Nebula melalui file berlisensi milik pengguna.
- Update tema gratis yang terpasang ke rilis terbaru.
- Backup Panel dan percobaan dump database sebelum perubahan tema.
- Validasi versi Panel, checksum SHA-256, dan keamanan path di arsip ZIP.

## Nebula

Nebula adalah tema berbayar. Installer ini **tidak membundel, membajak, atau
mengunduh Nebula secara gratis**. Beli dari vendor, lalu masukkan file
`nebula.blueprint` milik Anda:

```bash
bash install.sh --theme nebula --theme-file /root/nebula.blueprint
```

Tautan pembelian:

- <https://www.sourcexchange.net/products/nebula>
- <https://builtbybit.com/resources/nebula.32442>

## Cara menjalankan

Jalankan sebagai `root` di server. Perintah ini membuka menu lengkap:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/HabibihID/pterodactyl-installer-plus/main/install.sh)
```

Opsi di bawah juga bisa ditambahkan di akhir perintah itu, misalnya
`--list-themes`. Dari clone lokal, pakai `sudo bash install.sh`.

### Panel v1 atau v2

Installer menanyakan versi Panel saat instalasi dan memasang rilis stabil
terbarunya.

| | Panel v1 | Panel v2 |
| --- | --- | --- |
| Tema Blueprint | Ya | Tidak |
| Nookure | Ya | Tidak |
| Wings | Ya | Ya |

Pilih v1 jika ingin memakai tema atau Nookure.

### Tema

```bash
sudo bash install.sh --list-themes
sudo bash install.sh --theme darkenate
sudo bash install.sh --theme lumen --theme-version latest
sudo bash install.sh --theme nookure   # mengganti seluruh panel, lihat bagian Nookure
sudo bash install.sh --theme custom --theme-file /root/theme.blueprint
sudo bash install.sh --update-themes
```

Pasang satu tema saja. Hapus tema lama lewat menu sebelum memasang tema lain.

### Nookure

Nookure dipasang di atas Panel v1 yang sudah ada:

```bash
sudo bash install.sh --nookure          # sama dengan --theme nookure
sudo bash install.sh --nookure --nookure-version theme-1.4.0-1.15.2
```

Nookure bukan extension Blueprint. Installer memerlukan PHP 8.2+ dan Composer,
membuat backup Panel wajib, memverifikasi checksum release resmi GitHub,
mempertahankan `.env`, menjalankan langkah update upstream, dan berusaha
mengeluarkan Panel dari maintenance mode jika update gagal. Panel v2 ditolak.

Rilis Nookure biasanya menyusul Panel resmi. Jika basisnya lebih lama daripada
Panel yang terpasang, update dihentikan karena akan menghapus perbaikan keamanan
terbaru. Pakai `--allow-downgrade` jika tetap ingin memasangnya.

Nookure menghapus tema Blueprint yang sudah terpasang. Pasang lagi temanya
setelah Nookure selesai.

Lihat [`docs/NOOKURE.md`](docs/NOOKURE.md) untuk detail dan sumber resmi.

### Memakai fork sendiri

Untuk fork lain, ganti URL repository dengan:

```bash
bash scripts/set-github-repo.sh username/pterodactyl-installer-plus
```

Script akan mengubah nama repository di semua file proyek. Review diff
sebelum commit dan push.

## Kompatibilitas tema

Tema Blueprint hanya untuk Pterodactyl Panel v1.x. Panel v2 ditolak karena
frontend-nya berbeda. Blueprint yang dipakai saat katalog ini dibuat telah
diuji sampai Panel v1.15.1; versi v1 yang lebih baru diberi peringatan dan
harus diuji terlebih dahulu.

Detail tema, backup, checksum, dan format custom package ada di
[`docs/THEMES.md`](docs/THEMES.md).

## Status pengujian

Diuji pada Desember 2026 di Ubuntu 24.04 (x86_64) dengan rilis asli: Panel
v1.15.3 dan v2.0.0, Wings v1.13.6, Nookure, Blueprint, kesembilan tema gratis,
update tema, dan uninstall.

Belum diuji: distro lain, arm64, Let's Encrypt dengan domain asli, Nebula, dan
menjalankan server game di Wings.

## Belum tersedia

- Update Panel atau Wings yang sudah terpasang.
- Restore dari backup. Backup dibuat otomatis di
  `/var/backups/pterodactyl-installer`, tetapi harus dikembalikan manual.
- Tema untuk Panel v2.

## Pengembangan dan pengujian

```bash
sudo bash tests/run-tests.sh
shellcheck -e SC1091 \
  install.sh lib/*.sh installers/*.sh ui/*.sh tests/*.sh scripts/*.sh
```

Test menggunakan mock Blueprint/Nookure sehingga tidak mengubah panel nyata,
tidak menjalankan build Blueprint, Composer, atau update Nookure nyata.

## Lisensi dan atribusi

Kode upstream tetap berada di bawah GNU GPL v3. File `LICENSE`, copyright
upstream, dan atribusi dipertahankan. Proyek ini bukan produk resmi
Pterodactyl.
