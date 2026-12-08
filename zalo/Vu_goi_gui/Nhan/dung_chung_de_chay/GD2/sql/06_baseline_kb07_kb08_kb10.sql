/* ============================================================================
   06_baseline_kb07_kb08_kb10.sql - bản "TRƯỚC" của KB07, KB08, KB10 (VĐ3 + VĐ5)
   Chạy trên CSDL đã có dữ liệu, CHƯA phân vùng, CHƯA có index/bảng tổng hợp.
   Quy ước đo (chốt ở đây để mọi giai đoạn dùng cùng một định nghĩa):
   - "Đang tập": lượt có KetQuaXacThuc IN ('Hợp lệ','Thủ công'). Lượt chưa check-out chỉ được tính tối đa 3 giờ
     (người quên check-out không được tính là còn trong phòng cả ngày).
   - Khung giờ = 1 giờ. SoCoMat = số lượt có mặt (giao với khung giờ) - cận trên của số người đồng thời, vì một lượt
     có thể vào/ra giữa khung. Tỷ lệ lấp đầy = SoCoMat / CHI_NHANH.SucChua.
   - Doanh thu ghi nhận theo NGÀY THANH TOÁN THÀNH CÔNG CUỐI CÙNG của hóa đơn "Đã thanh toán" (GĐ12); hóa đơn Hủy loại.
     Hóa đơn Hỗn hợp tách: phần sản phẩm = SUM(SoLuong*DonGiaBan), phần gói = TongThanhToan - phần sản phẩm
     (giảm giá hóa đơn tính vào phần gói).
   - Hoa hồng PT: buổi 'Đã hoàn thành', tiền đã chốt trong TienHoaHongPT, chi nhánh dạy = MaCNDay.
   ============================================================================ */
SET QUOTED_IDENTIFIER ON;
GO

/* KB07 - nguồn chung: thống kê lấp đầy từ bảng gốc theo từng khung giờ GIAO với khoảng vào-ra của lượt.
   Chỉ trả các khung giờ có giờ bắt đầu trong [@Tu, @Den). Quét lượt có ThoiGianVao từ (@Tu - 1 ngày) để không bỏ sót lượt
   bắt đầu hôm trước nhưng kéo sang ngày @Tu. Mỗi lượt được khai triển tối đa 25 khung giờ (một lượt dài dưới 24 giờ giao với tối đa 25 khung giờ theo đồng hồ; lượt dài hơn bị cắt). */
CREATE OR ALTER FUNCTION dbo.fn_LapDayTuNhatKy (@Tu DATETIME2(0), @Den DATETIME2(0), @MaCN VARCHAR(20), @Now DATETIME2(0))
RETURNS TABLE
AS
RETURN
(
    SELECT l.MaCN,
           CAST(s.SlotStart AS DATE)        AS Ngay,
           DATEPART(HOUR, s.SlotStart)      AS Gio,
           SUM(CASE WHEN o.k = 0 THEN 1 ELSE 0 END) AS SoLuotCheckin,
           COUNT(*)                         AS SoCoMat
    FROM (SELECT n.MaCN, DATEADD(HOUR, DATEDIFF(HOUR, 0, n.ThoiGianVao), 0) AS Gio0,
                 CASE WHEN n.ThoiGianRa IS NOT NULL THEN n.ThoiGianRa
                      WHEN DATEADD(HOUR, 3, n.ThoiGianVao) < @Now THEN DATEADD(HOUR, 3, n.ThoiGianVao)
                      ELSE @Now END AS Ra
          FROM dbo.NHAT_KY_CHECKIN n
          WHERE n.ThoiGianVao >= DATEADD(DAY, -1, @Tu) AND n.ThoiGianVao < @Den
            AND n.KetQuaXacThuc IN (N'Hợp lệ', N'Thủ công')
            AND (@MaCN IS NULL OR n.MaCN = @MaCN)) l
    -- mỗi lượt chỉ khai triển đúng số khung giờ nó chiếm (tối đa 25), không nhân với toàn bộ hằng số
    CROSS APPLY (SELECT TOP (CASE WHEN DATEDIFF(HOUR, l.Gio0, l.Ra) + 1 > 25 THEN 25 ELSE DATEDIFF(HOUR, l.Gio0, l.Ra) + 1 END) v.x AS k
                 FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),(12),(13),(14),(15),(16),(17),(18),(19),(20),(21),(22),(23),(24)) v(x)
                 ORDER BY v.x) o
    CROSS APPLY (SELECT CAST(DATEADD(HOUR, o.k, l.Gio0) AS DATETIME2(0)) AS SlotStart) s
    WHERE s.SlotStart < l.Ra AND s.SlotStart >= @Tu AND s.SlotStart < @Den
    GROUP BY l.MaCN, CAST(s.SlotStart AS DATE), DATEPART(HOUR, s.SlotStart)
);
GO

