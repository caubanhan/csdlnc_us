"""Vẽ ảnh so sánh TRƯỚC | SAU cho từng kịch bản từ output của chup_plan_va_io.py:
  - kết quả SET STATISTICS IO (gộp theo bảng) và thời gian;
  - execution plan thực tế (STATISTICS XML) dạng cây toán tử: Seek/Lookup tô xanh, Scan tô đỏ,
    kèm số dòng thực tế, logical reads của từng toán tử và số phân vùng được đọc.
Chạy:  python ve_plan_va_io.py --dir ket_qua_plan --out report/ket_qua_plan"""
import argparse, glob, json, os, re
import xml.etree.ElementTree as ET

from PIL import Image, ImageDraw, ImageFont

NS = {"p": "http://schemas.microsoft.com/sqlserver/2004/07/showplan"}
FONT = "/usr/share/fonts/google-noto-vf/NotoSansMono[wght].ttf"     # đủ dấu tiếng Việt
CW = 104                     # ký tự mỗi dòng trong một cột
MAX_DONG_PLAN = 44
XANH, DO, XAM, DEN, CAM = (22, 120, 60), (190, 40, 40), (110, 110, 110), (25, 25, 25), (170, 95, 0)


def tag(e):
    return e.tag.split("}")[1]


def relop_con(e):
    """RelOp con trực tiếp (bỏ qua các phần tử trung gian)."""
    out = []
    for c in e:
        if tag(c) == "RelOp":
            out.append(c)
        else:
            out += relop_con(c)
    return out


def thong_tin_op(r):
    op = r.get("PhysicalOp")
    obj = None
    for o in r.iter("{%s}Object" % NS["p"]):
        t, i = o.get("Table"), o.get("Index")
        if t:
            obj = t.strip("[]") + (("." + i.strip("[]")) if i else "")
        break
    # chỉ lấy Object của chính toán tử, không của con
    for c in r:
        if tag(c) not in ("OutputList", "RunTimeInformation", "MemoryFractions", "Warnings", "RunTimePartitionSummary", "MemoryGrant"):
            own = [o for o in c.findall("p:Object", NS)]
            if own:
                t, i = own[0].get("Table"), own[0].get("Index")
                obj = (t or "").strip("[]") + (("." + i.strip("[]")) if i else "")
            else:
                obj = obj if op in ("Index Seek", "Index Scan", "Clustered Index Seek", "Clustered Index Scan", "Table Scan",
                                    "Key Lookup", "RID Lookup", "Clustered Index Update", "Clustered Index Insert",
                                    "Index Insert", "Clustered Index Delete") else None
            break
    rows = reads = 0
    co_rt = False
    for t in r.findall("p:RunTimeInformation/p:RunTimeCountersPerThread", NS):
        co_rt = True
        rows += int(t.get("ActualRows", 0))
        reads += int(t.get("ActualLogicalReads", 0) or 0)
    pv = r.find("p:RunTimePartitionSummary/p:PartitionsAccessed", NS)
    return op, obj, (rows if co_rt else None), reads, (pv.get("PartitionCount") if pv is not None else None)


def cay(r, muc, out):
    op, obj, rows, reads, pv = thong_tin_op(r)
    s = "  " * muc + ("└ " if muc else "") + op
    if obj:
        s += f"  [{obj}]"
    chi = []
    if rows is not None:
        chi.append(f"rows={rows:,}")
    if reads:
        chi.append(f"reads={reads:,}")
    if pv:
        chi.append(f"phân vùng={pv}")
    if chi:
        s += "  (" + ", ".join(chi) + ")"
    mau = DO if "Scan" in op and "Constant" not in op else XANH if ("Seek" in op or "Lookup" in op) else DEN
    out.append((s, mau, reads))
    for c in relop_con(r):
        cay(c, muc + 1, out)


def doc_plan(files):
    """Danh sách (câu lệnh, các dòng cây, tổng reads) cho những câu có truy cập bảng."""
    cau = []
    for f in files:
        root = ET.parse(f).getroot()
        for st in root.iter("{%s}StmtSimple" % NS["p"]):
            qp = st.find("p:QueryPlan", NS)
            if qp is None:
                continue
            top = qp.find("p:RelOp", NS)
            if top is None:
                continue
            dong = []
            cay(top, 0, dong)
            if not any(m in (XANH, DO) for _, m, _ in dong):
                continue
            txt = re.sub(r"\s+", " ", st.get("StatementText", "")).strip()
            cau.append((txt, dong, sum(x for _, _, x in dong)))
    return cau


def gop_io(msgs):
    bang, cpu, el = {}, 0, 0
    for m in msgs:
        for t, sc, lr in re.findall(r"Table '([^']+)'\. Scan count (\d+), logical reads (\d+)", m):
            b = bang.setdefault(t, [0, 0])
            b[0] += int(sc); b[1] += int(lr)
        for c, e in re.findall(r"CPU time = (\d+) ms,\s+elapsed time = (\d+) ms", m):
            cpu += int(c); el += int(e)
    return bang, cpu, el


