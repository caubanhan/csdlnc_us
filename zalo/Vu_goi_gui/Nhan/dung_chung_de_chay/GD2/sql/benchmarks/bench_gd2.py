#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Đo trước/sau cho KB01-KB10 trên cùng một CSDL.

    python bench_gd2.py --db FitLifeHub_Full --variant base --stage truoc    --out ket_qua.json
    python bench_gd2.py --db FitLifeHub_Full --variant new  --stage sau      --out ket_qua.json

--variant base: gọi các thủ tục *_base (bản chưa tối ưu);  new: gọi thủ tục tối ưu.
Mỗi phép đo: 1 lần khởi động (bỏ), REPS lần tính giờ; báo trung vị/nhỏ nhất (ms, đo ở phía client gồm cả
thời gian nhận kết quả) và số logical reads của lần chạy cuối. Phép đo GHI dữ liệu được bọc BEGIN TRAN ... ROLLBACK
để mọi lượt đo chạy trên cùng trạng thái. Với KB01-KB03 mỗi lượt dùng một hội viên/hóa đơn khác nhau (xoay vòng).
Chỉ số trong báo cáo là số đo sơ bộ trên máy phát triển, không phải kết luận về hệ thống thật.
"""
import argparse
import json
import os
import re
import statistics
import time
from datetime import datetime, date, timedelta

import pyodbc

REPS = 7
POOL = 30


def connect(db: str) -> pyodbc.Connection:
    drivers = [d for d in pyodbc.drivers() if "SQL Server" in d]
    drv = next((d for d in ("ODBC Driver 18 for SQL Server", "ODBC Driver 17 for SQL Server") if d in drivers), drivers[-1])
    cs = os.getenv("DB_CONN_STR") or (f"DRIVER={{{drv}}};SERVER={os.getenv('FITLIFE_SERVER', 'localhost')};DATABASE={db};"
                                      "Trusted_Connection=yes;TrustServerCertificate=yes;")
    conn = pyodbc.connect(cs, autocommit=True)
    conn.timeout = 600
    return conn


def session_reads(cur) -> int:
    """Tổng logical reads tích lũy của phiên hiện tại (sys.dm_exec_sessions, cập nhật khi lô kết thúc)."""
    return cur.execute("SELECT logical_reads FROM sys.dm_exec_sessions WHERE session_id = @@SPID").fetchone()[0]


def run_once(cur, sql: str, params=(), in_tran: bool = False, pre=None):
    if in_tran:
        cur.execute("BEGIN TRAN")
    if pre:                                  # chuẩn bị trong cùng giao dịch, KHÔNG tính vào thời gian đo
        cur.execute(pre[0], pre[1])
    r0 = session_reads(cur)
    t0 = time.perf_counter()
    cur.execute(sql, params)
    rows = 0
    while True:
        try:
            if cur.description:
                rows += len(cur.fetchall())
        except pyodbc.ProgrammingError:
            pass
        if not cur.nextset():
            break
    ms = (time.perf_counter() - t0) * 1000.0
    rd = session_reads(cur) - r0
    if in_tran:
        cur.execute("IF @@TRANCOUNT > 0 ROLLBACK TRAN")
    return ms, rd, rows


def measure(cur, label: str, sql_fn, n_variants: int = 1, in_tran: bool = False, pre_fn=None) -> dict:
    """sql_fn(i) -> (sql, params). Lần i dùng biến thể i % n_variants. pre_fn(i) -> (sql, params) chạy trước, không tính giờ."""
    sql0, p0 = sql_fn(0)
    run_once(cur, sql0, p0, in_tran, pre_fn(0) if pre_fn else None)                                  # khởi động (bỏ)
    times, last_reads, last_rows = [], 0, 0
    for i in range(REPS):
        sql, params = sql_fn(i % n_variants)
        j = i % n_variants
        ms, rd, rows = run_once(cur, sql, params, in_tran, pre_fn(j) if pre_fn else None)
        times.append(ms)
        last_reads, last_rows = rd, rows
    return {"phep_do": label, "trung_vi_ms": round(statistics.median(times), 2), "nho_nhat_ms": round(min(times), 2),
            "logical_reads": last_reads, "so_dong": last_rows}


def col(cur, sql: str, params=()):
    return [r[0] for r in cur.execute(sql, params).fetchall()]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", required=True)
    ap.add_argument("--variant", choices=["base", "new"], required=True)
    ap.add_argument("--stage", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    base = args.variant == "base"
    sfx = "_base" if base else ""

    conn = connect(args.db)
    cur = conn.cursor()
    cur.execute("SET NOCOUNT ON")

    today = date.today()
    t18 = datetime.combine(today, datetime.min.time()) + timedelta(hours=18)
    thang_cuoi = date(today.year, today.month, 1) - timedelta(days=1)
    thang_cuoi = date(thang_cuoi.year, thang_cuoi.month, 1)                      # tháng trước (đã đủ dữ liệu)
    thang_sau = date(today.year, today.month, 1)

    qrs = cur.execute(
        """SELECT TOP (?) hv.MaTheTuQR, hv.MaHV FROM dbo.HOI_VIEN hv
           WHERE hv.TrangThaiThe = N'Hoạt động'
             AND EXISTS (SELECT 1 FROM dbo.DANG_KY_GOI d JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi
                         WHERE d.MaHV = hv.MaHV AND d.TrangThaiGoi = N'Hiệu lực' AND g.LoaiDichVu IN (N'Gym', N'Yoga')
                           AND d.NgayKetThuc >= ?)
             AND NOT EXISTS (SELECT 1 FROM dbo.NHAT_KY_CHECKIN n WHERE n.MaHV = hv.MaHV AND n.ThoiGianRa IS NULL
                             AND n.KetQuaXacThuc NOT IN (N'Từ chối', N'Vô hiệu'))
           ORDER BY hv.MaHV DESC""", POOL, today).fetchall()
    open_hv = col(cur, """SELECT TOP (?) MaHV FROM dbo.NHAT_KY_CHECKIN WHERE ThoiGianRa IS NULL
                          AND KetQuaXacThuc NOT IN (N'Từ chối', N'Vô hiệu') ORDER BY MaHV""", POOL)
    pending = col(cur, "SELECT TOP (?) MaHD FROM dbo.HOA_DON WHERE TrangThaiHD = N'Chờ thanh toán' ORDER BY MaHD", POOL)
    sdt, cccd, ten = cur.execute("SELECT TOP 1 SDT, CCCD, HoTen FROM dbo.HOI_VIEN WHERE MaHV = 'HV040000'").fetchone()
    pt_ma = col(cur, "SELECT TOP 1 MaNV FROM dbo.LICH_SU_CONG_TAC WHERE MaNV LIKE 'NV0%' AND DenNgay IS NOT NULL ORDER BY MaNV")[0]

    kq = []

    def add(name, **kw):
        r = measure(cur, name, **kw)
        r["stage"] = args.stage
        r["variant"] = args.variant
        kq.append(r)
        print(f"{name:55s} {r['trung_vi_ms']:>10.2f} ms  {r['logical_reads']:>10,} reads  {r['so_dong']:>7,} dòng")

    print(f"=== {args.stage} ({args.variant}) trên {args.db} ===")
    # KB01
    add("KB01 check-in", in_tran=True, n_variants=len(qrs),
        sql_fn=lambda i: (f"EXEC dbo.sp_CheckIn{sfx} ?, ?, NULL, ?", (qrs[i][0], "CN01", t18)))
    # KB02
    add("KB02 check-out 1 hội viên", in_tran=True, n_variants=len(open_hv),
        sql_fn=lambda i: (f"EXEC dbo.sp_CheckOut{sfx} ?, ?", (open_hv[i], t18)))
    add("KB02 tự đóng lượt cuối ngày (CN01)", in_tran=True,
        sql_fn=lambda i: (f"EXEC dbo.sp_TuDongDongLuot{sfx} ?", ("CN01",)))
    # KB03
    pay = "sp_ThanhToan_base" if base else "sp_ThanhToanHoaDon"
    add("KB03 thanh toán hóa đơn + điểm/hạng", in_tran=True, n_variants=len(pending),
        sql_fn=lambda i: (f"EXEC dbo.{pay} ?, N'VNPay', NULL, ?", (pending[i], t18)))
    # KB04
    add("KB04 tra cứu theo SĐT", sql_fn=lambda i: (f"EXEC dbo.sp_TimHoiVien{sfx} 'SDT', ?", (sdt,)))
    add("KB04 tra cứu theo CCCD", sql_fn=lambda i: (f"EXEC dbo.sp_TimHoiVien{sfx} 'CCCD', ?", (cccd,)))
    add("KB04 tên bắt đầu bằng 'Nguyễn Văn A'", sql_fn=lambda i: (f"EXEC dbo.sp_TimHoiVien{sfx} 'TEN_BAT_DAU', N'Nguyễn Văn A'", ()))
    add("KB04 tên chứa 'Bình'", sql_fn=lambda i: (f"EXEC dbo.sp_TimHoiVien{sfx} 'TEN_CHUA', N'Bình'", ()))
    add("KB04 tên chứa 'Bình' (cùng giới hạn 50 dòng)",
        sql_fn=lambda i: (f"EXEC dbo.sp_TimHoiVien{'_base50' if base else ''} 'TEN_CHUA', N'Bình'", ()))
    # KB07
    lap = f"dbo.sp_BaoCaoLapDay{sfx}"
    add("KB07 lấp đầy 1 tháng, 1 chi nhánh",
        sql_fn=lambda i: (f"EXEC {lap} ?, ?, 'CN01'", (thang_cuoi, thang_sau)))
    add("KB07 lấp đầy 3 tháng, mọi chi nhánh",
        sql_fn=lambda i: (f"EXEC {lap} ?, ?", (thang_sau - timedelta(days=92), thang_sau)))
    add("KB07 lấp đầy 12 tháng, mọi chi nhánh",
        sql_fn=lambda i: (f"EXEC {lap} ?, ?", (date(thang_sau.year - 1, thang_sau.month, 1), thang_sau)))
    # KB08
    dt = f"dbo.sp_DoanhThuThang{sfx}"
    add("KB08 doanh thu 1 tháng, 1 chi nhánh",
        sql_fn=lambda i: (f"EXEC {dt} ?, ?, 'CN01'", (thang_cuoi, thang_sau)))
    add("KB08 doanh thu 12 tháng, toàn hệ thống",
        sql_fn=lambda i: (f"EXEC {dt} ?, ?", (date(thang_sau.year - 1, thang_sau.month, 1), thang_sau)))
    # KB10
    hh = "dbo.sp_DoiSoatHoaHong_base" if base else "dbo.sp_DoiSoatHoaHong"
    # Tháng 2025-08: còn nhiều PT chưa điều chuyển xong nên cách "chi nhánh hiện tại" gán nhầm (xem sp_SoSanhHoaHongSaiChiNhanh)
    add("KB10 đối soát hoa hồng 1 tháng (2025-08)",
        sql_fn=lambda i: (f"EXEC {hh} ?", (date(2025, 8, 1),)))
    add("KB10 chi nhánh công tác của 1 PT tại 1 ngày",
        sql_fn=lambda i: ("EXEC dbo.sp_ChiNhanhCongTac ?, ?", (pt_ma, date(2025, 12, 15))))

    # KB05, KB06, KB09 (VĐ2 + VĐ5)
    ngay_mai = today + timedelta(days=1)
    goi_pt = col(cur, """SELECT TOP (?) d.MaDK FROM dbo.DANG_KY_GOI d JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi
                         WHERE g.LoaiDichVu = N'PT 1-1' AND d.TrangThaiGoi = N'Hiệu lực' AND d.SoBuoiPTConLai >= 3 AND d.NgayKetThuc >= ?
                         ORDER BY d.MaDK""", (POOL, ngay_mai))
    pts = col(cur, """SELECT TOP 24 h.MaNV FROM dbo.HUAN_LUYEN_VIEN h JOIN dbo.LICH_SU_CONG_TAC l ON l.MaNV = h.MaNV AND l.DenNgay IS NULL ORDER BY h.MaNV""")
    now0 = datetime.now().replace(microsecond=0)
    dat = "sp_DatLichPT_base" if base else "sp_DatLichPT"
    add("KB05 đặt lịch PT (1 buổi, có kiểm tra và trừ buổi)", in_tran=True, n_variants=len(goi_pt),
        sql_fn=lambda i: (f"EXEC dbo.{dat} ?, ?, ?, ?, ?", (goi_pt[i], pts[i % len(pts)], ngay_mai, f"{6 + i % 14:02d}:00:00", now0)))
    pt_nhieu = col(cur, "SELECT TOP 1 MaPT FROM dbo.LICH_HEN_PT GROUP BY MaPT ORDER BY COUNT(*) DESC")[0]
    lich = "sp_LichCuaPT_base" if base else "sp_LichCuaPT"
    add("KB06 lịch của 1 PT, 2 tháng gần nhất",
        sql_fn=lambda i: (f"EXEC dbo.{lich} ?, ?, ?", (pt_nhieu, date(today.year, today.month, 1) - timedelta(days=31), today - timedelta(days=1))))
    add("KB06 lịch của 1 PT, 1 tuần",
        sql_fn=lambda i: (f"EXEC dbo.{lich} ?, ?, ?", (pt_nhieu, today - timedelta(days=14), today - timedelta(days=8))))
    cho_hoan = col(cur, """SELECT TOP (?) l.MaLichHen FROM dbo.LICH_HEN_PT l
                           WHERE l.TrangThaiLich = N'Đã hoàn thành'
                             AND EXISTS (SELECT 1 FROM dbo.LICH_SU_CONG_TAC s WHERE s.MaNV = l.MaPT AND s.DenNgay IS NOT NULL AND l.NgayTap <= s.DenNgay)
                           ORDER BY l.MaLichHen""", POOL)
    hoan = "sp_HoanThanhBuoiPT_base" if base else "sp_HoanThanhBuoiPT"
    add("KB09 hoàn thành buổi PT, chốt chi nhánh dạy và hoa hồng", in_tran=True, n_variants=len(cho_hoan),
        pre_fn=lambda i: ("UPDATE dbo.LICH_HEN_PT SET TrangThaiLich = N'Đã đặt', TyLeHoaHongChot = NULL, TienHoaHongPT = NULL WHERE MaLichHen = ?", (cho_hoan[i],)),
        sql_fn=lambda i: (f"EXEC dbo.{hoan} ?, ?", (cho_hoan[i], now0)))

    old = []
    if os.path.exists(args.out):
        with open(args.out, encoding="utf-8") as f:
            old = [r for r in json.load(f) if r["stage"] != args.stage]
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump(old + kq, f, ensure_ascii=False, indent=1)
    conn.close()


if __name__ == "__main__":
    main()
