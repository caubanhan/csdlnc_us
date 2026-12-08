"""Dựng báo cáo GĐ2 đầy đủ (Markdown) từ các file kết quả đo, để số liệu trong báo cáo luôn khớp số đo thật.
    python xay_bao_cao_gd2.py            ->  Bao_cao_GD2_FitLife_Hub.md
Nguồn số liệu: ../sql/benchmarks/ket_qua_full.json, ket_qua_lich_pt_{truoc,sau}.json, ket_qua_dong_thoi*.json."""
import json, os
HERE = os.path.dirname(os.path.abspath(__file__))
BM = os.path.join(HERE, "..", "sql", "benchmarks")


def load(name):
    with open(os.path.join(BM, name), encoding="utf-8") as f:
        return json.load(f)


def n(x, d=0):
    return f"{x:,.{d}f}".replace(",", ".") if d == 0 else f"{x:,.{d}f}".replace(",", "X").replace(".", ",").replace("X", ".")


def ms(x):
    return n(x, 2) if x < 10 else n(x, 1) if x < 1000 else n(x, 0)


KB = [  # (nhãn, từ khóa trong tên phép đo, mô tả ngắn)
    ("KB01", "KB01 check-in", "Quét QR vào cổng, ghi lượt check-in"),
    ("KB02a", "KB02 check-out 1", "Check-out một hội viên"),
    ("KB02b", "KB02 tự đóng lượt", "Tự đóng lượt quên check-out lúc đóng cửa (một chi nhánh)"),
    ("KB03", "KB03 thanh toán", "Thanh toán hóa đơn, cộng điểm, xét hạng"),
    ("KB04a", "KB04 tra cứu theo SĐT", "Tra cứu hội viên theo SĐT"),
    ("KB04b", "KB04 tra cứu theo CCCD", "Tra cứu theo CCCD"),
    ("KB04c", "KB04 tên bắt đầu", "Tra cứu theo tên bắt đầu bằng"),
    ("KB04d", "KB04 tên chứa 'Bình' (cùng", "Tra cứu theo tên chứa (cùng giới hạn 50 dòng)"),
    ("KB05", "KB05", "Đặt lịch PT (kiểm tra, trừ buổi)"),
    ("KB06a", "KB06 lịch của 1 PT, 2 tháng", "Lịch của một PT, 2 tháng"),
    ("KB06b", "KB06 lịch của 1 PT, 1 tuần", "Lịch của một PT, 1 tuần"),
    ("KB07a", "KB07 lấp đầy 1 tháng", "Báo cáo lấp đầy, 1 tháng, 1 chi nhánh"),
    ("KB07b", "KB07 lấp đầy 3 tháng", "Báo cáo lấp đầy, 3 tháng, mọi chi nhánh"),
    ("KB07c", "KB07 lấp đầy 12 tháng", "Báo cáo lấp đầy, 12 tháng, mọi chi nhánh"),
    ("KB08a", "KB08 doanh thu 1 tháng", "Doanh thu 1 tháng, 1 chi nhánh"),
    ("KB08b", "KB08 doanh thu 12 tháng", "Doanh thu 12 tháng, toàn hệ thống"),
    ("KB09", "KB09", "Hoàn thành buổi PT, chốt hoa hồng"),
    ("KB10a", "KB10 đối soát", "Đối soát hoa hồng 1 tháng"),
    ("KB10b", "KB10 chi nhánh công tác", "Chi nhánh công tác của 1 PT tại 1 ngày"),
]


def tim(rows, stage, key):
    for r in rows:
        if r["stage"] == stage and key in r["phep_do"]:
            return r
    return None


def bang_so_do(rows):
    out = ["| KB | Phép đo | Trước: ms / reads | Chỉ phân vùng: ms / reads | Sau: ms / reads | Giảm (thời gian; reads) |", "|---|---|---|---|---|---|"]
    for lab, key, mo_ta in KB:
        t, p, s = (tim(rows, st, key) for st in ("truoc", "phan_vung", "sau"))
        if not (t and s):
            continue
        pv = f"{ms(p['trung_vi_ms'])} / {n(p['logical_reads'])}" if p else "–"
        gt = t["trung_vi_ms"] / s["trung_vi_ms"] if s["trung_vi_ms"] else 0
        gr = t["logical_reads"] / s["logical_reads"] if s["logical_reads"] else 0
        out.append(f"| {lab} | {mo_ta} | {ms(t['trung_vi_ms'])} / {n(t['logical_reads'])} | {pv} | {ms(s['trung_vi_ms'])} / {n(s['logical_reads'])} | "
                   f"{'x' + n(gt, 1) if gt >= 1.15 else ('≈ như nhau' if gt >= 0.67 else 'chậm hơn x' + n(1 / gt, 1))}; {'x' + n(gr, 1) if gr >= 1.15 else ('≈ như nhau' if gr >= 0.67 else 'nhiều hơn x' + n(1 / gr, 1))} |")
    return "\n".join(out)


