"""Chạy 10 kịch bản với SET STATISTICS IO/TIME + STATISTICS XML, lưu output và plan thật (.sqlplan).
Dùng cùng một bộ tham số cho hai trạng thái để so sánh công bằng:
  python chup_plan_va_io.py --stage sau   --out ket_qua_plan     # CSDL đang ở trạng thái "sau" (có index, thủ tục mới)
  (chạy dua_ve_truoc.sql)
  python chup_plan_va_io.py --stage truoc --out ket_qua_plan     # dùng lại tham so.json đã lưu ở lần "sau"
Các thủ tục có ghi dữ liệu chạy trong BEGIN TRAN ... ROLLBACK.
Kết nối: biến môi trường DB_CONN_STR (chuỗi ODBC đầy đủ)."""
import argparse, json, os, re, time
from datetime import date, datetime, timedelta

import pyodbc

pyodbc.pooling = False


def ket_noi():
    return pyodbc.connect(os.environ["DB_CONN_STR"], autocommit=True)


def col(cur, sql, *p):
    return [r[0] for r in cur.execute(sql, *p).fetchall()]


def chon_tham_so(cur):
    today = date.today()
    t18 = datetime.combine(today, datetime.min.time()) + timedelta(hours=18)
    thang_sau = date(today.year, today.month, 1)
    ngay_mai = today + timedelta(days=1)
    qr = cur.execute("""SELECT TOP 1 hv.MaTheTuQR FROM dbo.HOI_VIEN hv WHERE hv.TrangThaiThe = N'Hoạt động'
        AND EXISTS (SELECT 1 FROM dbo.DANG_KY_GOI d JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi WHERE d.MaHV = hv.MaHV
                    AND d.TrangThaiGoi = N'Hiệu lực' AND g.LoaiDichVu IN (N'Gym', N'Yoga') AND d.NgayKetThuc >= ?)
        AND NOT EXISTS (SELECT 1 FROM dbo.NHAT_KY_CHECKIN n WHERE n.MaHV = hv.MaHV AND n.ThoiGianRa IS NULL
                        AND n.KetQuaXacThuc NOT IN (N'Từ chối', N'Vô hiệu'))
        ORDER BY hv.MaHV DESC""", today).fetchone()[0]
    hv_mo = col(cur, """SELECT TOP 1 MaHV FROM dbo.NHAT_KY_CHECKIN WHERE ThoiGianRa IS NULL
                        AND KetQuaXacThuc NOT IN (N'Từ chối', N'Vô hiệu') ORDER BY MaHV""")[0]
    hd = col(cur, "SELECT TOP 1 MaHD FROM dbo.HOA_DON WHERE TrangThaiHD = N'Chờ thanh toán' ORDER BY MaHD")[0]
    sdt = col(cur, "SELECT SDT FROM dbo.HOI_VIEN WHERE MaHV = 'HV040000'")[0]
    goi = col(cur, """SELECT TOP 1 d.MaDK FROM dbo.DANG_KY_GOI d JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi
                      WHERE g.LoaiDichVu = N'PT 1-1' AND d.TrangThaiGoi = N'Hiệu lực' AND d.SoBuoiPTConLai >= 3
                      AND d.NgayKetThuc >= ? ORDER BY d.MaDK""", ngay_mai)[0]
    pt = col(cur, """SELECT TOP 1 h.MaNV FROM dbo.HUAN_LUYEN_VIEN h JOIN dbo.LICH_SU_CONG_TAC l ON l.MaNV = h.MaNV AND l.DenNgay IS NULL
                     WHERE NOT EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT x WHERE x.MaPT = h.MaNV AND x.NgayTap = ?) ORDER BY h.MaNV""", ngay_mai)[0]
    pt_nhieu = col(cur, "SELECT TOP 1 MaPT FROM dbo.LICH_HEN_PT GROUP BY MaPT ORDER BY COUNT(*) DESC")[0]
    lich = col(cur, """SELECT TOP 1 l.MaLichHen FROM dbo.LICH_HEN_PT l WHERE l.TrangThaiLich = N'Đã hoàn thành'
                       AND EXISTS (SELECT 1 FROM dbo.LICH_SU_CONG_TAC s WHERE s.MaNV = l.MaPT AND s.DenNgay IS NOT NULL
                                   AND l.NgayTap <= s.DenNgay) ORDER BY l.MaLichHen""")[0]
    d = lambda x: x.isoformat()
    return {
        "KB01": {"ten": "KB01 – Quét QR vào cổng (check-in)", "ghi": True,
                 "base": ["EXEC dbo.sp_CheckIn_base ?, 'CN01', NULL, ?", [qr, d(t18)]],
                 "new": ["EXEC dbo.sp_CheckIn ?, 'CN01', NULL, ?", [qr, d(t18)]]},
        "KB02": {"ten": "KB02 – Check-out một hội viên", "ghi": True,
                 "base": ["EXEC dbo.sp_CheckOut_base ?, ?", [hv_mo, d(t18)]],
                 "new": ["EXEC dbo.sp_CheckOut ?, ?", [hv_mo, d(t18)]]},
        "KB03": {"ten": "KB03 – Thanh toán hóa đơn, cộng điểm, xét hạng", "ghi": True,
                 "base": ["EXEC dbo.sp_ThanhToan_base ?, N'VNPay', NULL, ?", [hd, d(t18)]],
                 "new": ["EXEC dbo.sp_ThanhToanHoaDon ?, N'VNPay', NULL, ?", [hd, d(t18)]]},
        "KB04": {"ten": "KB04 – Tra cứu hội viên theo SĐT", "ghi": False,
                 "base": ["EXEC dbo.sp_TimHoiVien_base 'SDT', ?", [sdt]],
                 "new": ["EXEC dbo.sp_TimHoiVien 'SDT', ?", [sdt]]},
        "KB05": {"ten": "KB05 – Đặt lịch PT (kiểm tra trùng, trừ buổi)", "ghi": True,
                 "base": ["EXEC dbo.sp_DatLichPT_base ?, ?, ?, '10:00:00', ?", [goi, pt, d(ngay_mai), d(t18)]],
                 "new": ["EXEC dbo.sp_DatLichPT ?, ?, ?, '10:00:00', ?", [goi, pt, d(ngay_mai), d(t18)]]},
        "KB06": {"ten": "KB06 – Lịch của một PT trong 1 tuần", "ghi": False,
                 "base": ["EXEC dbo.sp_LichCuaPT_base ?, ?, ?", [pt_nhieu, d(today - timedelta(days=14)), d(today - timedelta(days=8))]],
                 "new": ["EXEC dbo.sp_LichCuaPT ?, ?, ?", [pt_nhieu, d(today - timedelta(days=14)), d(today - timedelta(days=8))]]},
        "KB07": {"ten": "KB07 – Báo cáo lấp đầy 12 tháng, mọi chi nhánh", "ghi": False,
                 "base": ["EXEC dbo.sp_BaoCaoLapDay_base ?, ?", [d(date(thang_sau.year - 1, thang_sau.month, 1)), d(thang_sau)]],
                 "new": ["EXEC dbo.sp_BaoCaoLapDay ?, ?", [d(date(thang_sau.year - 1, thang_sau.month, 1)), d(thang_sau)]]},
        "KB08": {"ten": "KB08 – Doanh thu 12 tháng, toàn hệ thống", "ghi": False,
                 "base": ["EXEC dbo.sp_DoanhThuThang_base ?, ?", [d(date(thang_sau.year - 1, thang_sau.month, 1)), d(thang_sau)]],
                 "new": ["EXEC dbo.sp_DoanhThuThang ?, ?", [d(date(thang_sau.year - 1, thang_sau.month, 1)), d(thang_sau)]]},
        "KB09": {"ten": "KB09 – Hoàn thành buổi PT, chốt chi nhánh dạy và hoa hồng", "ghi": True,
                 "pre": ["UPDATE dbo.LICH_HEN_PT SET TrangThaiLich = N'Đã đặt', TyLeHoaHongChot = NULL, TienHoaHongPT = NULL WHERE MaLichHen = ?", [lich]],
                 "base": ["EXEC dbo.sp_HoanThanhBuoiPT_base ?, ?", [lich, d(t18)]],
                 "new": ["EXEC dbo.sp_HoanThanhBuoiPT ?, ?", [lich, d(t18)]]},
        "KB10": {"ten": "KB10 – Đối soát hoa hồng PT tháng 2025-08", "ghi": False,
                 "base": ["EXEC dbo.sp_DoiSoatHoaHong_base '2025-08-01'", []],
                 "new": ["EXEC dbo.sp_DoiSoatHoaHong '2025-08-01'", []]},
    }


