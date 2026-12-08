/* ============================================================================
   FitLife Hub - Giai đoạn 2
   File: 02_procs_baseline_vd1_vd4.sql        (phần của Vũ Anh: VĐ1 + VĐ4, KB01-KB04)
   Mục đích: các thủ tục BẢN CHƯA TỐI ƯU, dùng để đo mốc "TRƯỚC".
   Điều kiện chạy: đã chạy 01_schema.sql và đã nạp dữ liệu (datagen).
                   CHƯA chạy 04_indexes_vd1_vd4.sql (nếu chạy rồi, hãy xóa index đó
                   trước khi đo "trước", nếu không số liệu sẽ không còn là mốc gốc).
   Ghi chú thiết kế:
     - Mỗi thủ tục có hậu tố _base để cùng tồn tại với bản tối ưu ở 05_procs_vd1_vd4.sql.
     - Tham số @ThoiDiem (mặc định NULL = giờ hệ thống) cho phép giả lập thời điểm
       khi đo/demo ngoài giờ mở cửa của chi nhánh.
     - Lưu ý lược đồ GĐ2: 01_schema.sql đã có UNIQUE trên HOI_VIEN(SDT), (CCCD), (MaTheTuQR)
       nên tra cứu theo ba cột này vốn đã có index. Phần chậm của "trước" nằm ở
       DANG_KY_GOI (không có index theo MaHV) và NHAT_KY_CHECKIN (khóa cụm theo
       ThoiGianVao, không có index theo MaHV).
   ============================================================================ */
-- USE FitLifeHub;   -- bỏ chú thích và sửa tên CSDL nếu cần
SET QUOTED_IDENTIFIER ON;
GO

