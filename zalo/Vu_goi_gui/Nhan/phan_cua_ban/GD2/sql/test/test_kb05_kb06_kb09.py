"""Kiểm thử chức năng KB05, KB06, KB09 (sp_DatLichPT, sp_LichCuaPT, sp_HoanThanhBuoiPT, sp_HuyLichPT).
Toàn bộ chạy trong MỘT giao dịch rồi ROLLBACK (không để lại dấu vết). Mỗi phép in OK/LOI.
    python test_kb05_kb06_kb09.py --db FitLifeHub_Full"""
import argparse, os, sys
from datetime import date, datetime, timedelta

import pyodbc


def connect(db):
    cs = os.getenv("DB_CONN_STR") or (f"DRIVER={{ODBC Driver 18 for SQL Server}};SERVER={os.getenv('FITLIFE_SERVER', 'localhost')};"
                                      f"DATABASE={db};Trusted_Connection=yes;TrustServerCertificate=yes;")
    return pyodbc.connect(cs, autocommit=False)


def main(db):
    c = connect(db)
    cur = c.cursor()
    ket_qua = []
    ok = lambda ten, dk: ket_qua.append((ten, "OK" if dk else "LOI"))

    def goi(sql, *a):
        cur.execute(sql, *a)
        r = cur.fetchall() if cur.description else []
        while cur.nextset():
            pass
        return r

    ngay = date.today() + timedelta(days=1)
    now = datetime.now().replace(microsecond=0)
    pt = cur.execute("""SELECT TOP 1 h.MaNV, l.MaCN FROM dbo.HUAN_LUYEN_VIEN h JOIN dbo.LICH_SU_CONG_TAC l ON l.MaNV = h.MaNV AND l.DenNgay IS NULL
                        AND NOT EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT x WHERE x.MaPT = h.MaNV AND x.NgayTap = ?)
                        ORDER BY h.MaNV DESC""", ngay).fetchone()
    pt2 = cur.execute("""SELECT TOP 1 h.MaNV FROM dbo.HUAN_LUYEN_VIEN h JOIN dbo.LICH_SU_CONG_TAC l ON l.MaNV = h.MaNV AND l.DenNgay IS NULL
                         WHERE h.MaNV <> ? AND NOT EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT x WHERE x.MaPT = h.MaNV AND x.NgayTap = ?) ORDER BY h.MaNV""", pt[0], ngay).fetchone()[0]
    base = """SELECT TOP 1 d.MaDK, d.MaHV, d.SoBuoiPTConLai FROM dbo.DANG_KY_GOI d JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi
              WHERE g.LoaiDichVu = N'PT 1-1' AND d.TrangThaiGoi = N'Hiệu lực' AND d.SoBuoiPTConLai > 3 AND d.NgayKetThuc >= ? {x}
              AND NOT EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT l JOIN dbo.DANG_KY_GOI d2 ON d2.MaDK = l.MaDK WHERE d2.MaHV = d.MaHV AND l.NgayTap = ? AND l.TrangThaiLich <> N'Hủy')
              ORDER BY d.MaDK {o}"""
    dk1 = cur.execute(base.format(x="", o=""), ngay, ngay).fetchone()
    dk2 = cur.execute(base.format(x=f"AND d.MaHV <> '{dk1[1]}'", o="DESC"), ngay, ngay).fetchone()
    dkgym = cur.execute("""SELECT TOP 1 d.MaDK FROM dbo.DANG_KY_GOI d JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi
                           WHERE g.LoaiDichVu = N'Gym' AND d.TrangThaiGoi = N'Hiệu lực' AND d.NgayKetThuc >= ?""", ngay).fetchone()[0]
    con = lambda dk: cur.execute("SELECT SoBuoiPTConLai FROM dbo.DANG_KY_GOI WHERE MaDK = ?", dk).fetchone()[0]
    dat = lambda dk, p, gio, tdiem=now: goi("EXEC dbo.sp_DatLichPT ?, ?, ?, ?, ?", dk, p, ngay, gio, tdiem)[0]

    con0 = dk1[2]
    r = dat(dk1[0], pt[0], "10:00:00")
    ma1 = r.MaLichHen
    ok("T1 dat thanh cong, tru 1 buoi, MaCNDay = chi nhanh cua PT", r.KetQua == "Thành công" and ma1 and con(dk1[0]) == con0 - 1 and r.MaCNDay == pt[1])
    r = dat(dk2[0], pt[0], "10:00:00")
    ok("T2 cung PT cung gio bi chan", r.KetQua == "Lỗi" and r.GhiChu.startswith("Trùng lịch"))
    r = dat(dk2[0], pt[0], "10:30:00")
    ok("T3 chong gio mot phan bi chan", r.KetQua == "Lỗi" and r.GhiChu.startswith("Trùng lịch"))
    r = dat(dk1[0], pt2, "10:00:00")
    ok("T4 hoi vien trung gio voi PT khac bi chan", r.KetQua == "Lỗi" and r.GhiChu.startswith("Hội viên đã có"))
    r = goi("EXEC dbo.sp_DatLichPT ?, ?, ?, ?, ?", dk2[0], pt[0], ngay, "12:00:00", datetime(2099, 1, 1))[0]
    ok("T5 dat vao qua khu bi chan", "quá khứ" in (r.GhiChu or ""))
    r = dat(dkgym, pt[0], "12:00:00")
    ok("T6 goi Gym bi chan", "không phải gói PT" in (r.GhiChu or ""))
    cur.execute("UPDATE dbo.DANG_KY_GOI SET SoBuoiPTConLai = 0 WHERE MaDK = ?", dk2[0])
    r = dat(dk2[0], pt[0], "13:00:00")
    ok("T7 het buoi bi chan", "hết buổi" in (r.GhiChu or ""))
    cur.execute("UPDATE dbo.DANG_KY_GOI SET SoBuoiPTConLai = 5 WHERE MaDK = ?", dk2[0])
    r = dat(dk2[0], pt[0], "03:00:00")
    ok("T8 ngoai gio chi nhanh bi chan", "Ngoài giờ" in (r.GhiChu or ""))
    r = dat(dk2[0], pt[0], "23:30:00")
    ok("T8b buoi 23:30 vat qua nua dem bi chan", r.KetQua == "Lỗi" and "Ngoài giờ" in (r.GhiChu or ""))
    h = goi("EXEC dbo.sp_HuyLichPT ?, N'Hội viên', N'Bận', ?", ma1, now)[0]
    r = dat(dk2[0], pt[0], "10:00:00")
    ok("T9 huy hoan buoi + dat lai khung gio da huy", h.KetQua == "Đã hủy" and con(dk1[0]) == con0 and r.KetQua == "Thành công")
    ma_ngay_mai = r.MaLichHen
    h = goi("EXEC dbo.sp_HuyLichPT ?, N'', N'', ?", ma_ngay_mai, now)[0]
    ok("T9b huy thieu ly do bi chan", h.KetQua == "Lỗi")
    def gio_trong(p, ng, bo=()):
        dung = {r[0] for r in cur.execute("SELECT DATEPART(HOUR, GioBatDau) FROM dbo.LICH_HEN_PT WHERE MaPT = ? AND NgayTap = ? AND TrangThaiLich <> N'Hủy'", p, ng)}
        return next(h for h in range(5, 22) if h not in dung and h not in bo)
    # T10: PT đã điều chuyển; lịch gán nhầm chi nhánh mới, hoàn thành phải chốt chi nhánh tại ngày tập
    ptc = cur.execute("""SELECT TOP 1 l.MaNV, l.MaCN, DATEADD(DAY, -1, l.DenNgay) FROM dbo.LICH_SU_CONG_TAC l
                         WHERE l.DenNgay IS NOT NULL AND l.MaNV IN (SELECT MaNV FROM dbo.HUAN_LUYEN_VIEN) ORDER BY l.MaNV, l.TuNgay""").fetchone()
    cn_moi = cur.execute("SELECT MaCN FROM dbo.LICH_SU_CONG_TAC WHERE MaNV = ? AND DenNgay IS NULL", ptc[0]).fetchone()[0]
    dkh = cur.execute("""SELECT TOP 1 d.MaDK FROM dbo.DANG_KY_GOI d JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi
                         WHERE g.LoaiDichVu = N'PT 1-1' AND d.TrangThaiGoi = N'Hiệu lực' ORDER BY d.MaDK DESC""").fetchone()[0]
    h1 = gio_trong(ptc[0], ptc[2])
    cur.execute("""INSERT dbo.LICH_HEN_PT (MaLichHen, NgayTap, GioBatDau, GioKetThuc, ThoiDiemTao, TrangThaiLich, MaDK, MaPT, MaCNDay)
                   VALUES ('LHTEST0001', ?, ?, ?, DATEADD(DAY, -2, CAST(? AS DATETIME2(0))), N'Đã đặt', ?, ?, ?)""", ptc[2], f"{h1:02d}:00", f"{h1 + 1:02d}:00", ptc[2], dkh, ptc[0], cn_moi)
    r = goi("EXEC dbo.sp_HoanThanhBuoiPT 'LHTEST0001', ?", now)[0]
    dung = cur.execute("""SELECT ROUND((d.DonGiaBan - d.GiamGiaRieng) / g.TongBuoiPT * h.TyLeHoaHongMacDinh, 2)
                          FROM dbo.DANG_KY_GOI d JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi, dbo.HUAN_LUYEN_VIEN h WHERE d.MaDK = ? AND h.MaNV = ?""", dkh, ptc[0]).fetchone()[0]
    row = cur.execute("SELECT MaCNDay, TienHoaHongPT, TrangThaiLich FROM dbo.LICH_HEN_PT WHERE MaLichHen = 'LHTEST0001'").fetchone()
    ok("T10 hoan thanh: chi nhanh tai ngay tap (khac chi nhanh hien tai), tien dung",
       r.KetQua == "Đã hoàn thành" and ptc[1] != cn_moi and r.MaCNDay == ptc[1] and row[0] == ptc[1] and row[1] == dung and row[2] == "Đã hoàn thành")
    r = goi("EXEC dbo.sp_HoanThanhBuoiPT 'LHTEST0001', ?", now)[0]
    ok("T11 hoan thanh lan hai bi chan", r.KetQua == "Lỗi")
    r = goi("EXEC dbo.sp_HoanThanhBuoiPT ?, ?", ma_ngay_mai, now)[0]
    ok("T12 buoi chua ket thuc khong hoan thanh duoc", "chưa kết thúc" in (r.GhiChu or ""))
    h2 = gio_trong(ptc[0], ptc[2], bo=(h1,))
    cur.execute("""INSERT dbo.LICH_HEN_PT (MaLichHen, NgayTap, GioBatDau, GioKetThuc, ThoiDiemTao, TrangThaiLich, MaDK, MaPT, MaCNDay)
                   VALUES ('LHTEST0002', ?, ?, ?, DATEADD(DAY, -2, CAST(? AS DATETIME2(0))), N'Đã đặt', ?, ?, ?)""", ptc[2], f"{h2:02d}:00", f"{h2 + 1:02d}:00", ptc[2], dkh, ptc[0], cn_moi)
    h = goi("EXEC dbo.sp_HuyLichPT 'LHTEST0002', N'Lễ tân', N'Thử', ?", now)[0]
    ok("T12b khong huy duoc buoi da bat dau", h.KetQua == "Lỗi" and "đã bắt đầu" in (h.GhiChu or ""))
    # T13: KB06 khớp bản đối chứng
    ptx = cur.execute("SELECT TOP 1 MaPT FROM dbo.LICH_HEN_PT GROUP BY MaPT ORDER BY COUNT(*) DESC").fetchone()[0]
    a = goi("EXEC dbo.sp_LichCuaPT_base ?, '2026-10-01', '2026-11-27'", ptx)
    b = goi("EXEC dbo.sp_LichCuaPT ?, '2026-10-01', '2026-11-27'", ptx)
    key = lambda r: tuple(r)
    sorted_ok = [(x.NgayTap, x.GioBatDau) for x in b] == sorted((x.NgayTap, x.GioBatDau) for x in b)
    ok("T13 sp_LichCuaPT = ban doi chung, co du lieu, da sap xep, khong co lich huy",
       len(a) > 0 and sorted(map(key, a)) == sorted(map(key, b)) and sorted_ok and all(x.TrangThaiLich != "Hủy" for x in b))
    c.rollback()
    n = cur.execute("SELECT COUNT(*) FROM dbo.LICH_HEN_PT WHERE MaLichHen = 'LHTEST0001'").fetchone()[0]
    ok("T14 sau ROLLBACK khong con lich thu", n == 0)
    for ten, kq in ket_qua:
        print(f"{ten:90s} {kq}")
    return all(k == "OK" for _, k in ket_qua)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", default="FitLifeHub_Full")
    sys.exit(0 if main(ap.parse_args().db) else 1)
