"""Thử đồng thời VĐ2 (KB05 đặt lịch PT, KB09 hoàn thành buổi). GHI DỮ LIỆU THẬT: chạy trên snapshot rồi khôi phục.
    --phase base : gỡ index UNIQUE rồi chạy sp_DatLichPT_base (chứng minh lỗi trùng lịch/trừ buổi sai khi chưa chống)
    --phase new  : chạy sp_DatLichPT (UPDLOCK + khóa khoảng + UNIQUE), kiểm tra bất biến
Kịch bản: A. N hội viên khác nhau cùng đặt MỘT PT, MỘT khung giờ.
          B. MỘT gói còn 1 buổi, N luồng đặt N khung giờ khác nhau.
          C. N luồng cùng bấm 'hoàn thành' một buổi (chỉ phase new).
          D. 16 luồng đặt và hủy ngẫu nhiên trên 20 PT x 6 khung giờ (chỉ phase new): kiểm tra bất biến cuối.
          E. Hội viên có HAI gói PT, hai luồng đặt hai PT khác nhau cùng giờ. F. Một gói: 4 luồng đặt + 4 luồng hủy liên tục."""
import argparse, json, os, random, threading
from collections import Counter
from datetime import date, datetime, timedelta

import pyodbc


def connect(db):
    cs = os.getenv("DB_CONN_STR") or (f"DRIVER={{ODBC Driver 18 for SQL Server}};SERVER={os.getenv('FITLIFE_SERVER', 'localhost')};"
                                      f"DATABASE={db};Trusted_Connection=yes;TrustServerCertificate=yes;")
    c = pyodbc.connect(cs, autocommit=True)
    c.timeout = 120
    return c


def chay(luong):
    ts = [threading.Thread(target=f) for f in luong]
    [t.start() for t in ts]
    [t.join() for t in ts]


def goi(db, sql, args, out, barrier=None):
    c = connect(db)
    try:
        if barrier:
            barrier.wait()
        cur = c.cursor()
        cur.execute(sql, *args)
        r = cur.fetchone()
        out.append(("ok", r[0], r[1] if len(r) > 1 else None))
    except pyodbc.Error as e:
        out.append(("err", str(e)[:140], e.args[0] if e.args else ""))
    finally:
        c.close()


def goi_ten(phase):
    return "dbo.sp_DatLichPT_base ?, ?, ?, ?, ?, ?" if phase == "base" else "dbo.sp_DatLichPT ?, ?, ?, ?, ?, ?"


def chuan_bi(db, n_pkg, n_pt):
    cur = connect(db).cursor()
    ngay = date.today() + timedelta(days=1)
    pkgs = [(r[0], r[1]) for r in cur.execute("""SELECT TOP (?) d.MaDK, d.MaHV FROM dbo.DANG_KY_GOI d JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi
        WHERE g.LoaiDichVu = N'PT 1-1' AND d.TrangThaiGoi = N'Hiệu lực' AND d.SoBuoiPTConLai >= 3 AND d.NgayKetThuc >= ?
        AND NOT EXISTS (SELECT 1 FROM dbo.DANG_KY_GOI d2 JOIN dbo.GOI_DICH_VU g2 ON g2.MaGoi = d2.MaGoi WHERE d2.MaHV = d.MaHV AND g2.LoaiDichVu = N'PT 1-1' AND d2.MaDK <> d.MaDK AND d2.TrangThaiGoi = N'Hiệu lực')
        AND NOT EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT l JOIN dbo.DANG_KY_GOI d3 ON d3.MaDK = l.MaDK WHERE d3.MaHV = d.MaHV AND l.NgayTap = ? AND l.TrangThaiLich <> N'Hủy')
        ORDER BY d.MaDK""", n_pkg, ngay, ngay).fetchall()]
    pts = [r[0] for r in cur.execute("""SELECT TOP (?) h.MaNV FROM dbo.HUAN_LUYEN_VIEN h JOIN dbo.LICH_SU_CONG_TAC l ON l.MaNV = h.MaNV AND l.DenNgay IS NULL
        WHERE NOT EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT x WHERE x.MaPT = h.MaNV AND x.NgayTap = ?) ORDER BY h.MaNV""", n_pt, ngay)]
    return ngay, pkgs, pts