def chay(cur, sql, p):
    """Trả về (thông báo STATISTICS IO/TIME, danh sách plan XML, ms đo phía client)."""
    msgs, plans = [], []
    t0 = time.perf_counter()
    cur.execute(sql, *p)
    while True:
        msgs += [m[1] for m in (cur.messages or [])]
        try:
            for r in cur.fetchall():
                if r and isinstance(r[0], str) and r[0].startswith("<ShowPlanXML"):
                    plans.append(r[0])
        except pyodbc.ProgrammingError:
            pass
        if not cur.nextset():
            break
    msgs += [m[1] for m in (cur.messages or [])]
    return msgs, plans, (time.perf_counter() - t0) * 1000


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--stage", choices=["truoc", "sau"], required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    conn = ket_noi(); cur = conn.cursor()
    tp = os.path.join(a.out, "tham_so.json")
    if a.stage == "sau" or not os.path.exists(tp):
        ts = chon_tham_so(cur)
        json.dump(ts, open(tp, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    ts = json.load(open(tp, encoding="utf-8"))
    bien = "new" if a.stage == "sau" else "base"
    kq = {}
    for kb, c in ts.items():
        sql, p = c[bien]
        cur.execute("SET NOCOUNT ON")
        for _ in range(2):                                 # chạy ấm cache, không ghi nhận
            if c["ghi"]: cur.execute("BEGIN TRAN")
            if "pre" in c: cur.execute(c["pre"][0], *c["pre"][1])
            chay(cur, sql, p)
            if c["ghi"]: cur.execute("IF @@TRANCOUNT > 0 ROLLBACK")
        if c["ghi"]: cur.execute("BEGIN TRAN")
        if "pre" in c: cur.execute(c["pre"][0], *c["pre"][1])
        cur.execute("SET STATISTICS IO ON; SET STATISTICS TIME ON; SET STATISTICS XML ON")
        msgs, plans, ms = chay(cur, sql, p)
        cur.execute("SET STATISTICS XML OFF; SET STATISTICS IO OFF; SET STATISTICS TIME OFF")
        if c["ghi"]: cur.execute("IF @@TRANCOUNT > 0 ROLLBACK")
        msgs = [re.sub(r"^\[Microsoft\]\[ODBC Driver \d+ for SQL Server\]\[SQL Server\]", "", m) for m in msgs]
        for i, x in enumerate(plans):
            open(os.path.join(a.out, f"{a.stage}_{kb}_{i}.sqlplan"), "w", encoding="utf-8").write(x)
        kq[kb] = {"lenh": sql, "tham_so": p, "ms_client": round(ms, 2), "thong_bao": msgs, "so_plan": len(plans)}
        reads = sum(int(x) for m in msgs for x in re.findall(r"logical reads (\d+)", m))
        print(f"{a.stage} {kb}: {ms:8.2f} ms  {reads:>9,} logical reads  {len(plans)} plan")
    json.dump(kq, open(os.path.join(a.out, f"{a.stage}.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