/* KB07 - báo cáo lấp đầy, bản TRƯỚC: tính thẳng từ NHAT_KY_CHECKIN mỗi lần xem */
CREATE OR ALTER PROCEDURE dbo.sp_BaoCaoLapDay_base
    @Tu   DATE,                 -- gồm
    @Den  DATE,                 -- không gồm
    @MaCN VARCHAR(20) = NULL,
    @Now  DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @Now = ISNULL(@Now, SYSDATETIME());
    SELECT f.MaCN, f.Ngay,
           RIGHT('0' + CAST(f.Gio AS VARCHAR(2)), 2) + ':00-' + RIGHT('0' + CAST(f.Gio + 1 AS VARCHAR(2)), 2) + ':00' AS KhungGio,
           f.SoLuotCheckin, f.SoCoMat AS SoLuotDangTapToiDa,
           CAST(100.0 * f.SoCoMat / c.SucChua AS DECIMAL(6,1)) AS TyLeLapDay
    FROM dbo.fn_LapDayTuNhatKy(@Tu, @Den, @MaCN, @Now) f
    JOIN dbo.CHI_NHANH c ON c.MaCN = f.MaCN
    ORDER BY f.MaCN, f.Ngay, f.Gio;
END;
GO

/* KB08 - nguồn chung: doanh thu theo ngày từ HOA_DON + THANH_TOAN + CHI_TIET_BAN_SP, bản TRƯỚC (quét hết hóa đơn) */
CREATE OR ALTER FUNCTION dbo.fn_DoanhThuNgayTuHoaDon (@Tu DATE, @Den DATE, @MaCN VARCHAR(20))
RETURNS TABLE
AS
RETURN
(
    SELECT x.MaCNLap AS MaCN, x.Ngay, v.Loai AS LoaiDoanhThu, COUNT(*) AS SoHoaDon, SUM(v.SoTien) AS DoanhThu
    FROM (SELECT hd.MaCNLap, hd.TongThanhToan,
                 CAST((SELECT MAX(tt.ThoiGianTT) FROM dbo.THANH_TOAN tt
                       WHERE tt.MaHD = hd.MaHD AND tt.LoaiGiaoDich = N'Thanh toán' AND tt.TrangThaiTT = N'Thành công') AS DATE) AS Ngay,
                 ISNULL((SELECT SUM(sp.SoLuong * sp.DonGiaBan) FROM dbo.CHI_TIET_BAN_SP sp WHERE sp.MaHD = hd.MaHD), 0) AS PhanSP
          FROM dbo.HOA_DON hd
          WHERE hd.TrangThaiHD = N'Đã thanh toán'
            AND (@MaCN IS NULL OR hd.MaCNLap = @MaCN)) x
    CROSS APPLY (VALUES (N'Gói', x.TongThanhToan - x.PhanSP), (N'Sản phẩm', x.PhanSP)) v(Loai, SoTien)
    WHERE x.Ngay >= @Tu AND x.Ngay < @Den AND v.SoTien > 0
    GROUP BY x.MaCNLap, x.Ngay, v.Loai
);
GO