def bat_bien(db, ngay, ma_dks):
    cur = connect(db).cursor()
    trung = cur.execute("""SELECT COUNT(*) FROM (SELECT MaPT, NgayTap, GioBatDau FROM dbo.LICH_HEN_PT WHERE NgayTap = ? AND TrangThaiLich <> N'Hủy'
                           GROUP BY MaPT, NgayTap, GioBatDau HAVING COUNT(*) > 1) x""", ngay).fetchone()[0]
    am = cur.execute("SELECT COUNT(*) FROM dbo.DANG_KY_GOI WHERE SoBuoiPTConLai < 0").fetchone()[0]
    lech = 0
    if ma_dks:
        ph = ",".join("?" * len(ma_dks))
        lech = cur.execute(f"""SELECT COUNT(*) FROM dbo.DANG_KY_GOI d JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi
            CROSS APPLY (SELECT COUNT(*) n FROM dbo.LICH_HEN_PT l WHERE l.MaDK = d.MaDK AND l.TrangThaiLich <> N'Hủy') x
            WHERE d.MaDK IN ({ph}) AND d.SoBuoiPTConLai <> g.TongBuoiPT - x.n""", *ma_dks).fetchone()[0]
    return {"khung_gio_bi_dat_hon_1_lan": trung, "goi_am_buoi": am, "goi_lech_so_buoi_voi_lich": lech}


def kb_a(db, phase, ngay, pkgs, pt, n=8):
    out, b = [], threading.Barrier(n)
    now = datetime.now().replace(microsecond=0)
    chay([lambda dk=dk: goi(db, "EXEC " + goi_ten(phase), (dk, pt, ngay, "10:00:00", now, 150), out, b) for dk, _ in pkgs[:n]])
    dem = Counter(o[1] if o[0] == "ok" else "ERR:" + str(o[2]) for o in out)
    cur = connect(db).cursor()
    dat = cur.execute("SELECT COUNT(*) FROM dbo.LICH_HEN_PT WHERE MaPT = ? AND NgayTap = ? AND GioBatDau = '10:00' AND TrangThaiLich <> N'Hủy'", pt, ngay).fetchone()[0]
    return {"luong": n, "ket_qua": dict(dem), "so_lich_cung_pt_cung_gio_trong_bang": dat}, [d for d, _ in pkgs[:n]]


def kb_b(db, phase, ngay, pkg, pts, n=8):
    cur = connect(db).cursor()
    cur.execute("UPDATE dbo.DANG_KY_GOI SET SoBuoiPTConLai = 1 WHERE MaDK = ?", pkg)
    out, b = [], threading.Barrier(n)
    now = datetime.now().replace(microsecond=0)
    chay([lambda i=i: goi(db, "EXEC " + goi_ten(phase), (pkg, pts[i], ngay, f"{14 + i}:00:00", now, 150), out, b) for i in range(n)])
    dem = Counter(o[1] if o[0] == "ok" else "ERR:" + str(o[2]) for o in out)
    so = cur.execute("SELECT COUNT(*) FROM dbo.LICH_HEN_PT WHERE MaDK = ? AND NgayTap = ? AND TrangThaiLich <> N'Hủy'", pkg, ngay).fetchone()[0]
    con = cur.execute("SELECT SoBuoiPTConLai FROM dbo.DANG_KY_GOI WHERE MaDK = ?", pkg).fetchone()[0]
    return {"luong": n, "ket_qua": dict(dem), "so_lich_tao_ra_cho_goi_con_1_buoi": so, "so_buoi_con_lai_sau": con}


def kb_c(db, pt, pkg, n=6):
    cur = connect(db).cursor()
    cn = cur.execute("SELECT TOP 1 MaCN FROM dbo.LICH_SU_CONG_TAC WHERE MaNV = ? AND DenNgay IS NULL", pt).fetchone()[0]
    ngay = date.today() - timedelta(days=1)
    cur.execute("""INSERT dbo.LICH_HEN_PT (MaLichHen, NgayTap, GioBatDau, GioKetThuc, ThoiDiemTao, TrangThaiLich, MaDK, MaPT, MaCNDay)
                   VALUES ('LHTESTC001', ?, '05:30', '06:30', DATEADD(DAY, -2, CAST(? AS DATETIME2(0))), N'Đã đặt', ?, ?, ?)""", ngay, ngay, pkg, pt, cn)
    out, b = [], threading.Barrier(n)
    chay([lambda: goi(db, "EXEC dbo.sp_HoanThanhBuoiPT 'LHTESTC001'", (), out, b) for _ in range(n)])
    return {"luong": n, "ket_qua": dict(Counter(o[1] if o[0] == "ok" else "ERR" for o in out))}