def cat(s, w=CW):
    out = []
    while len(s) > w:
        out.append(s[:w]); s = "    " + s[w:]
    out.append(s)
    return out


def cot(tieu_de, mau_td, kq, plans):
    L = [(tieu_de, mau_td, True)]
    lenh = kq["lenh"]
    for v in kq["tham_so"]:
        lenh = lenh.replace("?", f"'{v}'", 1)
    for s in cat(lenh):
        L.append((s, XAM, False))
    L.append(("", DEN, False))
    bang, cpu, el = gop_io(kq["thong_bao"])
    tong = sum(v[1] for v in bang.values())
    L.append(("SET STATISTICS IO (gộp theo bảng)", DEN, True))
    L.append((f"{'Bảng':<34}{'Scan count':>12}{'Logical reads':>16}", XAM, False))
    for t, (sc, lr) in sorted(bang.items(), key=lambda x: -x[1][1])[:12]:
        L.append((f"{t[:33]:<34}{sc:>12,}{lr:>16,}", DEN, False))
    if len(bang) > 12:
        L.append((f"… và {len(bang) - 12} bảng khác", XAM, False))
    L.append((f"{'TỔNG':<34}{'':>12}{tong:>16,}", DEN, True))
    L.append((f"SET STATISTICS TIME: CPU {cpu} ms, elapsed {el} ms  |  đo phía client: {kq['ms_client']:.2f} ms", CAM, False))
    L.append(("", DEN, False))
    L.append(("Execution plan thực tế (xanh = Seek/Lookup, đỏ = Scan)", DEN, True))
    cau = sorted(doc_plan(plans), key=lambda x: -x[2])
    n = 0
    an = 0
    for txt, dong, reads in cau:
        if n >= MAX_DONG_PLAN:
            an += 1
            continue
        for s in cat("» " + txt[:150] + ("…" if len(txt) > 150 else "")):
            L.append((s, XAM, False)); n += 1
        for s, m, _ in dong[:18]:
            for x in cat(s):
                L.append((x, m, False)); n += 1
        if len(dong) > 18:
            L.append((f"  … {len(dong) - 18} toán tử nữa", XAM, False)); n += 1
    if an:
        L.append((f"(còn {an} câu lệnh nhỏ khác trong thủ tục, không hiển thị)", XAM, False))
    return L, tong


def ve(kb, ten, trai, phai, out):
    f = ImageFont.truetype(FONT, 14); fb = ImageFont.truetype(FONT, 14); ft = ImageFont.truetype(FONT, 20)
    f.set_variation_by_name("Regular"); fb.set_variation_by_name("Bold"); ft.set_variation_by_name("Bold")
    lh = 19
    cw = int(f.getlength("M") * CW) + 30
    h = 70 + lh * max(len(trai), len(phai)) + 30
    img = Image.new("RGB", (cw * 2 + 30, h), "white")
    d = ImageDraw.Draw(img)
    d.text((15, 15), ten, font=ft, fill=DEN)
    for k, L in enumerate((trai, phai)):
        x0 = 15 + k * (cw + 10)
        d.rectangle([x0 - 6, 52, x0 + cw - 6, h - 12], outline=(200, 200, 200))
        y = 60
        for s, m, b in L:
            d.text((x0, y), s, font=fb if b else f, fill=m)
            y += lh
    img.save(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    ts = json.load(open(os.path.join(a.dir, "tham_so.json"), encoding="utf-8"))
    tr = json.load(open(os.path.join(a.dir, "truoc.json"), encoding="utf-8"))
    sa = json.load(open(os.path.join(a.dir, "sau.json"), encoding="utf-8"))
    tom = {}
    for kb in ts:
        pt = sorted(glob.glob(os.path.join(a.dir, f"truoc_{kb}_*.sqlplan")))
        ps = sorted(glob.glob(os.path.join(a.dir, f"sau_{kb}_*.sqlplan")))
        L1, r1 = cot("TRƯỚC – bản chưa tối ưu (không index phụ, không phân vùng)", DO, tr[kb], pt)
        L2, r2 = cot("SAU – index, thủ tục tối ưu, bảng tổng hợp, phân vùng", XANH, sa[kb], ps)
        ve(kb, f"{ts[kb]['ten']}   —   logical reads: {r1:,} → {r2:,}   |   client: {tr[kb]['ms_client']:.1f} → {sa[kb]['ms_client']:.1f} ms",
           L1, L2, os.path.join(a.out, f"{kb}_truoc_sau.png"))
        tom[kb] = {"ten": ts[kb]["ten"], "reads_truoc": r1, "reads_sau": r2,
                   "ms_truoc": tr[kb]["ms_client"], "ms_sau": sa[kb]["ms_client"]}
        print(kb, r1, "->", r2)
    json.dump(tom, open(os.path.join(a.out, "tom_tat.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
