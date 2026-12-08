SET NOCOUNT ON;
PRINT '== 1. Quy mô';
SELECT 'HOI_VIEN' Bang, COUNT(*) SoDong FROM HOI_VIEN UNION ALL
SELECT 'DANG_KY_GOI', COUNT(*) FROM DANG_KY_GOI UNION ALL
SELECT 'HOA_DON', COUNT(*) FROM HOA_DON UNION ALL
SELECT 'CHI_TIET_BAN_SP', COUNT(*) FROM CHI_TIET_BAN_SP UNION ALL
SELECT 'LICH_HEN_PT', COUNT(*) FROM LICH_HEN_PT UNION ALL
SELECT 'NHAT_KY_CHECKIN', COUNT(*) FROM NHAT_KY_CHECKIN;

PRINT '== 2. Ty le check-in 17h-20h (tren tong)';
SELECT CAST(100.0*SUM(CASE WHEN DATEPART(HOUR,ThoiGianVao) BETWEEN 17 AND 19 THEN 1 ELSE 0 END)/COUNT(*) AS DECIMAL(5,2)) PhanTram1720
FROM NHAT_KY_CHECKIN;

PRINT '== 3. Luot dang mo (ThoiGianRa NULL) theo ngay & ket qua';
SELECT CAST(ThoiGianVao AS DATE) Ngay, KetQuaXacThuc, COUNT(*) SoLuot
FROM NHAT_KY_CHECKIN WHERE ThoiGianRa IS NULL
GROUP BY CAST(ThoiGianVao AS DATE), KetQuaXacThuc
HAVING COUNT(*) > 500 ORDER BY Ngay;
SELECT COUNT(*) SoLuotRaNullTuChoi FROM NHAT_KY_CHECKIN WHERE ThoiGianRa IS NULL AND KetQuaXacThuc = N'Từ chối';

PRINT '== 4. TenDV khop LoaiDichVu';
SELECT g.LoaiDichVu, COUNT(*) SoGoi, MAX(CASE WHEN d.MaDV IS NULL THEN 1 ELSE 0 END) KhongKhopTenDV
FROM GOI_DICH_VU g LEFT JOIN DICH_VU_TIEN_ICH d ON d.TenDV = g.LoaiDichVu GROUP BY g.LoaiDichVu;

PRINT '== 5. Phan bo check-in theo thang (10 thang cuoi)';
SELECT TOP 10 FORMAT(ThoiGianVao,'yyyy-MM') Thang, COUNT(*) SoLuot
FROM NHAT_KY_CHECKIN GROUP BY FORMAT(ThoiGianVao,'yyyy-MM') ORDER BY Thang DESC;
SELECT MIN(c) ThangItNhat, MAX(c) ThangNhieuNhat FROM (SELECT COUNT(*) c FROM NHAT_KY_CHECKIN GROUP BY FORMAT(ThoiGianVao,'yyyy-MM')) x;

PRINT '== 6. Check-in sau gio dong cua / truoc gio mo cua (luot hop le)';
SELECT SUM(CASE WHEN CAST(n.ThoiGianRa AS TIME) > c.GioDongCua THEN 1 ELSE 0 END) RaSauGioDong,
       SUM(CASE WHEN CAST(n.ThoiGianVao AS TIME) < c.GioMoCua THEN 1 ELSE 0 END) VaoTruocGioMo
FROM NHAT_KY_CHECKIN n JOIN CHI_NHANH c ON c.MaCN = n.MaCN
WHERE n.KetQuaXacThuc IN (N'Hợp lệ', N'Thủ công');

PRINT '== 7. Mot hoi vien co 2 luot hop le chong thoi gian';
SELECT COUNT(*) SoCapChong FROM (
  SELECT MaHV, ThoiGianVao, ThoiGianRa,
         LAG(ThoiGianRa) OVER (PARTITION BY MaHV ORDER BY ThoiGianVao) RaTruoc
  FROM NHAT_KY_CHECKIN WHERE KetQuaXacThuc IN (N'Hợp lệ', N'Thủ công')) x
WHERE RaTruoc > ThoiGianVao;

PRINT '== 8. Khu Spa o chi nhanh khong co Spa';
SELECT COUNT(*) SoLuot FROM NHAT_KY_CHECKIN n
WHERE n.KhuVucSuDung = N'Khu Spa & Xông hơi'
  AND NOT EXISTS (SELECT 1 FROM CN_DICH_VU x WHERE x.MaCN = n.MaCN AND x.MaDV = 'DV04');