def kb_d(db, ngay, pkgs, pts, luong=16, vong=40):
    random.seed(7)
    dem, loi = Counter(), []
    gio = [f"{h}:00:00" for h in range(7, 13)]
    ma_cho = {}

    def lam(idx):
        c = connect(db)
        cur = c.cursor()
        r = random.Random(idx)
        for _ in range(vong):
            try:
                if r.random() < 0.8 or not ma_cho:
                    dk = r.choice(pkgs)[0]
                    cur.execute("EXEC dbo.sp_DatLichPT ?, ?, ?, ?, ?, ?", dk, r.choice(pts), ngay, r.choice(gio), datetime.now().replace(microsecond=0), 0)
                    x = cur.fetchone()
                    dem[x[0] if x[0] == "Thành công" else "Lỗi: " + str(x[1])[:35]] += 1
                    if x[0] == "Thành công":
                        ma_cho[x[2]] = dk
                else:
                    ma = r.choice(list(ma_cho))
                    cur.execute("EXEC dbo.sp_HuyLichPT ?, N'Hội viên', N'Bận', ?", ma, datetime.now())
                    dem["huy_" + cur.fetchone()[0]] += 1
                    ma_cho.pop(ma, None)
            except pyodbc.Error as e:
                loi.append(str(e)[:100])
        c.close()
    chay([lambda i=i: lam(i) for i in range(luong)])
    return {"luong": luong, "vong_moi_luong": vong, "dem": dict(dem), "loi_sql": len(loi), "mau_loi": loi[:3]}


def kb_e(db, ngay, pkg_a, pts, vong=8):
    """E. Một hội viên có HAI gói PT; mỗi vòng hai luồng đặt hai PT KHÁC NHAU cùng giờ: đúng 1 thành công mỗi vòng."""
    cur = connect(db).cursor()
    r = cur.execute("SELECT MaHV, MaGoi, MaHD, NgayBatDau, NgayKetThuc, DonGiaBan FROM dbo.DANG_KY_GOI WHERE MaDK = ?", pkg_a).fetchone()
    cur.execute("""INSERT dbo.DANG_KY_GOI (MaDK, DonGiaBan, GiamGiaRieng, NgayBatDau, NgayKetThuc, SoBuoiPTConLai, TrangThaiGoi, MaHV, MaGoi, MaHD)
                   VALUES ('DKTESTE001', ?, 0, ?, ?, 5, N'Hiệu lực', ?, ?, ?)""", r.DonGiaBan, r.NgayBatDau, r.NgayKetThuc, r.MaHV, r.MaGoi, r.MaHD)
    thanh_cong = []
    now = datetime.now().replace(microsecond=0)
    for v in range(vong):
        out, b = [], threading.Barrier(2)
        gio = f"{7 + v}:00:00"
        chay([lambda: goi(db, "EXEC dbo.sp_DatLichPT ?, ?, ?, ?, ?, ?", (pkg_a, pts[v], ngay, gio, now, 100), out, b),
              lambda: goi(db, "EXEC dbo.sp_DatLichPT ?, ?, ?, ?, ?, ?", ("DKTESTE001", pts[8 + v], ngay, gio, now, 100), out, b)])
        thanh_cong.append(sum(1 for o in out if o[0] == "ok" and o[1] == "Thành công"))
    trung = cur.execute("""SELECT COUNT(*) FROM (SELECT l.NgayTap, l.GioBatDau FROM dbo.LICH_HEN_PT l JOIN dbo.DANG_KY_GOI d ON d.MaDK = l.MaDK
                           WHERE d.MaHV = ? AND l.NgayTap = ? AND l.TrangThaiLich <> N'Hủy' GROUP BY l.NgayTap, l.GioBatDau HAVING COUNT(*) > 1) x""", r.MaHV, ngay).fetchone()[0]
    return {"vong": vong, "thanh_cong_moi_vong": thanh_cong, "gio_hoi_vien_bi_dat_hon_1_lan": trung}


