"""Ba trang của Vũ Anh: check-in (hiển thị ms), tra cứu hội viên, thanh toán.
Chạy độc lập:  streamlit run pages_vuanh.py   (hoặc import render_* vào khung chung của Nhân)."""
import streamlit as st

from db import call_proc

TARGET_MS = 50


def render_checkin():
    st.header("Quét QR vào cổng (KB01) / Check-out (KB02)")
    qr = st.text_input("Mã thẻ QR")
    cn = st.text_input("Mã chi nhánh", value="CN01")
    col1, col2 = st.columns(2)
    if col1.button("Check-in") and qr:
        try:
            rows, ms = call_proc("sp_CheckIn", (qr, cn, None))  # MaThietBi NULL: FK tới THIET_BI_CUA, web không phải cổng thật
        except Exception as exc:  # hiển thị lỗi thân thiện, chi tiết nằm trong log máy chủ
            st.error(f"Không thực hiện được: {exc}")
            return
        r = rows[0] if rows else {}
        (st.success if r.get("KetQua") == "Hợp lệ" else st.warning)(
            f"{r.get('KetQua')} – {r.get('LyDo') or 'Cho vào'}")
        st.metric("Thời gian xử lý (gồm mạng)", f"{ms:.1f} ms",
                  delta=f"mục tiêu < {TARGET_MS} ms", delta_color="off")
    ma_hv = col2.text_input("Mã hội viên để check-out")
    if col2.button("Check-out") and ma_hv:
        rows, ms = call_proc("sp_CheckOut", (ma_hv,))
        st.info(f"{rows[0]['KetQua']} ({ms:.1f} ms)")


def render_tra_cuu():
    st.header("Tra cứu hội viên (KB04)")
    kieu = st.selectbox("Tìm theo", ["SDT", "CCCD", "TEN_BAT_DAU", "TEN_CHUA"],
                        format_func=lambda k: {"SDT": "Số điện thoại", "CCCD": "CCCD",
                                               "TEN_BAT_DAU": "Tên bắt đầu bằng",
                                               "TEN_CHUA": "Tên chứa (chậm hơn)"}[k])
    gia_tri = st.text_input("Giá trị")
    if st.button("Tìm") and gia_tri.strip():
        rows, ms = call_proc("sp_TimHoiVien", (kieu, gia_tri.strip()))
        st.caption(f"{len(rows)} kết quả trong {ms:.1f} ms")
        st.dataframe(rows)


def render_thanh_toan():
    st.header("Thanh toán hóa đơn (KB03)")
    ma_hd = st.text_input("Mã hóa đơn")
    pt = st.selectbox("Phương thức", ["Tiền mặt", "VNPay", "Thẻ"])  # khớp CK_THANHTOAN_PHUONGTHUC
    so_tien = st.number_input("Số tiền (0 = thanh toán phần còn lại)", min_value=0.0, step=10000.0)
    if st.button("Thanh toán") and ma_hd:
        rows, ms = call_proc("sp_ThanhToanHoaDon", (ma_hd, pt, so_tien or None))
        r = rows[0] if rows else {}
        (st.success if r.get("KetQua") in ("Đã thanh toán", "Thanh toán một phần") else st.error)(
            f"{r.get('KetQua')} – {r.get('GhiChu') or ''} ({ms:.1f} ms)")


if __name__ == "__main__":
    trang = st.sidebar.radio("Trang", ["Check-in/out", "Tra cứu hội viên", "Thanh toán"])
    {"Check-in/out": render_checkin, "Tra cứu hội viên": render_tra_cuu,
     "Thanh toán": render_thanh_toan}[trang]()