/* ---------------------------------------------------------------------------
   KB01 - Quét QR: xác thực quyền vào cổng + ghi lượt check-in (bản chưa tối ưu)
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_CheckIn_base
    @MaTheTuQR VARCHAR(50),
    @MaCN      VARCHAR(20),
    @MaThietBi VARCHAR(30)  = NULL,
    @ThoiDiem  DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Now   DATETIME2(0) = ISNULL(@ThoiDiem, SYSDATETIME());
    DECLARE @Today DATE         = CAST(@Now AS DATE);
    DECLARE @Gio   TIME(0)      = CAST(@Now AS TIME(0));

    DECLARE @MaHV VARCHAR(20), @TrangThaiThe NVARCHAR(30);
    DECLARE @GioMo TIME(0), @GioDong TIME(0);
    DECLARE @MaDK VARCHAR(30) = NULL, @LoaiGoi NVARCHAR(30) = NULL;
    DECLARE @LyDo NVARCHAR(255) = NULL;
    DECLARE @KetQua NVARCHAR(30);
    DECLARE @MaCheckIn BIGINT = NULL;

    SELECT @MaHV = MaHV, @TrangThaiThe = TrangThaiThe
    FROM dbo.HOI_VIEN
    WHERE MaTheTuQR = @MaTheTuQR;

    IF @MaHV IS NULL
    BEGIN
        -- Không biết hội viên nên không ghi được vào NHAT_KY_CHECKIN (MaHV NOT NULL).
        SELECT N'Từ chối' AS KetQua, N'QR không hợp lệ' AS LyDo,
               CAST(NULL AS BIGINT) AS MaCheckIn, CAST(NULL AS VARCHAR(20)) AS MaHV;
        RETURN;
    END;

    SELECT @GioMo = GioMoCua, @GioDong = GioDongCua
    FROM dbo.CHI_NHANH WHERE MaCN = @MaCN;

    IF @TrangThaiThe <> N'Hoạt động'
        SET @LyDo = N'Thẻ không hoạt động';
    ELSE IF @Gio < @GioMo OR @Gio > @GioDong
        SET @LyDo = N'Ngoài giờ hoạt động';
    ELSE IF (SELECT COUNT(*) FROM dbo.NHAT_KY_CHECKIN
             WHERE MaHV = @MaHV AND ThoiGianRa IS NULL
               AND KetQuaXacThuc IN (N'Hợp lệ', N'Thủ công')) > 0
        SET @LyDo = N'Lượt trước chưa check-out';
    ELSE
    BEGIN
        -- Gói Gym/Yoga còn hiệu lực, chi nhánh có dịch vụ tương ứng
        SELECT TOP 1 @MaDK = dk.MaDK, @LoaiGoi = g.LoaiDichVu
        FROM dbo.DANG_KY_GOI dk
        JOIN dbo.GOI_DICH_VU g ON g.MaGoi = dk.MaGoi
        WHERE dk.MaHV = @MaHV
          AND dk.TrangThaiGoi = N'Hiệu lực'
          AND @Today BETWEEN dk.NgayBatDau AND dk.NgayKetThuc
          AND g.LoaiDichVu IN (N'Gym', N'Yoga')
          AND EXISTS (SELECT 1 FROM dbo.CN_DICH_VU cd
                      JOIN dbo.DICH_VU_TIEN_ICH dv ON dv.MaDV = cd.MaDV
                      WHERE cd.MaCN = @MaCN AND dv.TenDV = g.LoaiDichVu);

        -- PT 1-1: chỉ vào trong khung giờ của lịch đã đặt tại chi nhánh này
        IF @MaDK IS NULL
            SELECT TOP 1 @MaDK = dk.MaDK, @LoaiGoi = N'PT 1-1'
            FROM dbo.DANG_KY_GOI dk
            JOIN dbo.LICH_HEN_PT l ON l.MaDK = dk.MaDK
            WHERE dk.MaHV = @MaHV
              AND dk.TrangThaiGoi = N'Hiệu lực'
              AND l.TrangThaiLich = N'Đã đặt'
              AND l.NgayTap = @Today
              AND l.MaCNDay = @MaCN
              AND @Gio BETWEEN DATEADD(MINUTE, -15, l.GioBatDau) AND l.GioKetThuc;

        -- Vé Spa lẻ: còn lượt
        IF @MaDK IS NULL
            SELECT TOP 1 @MaDK = dk.MaDK, @LoaiGoi = N'Spa'
            FROM dbo.DANG_KY_GOI dk
            JOIN dbo.GOI_DICH_VU g ON g.MaGoi = dk.MaGoi
            WHERE dk.MaHV = @MaHV
              AND dk.TrangThaiGoi = N'Hiệu lực'
              AND @Today BETWEEN dk.NgayBatDau AND dk.NgayKetThuc
              AND g.LoaiDichVu = N'Spa'
              AND dk.SoLuotSpaConLai > 0;

        IF @MaDK IS NULL SET @LyDo = N'Không có gói hợp lệ';
    END;

    SET @KetQua = CASE WHEN @LyDo IS NULL THEN N'Hợp lệ' ELSE N'Từ chối' END;

    INSERT INTO dbo.NHAT_KY_CHECKIN
        (ThoiGianVao, PhuongThucGhiNhan, KetQuaXacThuc, LyDoTuChoiHoacXacNhan,
         MaHV, MaDK, MaCN, MaThietBi)
    VALUES
        (@Now, N'Tự động', @KetQua, @LyDo,
         @MaHV, CASE WHEN @LyDo IS NULL THEN @MaDK END, @MaCN, @MaThietBi);
    SET @MaCheckIn = SCOPE_IDENTITY();

    IF @LyDo IS NULL AND @LoaiGoi = N'Spa'
        UPDATE dbo.DANG_KY_GOI SET SoLuotSpaConLai = SoLuotSpaConLai - 1 WHERE MaDK = @MaDK;

    SELECT @KetQua AS KetQua, @LyDo AS LyDo, @MaCheckIn AS MaCheckIn, @MaHV AS MaHV;
END;
GO

/* ---------------------------------------------------------------------------
   KB02 - Check-out (bản chưa tối ưu): tìm lượt đang mở bằng cách quét NHAT_KY_CHECKIN
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_CheckOut_base
    @MaHV      VARCHAR(20),
    @ThoiDiem  DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now DATETIME2(0) = ISNULL(@ThoiDiem, SYSDATETIME());

    UPDATE TOP (1) nk
    SET ThoiGianRa = CASE WHEN @Now > nk.ThoiGianVao THEN @Now
                          ELSE DATEADD(SECOND, 1, nk.ThoiGianVao) END
    FROM dbo.NHAT_KY_CHECKIN nk
    WHERE nk.MaHV = @MaHV
      AND nk.ThoiGianRa IS NULL
      AND nk.KetQuaXacThuc IN (N'Hợp lệ', N'Thủ công');

    SELECT CASE WHEN @@ROWCOUNT = 1 THEN N'Đã check-out' ELSE N'Không có lượt đang mở' END AS KetQua;
END;
GO

/* ---------------------------------------------------------------------------
   KB02 - Tự đóng lượt quên check-out lúc đóng cửa (bản chưa tối ưu)
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_TuDongDongLuot_base
    @MaCN  VARCHAR(20),
    @Ngay  DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NgayDong DATE = ISNULL(@Ngay, CAST(SYSDATETIME() AS DATE));
    DECLARE @GioDong TIME(0) = (SELECT GioDongCua FROM dbo.CHI_NHANH WHERE MaCN = @MaCN);
    DECLARE @Dong DATETIME2(0) =
        DATEADD(SECOND, DATEDIFF(SECOND, CAST('00:00:00' AS TIME(0)), @GioDong), CAST(@NgayDong AS DATETIME2(0)));

    UPDATE nk
    SET ThoiGianRa = CASE WHEN @Dong > nk.ThoiGianVao THEN @Dong
                          ELSE DATEADD(SECOND, 1, nk.ThoiGianVao) END
    FROM dbo.NHAT_KY_CHECKIN nk
    WHERE nk.MaCN = @MaCN
      AND nk.ThoiGianRa IS NULL
      AND nk.KetQuaXacThuc IN (N'Hợp lệ', N'Thủ công')
      AND nk.ThoiGianVao < DATEADD(DAY, 1, CAST(@NgayDong AS DATETIME2(0)));

    SELECT @@ROWCOUNT AS SoLuotDaDong;
END;
GO

/* ---------------------------------------------------------------------------
   KB03 - Thanh toán hóa đơn, cộng điểm, xét hạng (bản chưa tối ưu)
   Đây đúng là cách làm đề mô tả ở vấn đề 4: mỗi lần thanh toán lại cộng toàn bộ
   hóa đơn 12 tháng của hội viên để tính điểm và xét hạng.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_ThanhToan_base
    @MaHD         VARCHAR(30),
    @PhuongThucTT NVARCHAR(30),
    @SoTien       DECIMAL(18,2) = NULL,
    @ThoiDiem     DATETIME2(0)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @Now DATETIME2(0) = ISNULL(@ThoiDiem, SYSDATETIME());

    DECLARE @MaHV VARCHAR(20), @TrangThai NVARCHAR(30), @TongThanhToan DECIMAL(18,2);
    BEGIN TRAN;

    SELECT @MaHV = MaHV, @TrangThai = TrangThaiHD, @TongThanhToan = TongThanhToan
    FROM dbo.HOA_DON WITH (UPDLOCK, ROWLOCK)
    WHERE MaHD = @MaHD;

    IF @TrangThai IS NULL OR @TrangThai <> N'Chờ thanh toán'
    BEGIN
        ROLLBACK TRAN;
        SELECT N'Lỗi' AS KetQua, N'Hóa đơn không tồn tại hoặc không ở trạng thái chờ thanh toán' AS GhiChu;
        RETURN;
    END;

    DECLARE @DaTra DECIMAL(18,2) =
        (SELECT ISNULL(SUM(SoTienTT), 0) FROM dbo.THANH_TOAN
         WHERE MaHD = @MaHD AND LoaiGiaoDich = N'Thanh toán' AND TrangThaiTT = N'Thành công');
    IF @SoTien IS NULL SET @SoTien = @TongThanhToan - @DaTra;

    IF @SoTien <= 0 OR @DaTra + @SoTien > @TongThanhToan
    BEGIN
        ROLLBACK TRAN;
        SELECT N'Lỗi' AS KetQua, N'Số tiền thanh toán không hợp lệ' AS GhiChu;
        RETURN;
    END;

    INSERT INTO dbo.THANH_TOAN (MaHD, LanTT, ThoiGianTT, LoaiGiaoDich, PhuongThucTT, SoTienTT, TrangThaiTT)
    VALUES (@MaHD,
            (SELECT ISNULL(MAX(LanTT), 0) + 1 FROM dbo.THANH_TOAN WHERE MaHD = @MaHD),
            @Now, N'Thanh toán', @PhuongThucTT, @SoTien, N'Thành công');

    IF @DaTra + @SoTien < @TongThanhToan
    BEGIN
        COMMIT TRAN;
        SELECT N'Thanh toán một phần' AS KetQua, N'Còn thiếu tiền, chưa kích hoạt gói' AS GhiChu;
        RETURN;
    END;

    UPDATE dbo.HOA_DON SET TrangThaiHD = N'Đã thanh toán' WHERE MaHD = @MaHD;

    UPDATE dbo.DANG_KY_GOI
    SET TrangThaiGoi = CASE WHEN NgayBatDau <= CAST(@Now AS DATE) THEN N'Hiệu lực' ELSE N'Chờ hiệu lực' END
    WHERE MaHD = @MaHD AND TrangThaiGoi = N'Chờ thanh toán';

    IF @MaHV IS NOT NULL
    BEGIN
        -- Cách làm "chậm": cộng lại toàn bộ hóa đơn 12 tháng của hội viên
        DECLARE @Tong12 DECIMAL(18,2), @TruocGiam12 DECIMAL(18,2);
        SELECT @Tong12 = ISNULL(SUM(TongThanhToan), 0), @TruocGiam12 = ISNULL(SUM(TongTruocGiam), 0)
        FROM dbo.HOA_DON
        WHERE MaHV = @MaHV
          AND TrangThaiHD = N'Đã thanh toán'
          AND ThoiGianLap >= DATEADD(MONTH, -12, @Now);

        DECLARE @DiemCu INT, @DiemMoi INT = CAST(FLOOR(@TruocGiam12 / 100000) AS INT);
        SELECT @DiemCu = DiemHienTai FROM dbo.HOI_VIEN WITH (UPDLOCK, ROWLOCK) WHERE MaHV = @MaHV;

        DECLARE @HangMoi VARCHAR(20) =
            (SELECT TOP 1 MaHang FROM dbo.HANG_HOI_VIEN
             WHERE MucChiTieuToiThieu <= @Tong12 ORDER BY MucChiTieuToiThieu DESC);

        UPDATE dbo.HOI_VIEN
        SET DiemHienTai = @DiemMoi, ChiTieuKy = @Tong12,
            MaHangHienTai = ISNULL(@HangMoi, MaHangHienTai)
        WHERE MaHV = @MaHV;

        IF @DiemMoi <> @DiemCu
            INSERT INTO dbo.LICH_SU_DIEM (MaHV, MaGDDiem, ThoiGianGhiNhan, SoDiemThayDoi, SoDuSauGD, MaHD)
            VALUES (@MaHV,
                    (SELECT ISNULL(MAX(MaGDDiem), 0) + 1 FROM dbo.LICH_SU_DIEM WHERE MaHV = @MaHV),
                    @Now, @DiemMoi - @DiemCu, @DiemMoi, @MaHD);
    END;

    COMMIT TRAN;
    SELECT N'Đã thanh toán' AS KetQua, CAST(NULL AS NVARCHAR(255)) AS GhiChu;
END;
GO

/* ---------------------------------------------------------------------------
   KB04 - Tra cứu hội viên (bản chưa tối ưu: không giới hạn dòng trả về)
   @Kieu: 'SDT' | 'CCCD' | 'TEN_BAT_DAU' (LIKE 'abc%') | 'TEN_CHUA' (LIKE '%abc%')
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_TimHoiVien_base
    @Kieu   VARCHAR(20),
    @GiaTri NVARCHAR(120)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT hv.MaHV, hv.HoTen, hv.SDT, hv.CCCD, hv.TrangThaiThe, hv.MaHangHienTai,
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