def kb_f(db, ngay, pkg, pts, luong=8, vong=25):
    """F. Một gói: 4 luồng đặt và 4 luồng hủy liên tục (thứ tự khóa đặt/hủy): không lỗi SQL, số buổi khớp lịch."""
    cur = connect(db).cursor()
    dem, loi, ma_lich = Counter(), [], []
    lock = threading.Lock()
    now = datetime.now().replace(microsecond=0)

    def dat(i):
        r = random.Random(100 + i)
        c = connect(db).cursor()
        for _ in range(vong):
            try:
                c.execute("EXEC dbo.sp_DatLichPT ?, ?, ?, ?, ?, ?", pkg, r.choice(pts), ngay, f"{r.randint(15, 20)}:00:00", now, 0)
                x = c.fetchone()
                dem["dat_" + (x[0] if x[0] == "Thành công" else "loi")] += 1
                if x[0] == "Thành công":
                    with lock:
                        ma_lich.append(x[2])
            except pyodbc.Error as e:
                loi.append(str(e)[:100])

    def huy(i):
        r = random.Random(200 + i)
        c = connect(db).cursor()
        for _ in range(vong):
            with lock:
                ma = ma_lich.pop(r.randrange(len(ma_lich))) if ma_lich else None
            if not ma:
                continue
            try:
                c.execute("EXEC dbo.sp_HuyLichPT ?, N'Hội viên', N'Bận', ?", ma, now)
                dem["huy_" + c.fetchone()[0]] += 1
            except pyodbc.Error as e:
                loi.append(str(e)[:100])

    chay([lambda i=i: dat(i) for i in range(luong // 2)] + [lambda i=i: huy(i) for i in range(luong // 2)])
    lech = cur.execute("""SELECT COUNT(*) FROM dbo.DANG_KY_GOI d JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi
        CROSS APPLY (SELECT COUNT(*) n FROM dbo.LICH_HEN_PT l WHERE l.MaDK = d.MaDK AND l.TrangThaiLich <> N'Hủy') x
        WHERE d.MaDK = ? AND d.SoBuoiPTConLai <> g.TongBuoiPT - x.n""", pkg).fetchone()[0]
    return {"luong": luong, "dem": dict(dem), "loi_sql": len(loi), "mau_loi": loi[:3], "goi_lech_so_buoi_voi_lich": lech}


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", default="FitLifeHub_Full")
    ap.add_argument("--phase", choices=["base", "new"], required=True)
    ap.add_argument("--out", default=None)
    a = ap.parse_args()
    ngay, pkgs, pts = chuan_bi(a.db, 60, 24)
    res = {"phase": a.phase}
    if a.phase == "base":
        connect(a.db).cursor().execute("IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_LICH_HEN_PT_MaPT_NgayTap_Gio') DROP INDEX UX_LICH_HEN_PT_MaPT_NgayTap_Gio ON dbo.LICH_HEN_PT")
    res["A"], dks = kb_a(a.db, a.phase, ngay, pkgs, pts[0])
    res["A_bat_bien"] = bat_bien(a.db, ngay, dks)
    res["B"] = kb_b(a.db, a.phase, ngay, pkgs[20][0], pts[1:9])
    res["B_bat_bien"] = bat_bien(a.db, ngay, [])      # số buổi gói B được đặt tay = 1 nên không đối chiếu với tổng buổi
    if a.phase == "new":
        res["C_hoan_thanh_trung"] = kb_c(a.db, pts[10], pkgs[29][0])
        res["D_hon_hop"] = kb_d(a.db, ngay, pkgs[30:60], pts[10:24])
        res["D_bat_bien"] = bat_bien(a.db, ngay, [d for d, _ in pkgs[30:60]])
        res["E_hai_goi_cung_hoi_vien"] = kb_e(a.db, ngay + timedelta(days=1), pkgs[40][0], pts)   # ngày khác để không va với kịch bản B/D
        res["F_dat_huy_cung_goi"] = kb_f(a.db, ngay, pkgs[45][0], pts[10:20])
    print(json.dumps(res, ensure_ascii=False, indent=1))
    if a.out:
        json.dump(res, open(a.out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
