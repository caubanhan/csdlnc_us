"""Xuất execution plan THỰC (STATISTICS XML) ra file .sqlplan (mở được bằng SSMS) và in số phân vùng được đọc.
Chạy:  python xuat_plan.py --db FitLifeHub_Full --stage sau|truoc --dir plans"""
import argparse, os, re
from datetime import date, timedelta

import pyodbc


def connect(db):
    cs = os.getenv("DB_CONN_STR") or (f"DRIVER={{ODBC Driver 18 for SQL Server}};SERVER={os.getenv('FITLIFE_SERVER', 'localhost')};"
                                      f"DATABASE={db};Trusted_Connection=yes;TrustServerCertificate=yes;")
    return pyodbc.connect(cs, autocommit=True)


def lay_plan(cur, sql, args):
    cur.execute("SET STATISTICS XML ON")
    cur.execute(sql, *args)
    xml = None
    while True:
        try:
            for r in cur.fetchall():
                if r and isinstance(r[0], str) and r[0].startswith("<ShowPlanXML"):
                    xml = r[0]
        except pyodbc.ProgrammingError:
            pass
        if not cur.nextset():
            break
    cur.execute("SET STATISTICS XML OFF")
    return xml


def tom_tat(xml):
    pa = re.findall(r'<PartitionsAccessed PartitionCount="(\d+)"', xml)
    tp = re.findall(r'<RunTimePartitionSummary>.*?</RunTimePartitionSummary>', xml, re.S)
    ops = re.findall(r'PhysicalOp="([^"]+)"', xml)
    reads = sum(int(x) for x in re.findall(r'ActualLogicalReads="(\d+)"', xml))
    return {"phan_vung_duoc_doc": pa, "so_toan_tu": len(ops), "logical_reads_toan_tu": reads,
            "co_scan_nhat_ky": bool(re.search(r'Object="\[dbo\]\.\[NHAT_KY_CHECKIN\]"', xml))}


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", default="FitLifeHub_Full")
    ap.add_argument("--stage", required=True)
    ap.add_argument("--dir", default="plans")
    a = ap.parse_args()
    os.makedirs(a.dir, exist_ok=True)
    cur = connect(a.db).cursor()
    t = date.today()
    sau = date(t.year, t.month, 1)
    thg = sau - timedelta(days=1)
    thg = date(thg.year, thg.month, 1)
    ca = [("kb07_base_1thang", "EXEC dbo.sp_BaoCaoLapDay_base ?, ?, 'CN01'", (thg, sau)),
          ("kb07_base_12thang", "EXEC dbo.sp_BaoCaoLapDay_base ?, ?", (date(sau.year - 1, sau.month, 1), sau)),
          ("kb08_base_12thang", "EXEC dbo.sp_DoanhThuThang_base ?, ?", (date(sau.year - 1, sau.month, 1), sau))]
    if a.stage == "sau":
        ca += [("kb07_moi_1thang", "EXEC dbo.sp_BaoCaoLapDay ?, ?, 'CN01'", (thg, sau)),
               ("kb07_moi_12thang", "EXEC dbo.sp_BaoCaoLapDay ?, ?", (date(sau.year - 1, sau.month, 1), sau)),
               ("kb08_moi_12thang", "EXEC dbo.sp_DoanhThuThang ?, ?", (date(sau.year - 1, sau.month, 1), sau))]
    for ten, sql, args in ca:
        cur.execute("EXEC dbo.sp_BaoCaoLapDay_base ?, ?, 'CN01'", thg, sau) if False else None
        xml = lay_plan(cur, sql, args)
        if not xml:
            print(ten, "khong lay duoc plan")
            continue
        with open(os.path.join(a.dir, f"{a.stage}_{ten}.sqlplan"), "w", encoding="utf-8") as f:
            f.write(xml)
        print(a.stage, ten, tom_tat(xml))