PRINT '== 9. Hoi vien bi khoa van check-in hop le';
SELECT COUNT(*) FROM NHAT_KY_CHECKIN n JOIN HOI_VIEN h ON h.MaHV = n.MaHV
WHERE h.TrangThaiThe = N'Bị khóa' AND n.KetQuaXacThuc = N'Hợp lệ';

PRINT '== 10. Lich PT trung (PT, ngay, gio) con hieu luc';
SELECT COUNT(*) SoNhomTrung, SUM(c) SoLich FROM (
  SELECT MaPT, NgayTap, GioBatDau, COUNT(*) c FROM LICH_HEN_PT
  WHERE TrangThaiLich <> N'Hủy' GROUP BY MaPT, NgayTap, GioBatDau HAVING COUNT(*) > 1) x;

PRINT '== 11. MaCNDay khong khop chi nhanh cong tac cua PT ngay tap';
SELECT COUNT(*) SoLichSaiCN FROM LICH_HEN_PT l
WHERE NOT EXISTS (SELECT 1 FROM LICH_SU_CONG_TAC s WHERE s.MaNV = l.MaPT AND s.MaCN = l.MaCNDay
                  AND l.NgayTap >= s.TuNgay AND (s.DenNgay IS NULL OR l.NgayTap <= s.DenNgay));

PRINT '== 12. SoBuoiPTConLai = TongBuoi - so buoi da dung (khong tinh Huy)?';
SELECT COUNT(*) TongGoiPT,
       SUM(CASE WHEN d.SoBuoiPTConLai = g.TongBuoiPT - ISNULL(u.DaDung,0) THEN 1 ELSE 0 END) SoGoiKhop,
       SUM(CASE WHEN ISNULL(u.DaDung,0) > g.TongBuoiPT THEN 1 ELSE 0 END) DungQuaSoBuoi
FROM DANG_KY_GOI d JOIN GOI_DICH_VU g ON g.MaGoi = d.MaGoi
OUTER APPLY (SELECT COUNT(*) DaDung FROM LICH_HEN_PT l WHERE l.MaDK = d.MaDK AND l.TrangThaiLich <> N'Hủy') u
WHERE g.TongBuoiPT IS NOT NULL AND d.TrangThaiGoi <> N'Hủy';

PRINT '== 13. Diem/hang hoi vien khop lich su va hoa don?';
SELECT COUNT(*) TongHV,
  SUM(CASE WHEN h.DiemHienTai = ISNULL(p.TongDiem,0) THEN 1 ELSE 0 END) DiemKhopLichSu,
  SUM(CASE WHEN h.ChiTieuKy = ISNULL(t.ChiTieu,0) THEN 1 ELSE 0 END) ChiTieuKhopHoaDon
FROM HOI_VIEN h
OUTER APPLY (SELECT SUM(SoDiemThayDoi) TongDiem FROM LICH_SU_DIEM d WHERE d.MaHV = h.MaHV) p
OUTER APPLY (SELECT SUM(TongThanhToan) ChiTieu FROM HOA_DON x WHERE x.MaHV = h.MaHV AND x.TrangThaiHD = N'Đã thanh toán') t;

PRINT '== 14. SoDuSauGD la so du luy ke dung?';
SELECT COUNT(*) TongGD, SUM(CASE WHEN SoDuSauGD = LuyKe THEN 1 ELSE 0 END) KhopLuyKe FROM (
  SELECT SoDuSauGD, SUM(SoDiemThayDoi) OVER (PARTITION BY MaHV ORDER BY MaGDDiem) LuyKe FROM LICH_SU_DIEM) x;

PRINT '== 15. Tong hoa don = tong chi tiet?';
SELECT COUNT(*) HoaDonLech FROM HOA_DON hd
OUTER APPLY (SELECT SUM(DonGiaBan - GiamGiaRieng) G FROM DANG_KY_GOI d WHERE d.MaHD = hd.MaHD) g
OUTER APPLY (SELECT SUM(SoLuong * DonGiaBan) S FROM CHI_TIET_BAN_SP c WHERE c.MaHD = hd.MaHD) s
WHERE hd.TongTruocGiam <> ISNULL(g.G,0) + ISNULL(s.S,0) OR hd.TongThanhToan <> hd.TongTruocGiam - hd.GiamGia;

PRINT '== 16. Hoa don co hon 1 hoa don cho, trang thai';
SELECT TrangThaiHD, LoaiHoaDon, COUNT(*) FROM HOA_DON GROUP BY TrangThaiHD, LoaiHoaDon ORDER BY 1,2;
