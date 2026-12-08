#!/usr/bin/env bash
# Chạy đo trước / chỉ phân vùng / sau trên CSDL đã nạp dữ liệu (FITLIFE_DB, mặc định FitLifeHub_Full). Cần sqlcmd và python.
set -e
DB="${FITLIFE_DB:-FitLifeHub_Full}"; Q="sqlcmd -S ${FITLIFE_SERVER:-localhost} -E -C -I -f 65001 -d $DB -b"
cd "$(dirname "$0")/../.."
export FITLIFE_DB="$DB" PYTHONIOENCODING=utf-8
OUT=sql/benchmarks/ket_qua_full.json; rm -f "$OUT"
$Q -i sql/10a_sua_so_buoi_pt.sql >/dev/null                   # SoBuoiPTConLai khớp lịch hẹn (bản seed cũ để ngẫu nhiên)
for t in NHAT_KY_CHECKIN DANG_KY_GOI HOA_DON HOI_VIEN THANH_TOAN LICH_HEN_PT CHI_TIET_BAN_SP LICH_SU_DIEM; do $Q -Q "UPDATE STATISTICS dbo.$t WITH FULLSCAN"; done
$Q -i sql/02_procs_baseline_vd1_vd4.sql; $Q -i sql/06_baseline_kb07_kb08_kb10.sql; $Q -i sql/10_baseline_kb05_kb06_kb09.sql
$Q -Q "IF OBJECT_ID('dbo.NHAT_KY_CHECKIN_LUU_TRU') IS NOT NULL EXEC('IF NOT EXISTS (SELECT 1 FROM dbo.NHAT_KY_CHECKIN_LUU_TRU) DROP TABLE dbo.NHAT_KY_CHECKIN_LUU_TRU')"   # bảng lưu trữ (09) rỗng thì gỡ để gỡ phân vùng được
$Q -i sql/benchmarks/dua_ve_truoc.sql                        # bỏ index/trigger/phân vùng, REBUILD để không còn phân mảnh
python sql/benchmarks/bench_gd2.py --db "$DB" --variant base --stage truoc --out "$OUT"
$Q -i sql/03_partition.sql >/dev/null
python sql/benchmarks/bench_gd2.py --db "$DB" --variant base --stage phan_vung --out "$OUT"
for f in 04_indexes_vd1_vd4 05_procs_vd1_vd4 07_indexes_kb07_kb08_kb10 08_procs_kb07_kb08_kb10 11_indexes_kb05_kb06_kb09 12_procs_kb05_kb06_kb09; do $Q -i sql/$f.sql >/dev/null; done
$Q -Q "EXEC dbo.sp_NapTongHopCheckin '2025-01-01','$(date +%Y-%m-%d)'; EXEC dbo.sp_NapTongHopDoanhThu '2025-01-01','$(date -d tomorrow +%Y-%m-%d)', 1; UPDATE STATISTICS dbo.NHAT_KY_CHECKIN WITH FULLSCAN" >/dev/null
python sql/benchmarks/bench_gd2.py --db "$DB" --variant new --stage sau --out "$OUT"
$Q -i sql/09_luu_tru_switch.sql >/dev/null                   # lưu trữ theo phân vùng (SWITCH), sau khi đã đo