def main():
    rows = load("ket_qua_full.json")
    lp_t, lp_s = load("ket_qua_lich_pt_truoc.json"), load("ket_qua_lich_pt_sau.json")
    bang = bang_so_do(rows)
    A_t, A_s, B_t, B_s = lp_t["A"], lp_s["A"], lp_t["B"], lp_s["B"]
    D = lp_s["D_hon_hop"]
    tpl = open(os.path.join(HERE, "mau_bao_cao_gd2.md"), encoding="utf-8").read()
    # thay các ô {{...}} bằng số thật
    rep = {
        "BANG_SO_DO": bang,
        "BANG_DU_LIEU": "",
        "A_TRUOC_THANH_CONG": str(A_t["ket_qua"].get("Thành công", 0)),
        "A_TRUOC_LICH": str(A_t["so_lich_cung_pt_cung_gio_trong_bang"]),
        "A_SAU_THANH_CONG": str(A_s["ket_qua"].get("Thành công", 0)),
        "A_SAU_LOI": str(A_s["ket_qua"].get("Lỗi", 0)),
        "A_SAU_LICH": str(A_s["so_lich_cung_pt_cung_gio_trong_bang"]),
        "B_TRUOC_LICH": str(B_t["so_lich_tao_ra_cho_goi_con_1_buoi"]),
        "B_SAU_LICH": str(B_s["so_lich_tao_ra_cho_goi_con_1_buoi"]),
        "C_HOAN": str(lp_s["C_hoan_thanh_trung"]["ket_qua"].get("Đã hoàn thành", 0)),
        "C_LOI": str(lp_s["C_hoan_thanh_trung"]["ket_qua"].get("Lỗi", 0)),
        "D_THANH_CONG": str(D["dem"].get("Thành công", 0)),
        "D_HUY": str(D["dem"].get("huy_Đã hủy", 0)),
        "D_TRUNG": str(sum(v for k, v in D["dem"].items() if "Trùng lịch" in k)),
        "D_HV_TRUNG": str(sum(v for k, v in D["dem"].items() if "Hội viên đã có" in k)),
        "D_HET_BUOI": str(sum(v for k, v in D["dem"].items() if "hết buổi" in k)),
        "D_LOI_SQL": str(D["loi_sql"]),
        "D_BAT_BIEN": ", ".join(f"{k} = {v}" for k, v in lp_s["D_bat_bien"].items()),
        "D_TONG": str(D["luong"] * D["vong_moi_luong"]),
        "E_VONG_DUNG_1": str(sum(1 for x in lp_s["E_hai_goi_cung_hoi_vien"]["thanh_cong_moi_vong"] if x == 1)),
        "E_VONG_TONG": str(lp_s["E_hai_goi_cung_hoi_vien"]["vong"]),
        "E_TRUNG_HV": str(lp_s["E_hai_goi_cung_hoi_vien"]["gio_hoi_vien_bi_dat_hon_1_lan"]),
        "F_DAT_OK": str(lp_s["F_dat_huy_cung_goi"]["dem"].get("dat_Thành công", 0)),
        "F_HUY_OK": str(lp_s["F_dat_huy_cung_goi"]["dem"].get("huy_Đã hủy", 0)),
        "F_LOI_SQL": str(lp_s["F_dat_huy_cung_goi"]["loi_sql"]),
        "F_LECH": str(lp_s["F_dat_huy_cung_goi"]["goi_lech_so_buoi_voi_lich"]),
    }
    for lab, key, _ in KB:                                   # ô {{KBxx_T}} / {{KBxx_S}}: số đo trước / sau
        for st, suf in (("truoc", "T"), ("sau", "S")):
            r = tim(rows, st, key)
            rep[f"{lab}_{suf}"] = f"{ms(r['trung_vi_ms'])} ms, {n(r['logical_reads'])} trang" if r else "(không đo)"
    dl = load("so_lieu_du_lieu.json")
    NL = chr(10)
    rep["BANG_DU_LIEU"] = "| Bảng | Số dòng |" + NL + "|---|---|" + NL + NL.join(f"| {b} | {n(c)} |" for b, c in dl)
    for k, v in rep.items():
        tpl = tpl.replace("{{" + k + "}}", v)
    left = [x for x in tpl.split("{{")[1:]]
    if left:
        raise SystemExit("Còn ô chưa thay: " + ", ".join(x.split("}}")[0] for x in left))
    with open(os.path.join(HERE, "Bao_cao_GD2_FitLife_Hub.md"), "w", encoding="utf-8") as f:
        f.write(tpl)
    print("Đã ghi Bao_cao_GD2_FitLife_Hub.md")


if __name__ == "__main__":
    main()
