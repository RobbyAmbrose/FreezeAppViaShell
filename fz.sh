#!/system/bin/sh

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
LIST_FILE="$SCRIPT_DIR/pkgs.list"

# Buat file daftar awal jika belum ada
if [ ! -f "$LIST_FILE" ]; then
  cat <<'EOF' > "$LIST_FILE"
com.rk88.com2
com.rk88.com3
com.vip666f.com2
com.vip666f.com3
org.chromium.webapk.ad05e0c642a76a2a2_v2
EOF
fi

# Ambil daftar paket disabled dan enabled sekali saja via su
refresh_pkg_lists() {
  DISABLED_PKGS=$(su -c "pm list packages -d --user 0" 2>/dev/null | tr -d '\r')
  ENABLED_PKGS=$(su -c "pm list packages -e --user 0" 2>/dev/null | tr -d '\r')
}

# Tentukan status paket dari cache daftar yang sudah dimuat
get_cached_pkg_status() {
  target_pkg=$(printf '%s' "$1" | tr -d '\r\n' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
  if printf '%s\n' "$DISABLED_PKGS" | grep -qx "package:$target_pkg"; then
    echo "disabled"
  elif printf '%s\n' "$ENABLED_PKGS" | grep -qx "package:$target_pkg"; then
    echo "enabled"
  else
    echo "tidak terpasang"
  fi
}

while true; do
  echo ""
  echo "=== Menu Kontrol Paket ==="
  echo "File daftar: $LIST_FILE"
  echo "1. Disable semua (Bekukan)"
  echo "2. Enable semua (Aktifkan kembali)"
  echo "3. Tambah pkg"
  echo "4. Hapus pkg"
  echo "5. Atur enabled/disabled per pkg"
  echo "0. Keluar"
  printf "Masukkan pilihan [0-5]: "
  read -r pil

  case "$pil" in
    3)
      printf "Masukkan nama paket baru: "
      read -r new_pkg
      new_pkg=$(printf '%s' "$new_pkg" | tr -d '\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
      if [ -z "$new_pkg" ]; then
        echo "Nama paket kosong. Dibatalkan."
      else
        if [ -s "$LIST_FILE" ]; then
          last_char=$(tail -c 1 "$LIST_FILE" 2>/dev/null)
          if [ "$last_char" != "$(printf '\n')" ]; then
            printf '\n' >> "$LIST_FILE"
          fi
        fi

        if grep -qx "$new_pkg" "$LIST_FILE" 2>/dev/null; then
          echo "$new_pkg sudah ada di daftar."
        else
          printf '%s\n' "$new_pkg" >> "$LIST_FILE"
          echo "$new_pkg berhasil ditambahkan ke $LIST_FILE."
        fi
      fi
      ;;
    4)
      pkgs_tmp=$(grep -v '^[[:space:]]*$' "$LIST_FILE" 2>/dev/null | tr -d '\r')
      if [ -z "$pkgs_tmp" ]; then
        echo "Daftar paket kosong."
      else
        total=$(printf '%s\n' "$pkgs_tmp" | wc -l)
        i=1
        printf '%s\n' "$pkgs_tmp" | while IFS= read -r item; do
          echo "$i. $item"
          i=$((i + 1))
        done
        printf "Pilih nomor paket yang ingin dihapus [1-$total]: "
        read -r idx

        case "$idx" in
          ''|*[!0-9]*)
            echo "Nomor tidak valid. Dibatalkan."
            ;;
          *)
            if [ "$idx" -lt 1 ] || [ "$idx" -gt "$total" ]; then
              echo "Nomor di luar jangkauan. Dibatalkan."
            else
              removed=$(printf '%s\n' "$pkgs_tmp" | sed -n "${idx}p")
              printf '%s\n' "$pkgs_tmp" | sed "${idx}d" > "$LIST_FILE"
              echo "$removed berhasil dihapus dari $LIST_FILE."
            fi
            ;;
        esac
      fi
      ;;
    5)
      pkgs_tmp=$(grep -v '^[[:space:]]*$' "$LIST_FILE" 2>/dev/null | tr -d '\r')
      if [ -z "$pkgs_tmp" ]; then
        echo "Daftar paket kosong."
      else
        refresh_pkg_lists
        total=$(printf '%s\n' "$pkgs_tmp" | wc -l)
        echo ""
        echo "--- Daftar Paket & Status ---"
        i=1
        printf '%s\n' "$pkgs_tmp" | while IFS= read -r item; do
          st=$(get_cached_pkg_status "$item")
          echo "$i. $item [$st]"
          i=$((i + 1))
        done

        printf "Pilih nomor paket [1-$total]: "
        read -r idx

        case "$idx" in
          ''|*[!0-9]*)
            echo "Nomor tidak valid. Dibatalkan."
            ;;
          *)
            if [ "$idx" -lt 1 ] || [ "$idx" -gt "$total" ]; then
              echo "Nomor di luar jangkauan. Dibatalkan."
            else
              selected_pkg=$(printf '%s\n' "$pkgs_tmp" | sed -n "${idx}p")
              cur_st=$(get_cached_pkg_status "$selected_pkg")
              echo "Paket terpilih: $selected_pkg (status saat ini: $cur_st)"
              echo "1. Disable (Bekukan)"
              echo "2. Enable (Aktifkan kembali)"
              printf "Pilih aksi untuk paket ini [1/2]: "
              read -r sub_pil

              case "$sub_pil" in
                1)
                  echo "[$selected_pkg] Menjalankan disable..."
                  if su -c "pm disable --user 0 \"$selected_pkg\""; then
                    echo "[SUKSES] disable berhasil untuk $selected_pkg"
                  else
                    echo "[GAGAL] disable gagal untuk $selected_pkg"
                  fi
                  ;;
                2)
                  echo "[$selected_pkg] Menjalankan enable..."
                  if su -c "pm enable --user 0 \"$selected_pkg\""; then
                    echo "[SUKSES] enable berhasil untuk $selected_pkg"
                  else
                    echo "[GAGAL] enable gagal untuk $selected_pkg"
                  fi
                  ;;
                *)
                  echo "Pilihan aksi tidak valid. Dibatalkan."
                  ;;
              esac
            fi
            ;;
        esac
      fi
      ;;
    1|2)
      if [ "$pil" = "1" ]; then
        aksi="disable"
      else
        aksi="enable"
      fi

      pkgs_list=$(grep -v '^[[:space:]]*$' "$LIST_FILE" 2>/dev/null | tr -d '\r')
      if [ -z "$pkgs_list" ]; then
        echo "Daftar paket kosong di $LIST_FILE."
      else
        sukses=0
        gagal=0

        for pkg in $pkgs_list; do
          echo ""
          echo "[$aksi] Memproses: $pkg"
          if su -c "pm $aksi --user 0 \"$pkg\""; then
            echo "[SUKSES] $aksi berhasil untuk $pkg"
            sukses=$((sukses + 1))
          else
            echo "[GAGAL] $aksi gagal untuk $pkg"
            gagal=$((gagal + 1))
          fi
          sleep 2
        done

        echo ""
        echo "Ringkasan '$aksi': $sukses sukses, $gagal gagal."
      fi
      ;;
    0)
      echo "Keluar."
      exit 0
      ;;
    *)
      echo "Pilihan tidak valid."
      ;;
  esac
done