/* KB08 - doanh thu theo tháng, bản TRƯỚC */
CREATE OR ALTER PROCEDURE dbo.sp_DoanhThuThang_base
    @Tu   DATE,
    @Den  DATE,
    @MaCN VARCHAR(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT YEAR(Ngay) AS Nam, MONTH(Ngay) AS Thang, MaCN, LoaiDoanhThu,
           SUM(SoHoaDon) AS SoHoaDon, SUM(DoanhThu) AS DoanhThu
    FROM dbo.fn_DoanhThuNgayTuHoaDon(@Tu, @Den, @MaCN)
    GROUP BY YEAR(Ngay), MONTH(Ngay), MaCN, LoaiDoanhThu
    ORDER BY Nam, Thang, MaCN, LoaiDoanhThu;
END;
GO

/* KB10 - đối soát hoa hồng, bản TRƯỚC: gán buổi dạy cho chi nhánh HIỆN TẠI của PT (cách "lưu chi nhánh trên PT").
   Sai với PT đã điều chuyển: tiền hoa hồng bị tính vào chi nhánh đang làm bây giờ thay vì chi nhánh đã dạy buổi đó. */
CREATE OR ALTER PROCEDURE dbo.sp_DoiSoatHoaHong_base
    @Thang DATE                 -- ngày đầu tháng
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Den DATE = DATEADD(MONTH, 1, @Thang);
    SELECT cur.MaCN, l.MaPT, COUNT(*) AS SoBuoi, SUM(l.TienHoaHongPT) AS TongHoaHong
    FROM dbo.LICH_HEN_PT l
    JOIN dbo.LICH_SU_CONG_TAC cur ON cur.MaNV = l.MaPT AND cur.DenNgay IS NULL
    WHERE l.TrangThaiLich = N'Đã hoàn thành' AND l.NgayTap >= @Thang AND l.NgayTap < @Den
    GROUP BY cur.MaCN, l.MaPT
    ORDER BY cur.MaCN, l.MaPT;
END;
GO

/* KB10 - chứng minh sai lệch: số buổi và số tiền bị gán nhầm chi nhánh khi dùng chi nhánh hiện tại */
CREATE OR ALTER PROCEDURE dbo.sp_SoSanhHoaHongSaiChiNhanh
    @Thang DATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Den DATE = DATEADD(MONTH, 1, @Thang);
    SELECT COUNT(*) AS TongBuoi,
           SUM(CASE WHEN cur.MaCN <> l.MaCNDay THEN 1 ELSE 0 END) AS BuoiGanNhamChiNhanh,
           SUM(l.TienHoaHongPT) AS TongTien,
           SUM(CASE WHEN cur.MaCN <> l.MaCNDay THEN l.TienHoaHongPT ELSE 0 END) AS TienGanNham
    FROM dbo.LICH_HEN_PT l
    JOIN dbo.LICH_SU_CONG_TAC cur ON cur.MaNV = l.MaPT AND cur.DenNgay IS NULL
    WHERE l.TrangThaiLich = N'Đã hoàn thành' AND l.NgayTap >= @Thang AND l.NgayTap < @Den;
END;
GO

/* KB10 (CN33) - chi nhánh công tác của một PT/nhân viên tại một ngày. PK của LICH_SU_CONG_TAC đã là (MaNV, TuNgay). */
CREATE OR ALTER PROCEDURE dbo.sp_ChiNhanhCongTac
    @MaNV VARCHAR(20),
    @Ngay DATE
AS
BEGIN
    SET NOCOUNT ON;
    SELECT MaNV, MaCN, VaiTroTaiCN, TuNgay, DenNgay
    FROM dbo.LICH_SU_CONG_TAC
    WHERE MaNV = @MaNV AND TuNgay <= @Ngay AND (DenNgay IS NULL OR DenNgay >= @Ngay);
END;
GO

/* KB04 - biến thể đối chứng: giống sp_TimHoiVien_base nhưng cũng giới hạn TOP (50), để so sánh KB04 với bản sau
   ở CÙNG khối lượng trả về (bản sau có TOP 50). Chỉ dùng để đo. */
CREATE OR ALTER PROCEDURE dbo.sp_TimHoiVien_base50
    @Kieu   VARCHAR(20),
    @GiaTri NVARCHAR(120)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP (50) hv.MaHV, hv.HoTen, hv.SDT, hv.CCCD, hv.TrangThaiThe, hv.MaHangHienTai,
           g.MaGoi, g.NgayKetThuc
    FROM dbo.HOI_VIEN hv
    OUTER APPLY (SELECT TOP 1 dk.MaGoi, dk.NgayKetThuc
                 FROM dbo.DANG_KY_GOI dk
                 WHERE dk.MaHV = hv.MaHV AND dk.TrangThaiGoi = N'Hiệu lực'
                 ORDER BY dk.NgayKetThuc DESC) g
    WHERE (@Kieu = 'SDT'         AND hv.SDT   = CAST(@GiaTri AS VARCHAR(20)))
       OR (@Kieu = 'CCCD'        AND hv.CCCD  = CAST(@GiaTri AS VARCHAR(12)))
       OR (@Kieu = 'TEN_BAT_DAU' AND hv.HoTen LIKE @GiaTri + N'%')
       OR (@Kieu = 'TEN_CHUA'    AND hv.HoTen LIKE N'%' + @GiaTri + N'%');
END;
GO
