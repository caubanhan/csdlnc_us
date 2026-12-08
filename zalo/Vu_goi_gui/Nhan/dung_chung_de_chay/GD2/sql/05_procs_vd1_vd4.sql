/* ============================================================================
   FitLife Hub - Giai đoạn 2
   File: 05_procs_vd1_vd4.sql            (phần của Vũ Anh: VĐ1 + VĐ4, KB01-KB04)
   Thủ tục BẢN ĐÃ TỐI ƯU, ứng dụng chỉ gọi các thủ tục trong file này.
   Chạy sau 04_indexes_vd1_vd4.sql. Quy ước đặt tên theo kế hoạch: sp_ cho procedure.

   Điểm khác với bản _base (xem report/):
     1. Kiểm tra lượt đang mở và gói hiệu lực dùng EXISTS/TOP 1 với vị từ trùng khớp
        index có điều kiện, nên chỉ đọc vài trang.
     2. sp_CheckIn khóa dòng HOI_VIEN (UPDLOCK) trong transaction ngắn để hai lần quét
        đồng thời cùng một thẻ không tạo hai lượt đang mở (RB15).
     3. Thanh toán cộng dồn điểm/chi tiêu O(1) vào HOI_VIEN (RB38), không quét 12 tháng.
   Tham số @ThoiDiem (mặc định NULL = giờ hệ thống) để đo/demo ngoài giờ mở cửa.
   ============================================================================ */
-- USE FitLifeHub;
SET QUOTED_IDENTIFIER ON;
GO

/* ---------------------------------------------------------------------------
   KB01 - sp_CheckIn: xác thực quyền vào cổng + ghi lượt check-in
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_CheckIn
    @MaTheTuQR VARCHAR(50),
    @MaCN      VARCHAR(20),
    @MaThietBi VARCHAR(30)  = NULL,
    @ThoiDiem  DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Now   DATETIME2(0) = ISNULL(@ThoiDiem, SYSDATETIME());
    DECLARE @Today DATE         = CAST(@Now AS DATE);
    DECLARE @Gio   TIME(0)      = CAST(@Now AS TIME(0));

    DECLARE @MaHV VARCHAR(20), @TrangThaiThe NVARCHAR(30);
    DECLARE @GioMo TIME(0), @GioDong TIME(0);
    DECLARE @MaDK VARCHAR(30) = NULL, @LoaiGoi NVARCHAR(30) = NULL;
    DECLARE @LyDo NVARCHAR(255) = NULL, @KetQua NVARCHAR(30);
    DECLARE @MaCheckIn BIGINT = NULL;

    BEGIN TRAN;

    -- Seek theo UNIQUE(MaTheTuQR); UPDLOCK để các lần quét đồng thời của cùng một hội viên xếp hàng.
    SELECT @MaHV = MaHV, @TrangThaiThe = TrangThaiThe
    FROM dbo.HOI_VIEN WITH (UPDLOCK, ROWLOCK)
    WHERE MaTheTuQR = @MaTheTuQR;

    IF @MaHV IS NULL
    BEGIN
        ROLLBACK TRAN;
        SELECT N'Từ chối' AS KetQua, N'QR không hợp lệ' AS LyDo,
               CAST(NULL AS BIGINT) AS MaCheckIn, CAST(NULL AS VARCHAR(20)) AS MaHV;
        RETURN;
    END;

    SELECT @GioMo = GioMoCua, @GioDong = GioDongCua FROM dbo.CHI_NHANH WHERE MaCN = @MaCN;

    IF @TrangThaiThe <> N'Hoạt động'
        SET @LyDo = N'Thẻ không hoạt động';
    ELSE IF @Gio < @GioMo OR @Gio > @GioDong
        SET @LyDo = N'Ngoài giờ hoạt động';
    ELSE IF @MaThietBi IS NOT NULL
         AND NOT EXISTS (SELECT 1 FROM dbo.THIET_BI_CUA
                         WHERE MaThietBi = @MaThietBi AND MaCN = @MaCN AND TrangThaiThietBi = N'Hoạt động')
        SET @LyDo = N'Thiết bị không hợp lệ hoặc không hoạt động tại chi nhánh';
    ELSE IF EXISTS (SELECT 1 FROM dbo.NHAT_KY_CHECKIN
                    WHERE MaHV = @MaHV AND ThoiGianRa IS NULL
                      AND KetQuaXacThuc <> N'Từ chối' AND KetQuaXacThuc <> N'Vô hiệu')
        SET @LyDo = N'Lượt trước chưa check-out';
    ELSE
    BEGIN
        -- Gói Gym/Yoga còn hiệu lực
        SELECT TOP 1 @MaDK = dk.MaDK, @LoaiGoi = g.LoaiDichVu
        FROM dbo.DANG_KY_GOI dk
        JOIN dbo.GOI_DICH_VU g ON g.MaGoi = dk.MaGoi
        WHERE dk.MaHV = @MaHV
          AND dk.TrangThaiGoi = N'Hiệu lực'
          AND dk.NgayKetThuc >= @Today
          AND dk.NgayBatDau <= @Today
          AND g.LoaiDichVu IN (N'Gym', N'Yoga')
          AND EXISTS (SELECT 1 FROM dbo.CN_DICH_VU cd
                      JOIN dbo.DICH_VU_TIEN_ICH dv ON dv.MaDV = cd.MaDV
                      WHERE cd.MaCN = @MaCN AND dv.TenDV = g.LoaiDichVu);

        -- PT 1-1: theo lịch đã đặt tại chi nhánh này, từ 15 phút trước giờ bắt đầu
        IF @MaDK IS NULL
            SELECT TOP 1 @MaDK = dk.MaDK, @LoaiGoi = N'PT 1-1'
            FROM dbo.DANG_KY_GOI dk
            JOIN dbo.LICH_HEN_PT l ON l.MaDK = dk.MaDK AND l.NgayTap = @Today
            WHERE dk.MaHV = @MaHV
              AND dk.TrangThaiGoi = N'Hiệu lực'
              AND l.TrangThaiLich = N'Đã đặt'
              AND dk.NgayKetThuc >= @Today AND dk.NgayBatDau <= @Today
              AND l.MaCNDay = @MaCN
              AND @Gio BETWEEN DATEADD(MINUTE, -15, l.GioBatDau) AND l.GioKetThuc;

        -- Vé Spa lẻ
        IF @MaDK IS NULL
            SELECT TOP 1 @MaDK = dk.MaDK, @LoaiGoi = N'Spa'
            FROM dbo.DANG_KY_GOI dk
            JOIN dbo.GOI_DICH_VU g ON g.MaGoi = dk.MaGoi
            WHERE dk.MaHV = @MaHV
              AND dk.TrangThaiGoi = N'Hiệu lực'
              AND dk.NgayKetThuc >= @Today AND dk.NgayBatDau <= @Today
              AND g.LoaiDichVu = N'Spa'
              AND dk.SoLuotSpaConLai > 0
              AND EXISTS (SELECT 1 FROM dbo.CN_DICH_VU cd
                          JOIN dbo.DICH_VU_TIEN_ICH dv ON dv.MaDV = cd.MaDV
                          WHERE cd.MaCN = @MaCN AND dv.TenDV = N'Spa');

        IF @MaDK IS NULL SET @LyDo = N'Không có gói hợp lệ';
    END;

    SET @KetQua = CASE WHEN @LyDo IS NULL THEN N'Hợp lệ' ELSE N'Từ chối' END;

    INSERT INTO dbo.NHAT_KY_CHECKIN
        (ThoiGianVao, PhuongThucGhiNhan, KetQuaXacThuc, LyDoTuChoiHoacXacNhan,
         MaHV, MaDK, MaCN, MaThietBi)
    VALUES
        (@Now, N'Tự động', @KetQua, @LyDo,
         @MaHV, CASE WHEN @LyDo IS NULL THEN @MaDK END, @MaCN,
         -- Mã thiết bị không tồn tại sẽ vi phạm FK: khi đó vẫn ghi lượt từ chối, với MaThietBi = NULL.
         (SELECT MaThietBi FROM dbo.THIET_BI_CUA WHERE MaThietBi = @MaThietBi));
    SET @MaCheckIn = SCOPE_IDENTITY();

    -- Trừ lượt Spa có điều kiện; nếu không trừ được (hết lượt do tranh chấp) thì đổi lượt vừa ghi thành từ chối.
    IF @LyDo IS NULL AND @LoaiGoi = N'Spa'
    BEGIN
        UPDATE dbo.DANG_KY_GOI SET SoLuotSpaConLai = SoLuotSpaConLai - 1
        WHERE MaDK = @MaDK AND SoLuotSpaConLai > 0;
        IF @@ROWCOUNT = 0
        BEGIN
            SET @LyDo = N'Hết lượt Spa';
            SET @KetQua = N'Từ chối';
            UPDATE dbo.NHAT_KY_CHECKIN
            SET KetQuaXacThuc = N'Từ chối', LyDoTuChoiHoacXacNhan = @LyDo, MaDK = NULL
            WHERE ThoiGianVao = @Now AND MaCheckIn = @MaCheckIn;
            IF @@ROWCOUNT <> 1 THROW 50001, N'Không cập nhật được nhật ký check-in Spa', 1;  -- XACT_ABORT ON: tự rollback
        END;
    END;

    COMMIT TRAN;
    SELECT @KetQua AS KetQua, @LyDo AS LyDo, @MaCheckIn AS MaCheckIn, @MaHV AS MaHV;
END;
GO

/* ---------------------------------------------------------------------------
   KB02 - sp_CheckOut: đóng lượt đang mở của hội viên (dùng filtered index)
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_CheckOut
    @MaHV      VARCHAR(20),
    @ThoiDiem  DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now DATETIME2(0) = ISNULL(@ThoiDiem, SYSDATETIME());
    DECLARE @Thu INT = 0, @So INT = 0;

    -- Một lệnh UPDATE duy nhất; nếu bị chọn làm nạn nhân deadlock (1205) với tác vụ nền đóng lượt thì thử lại
    -- (chỉ khi không nằm trong giao dịch của người gọi: deadlock đã hủy cả giao dịch đó rồi).
    WHILE 1 = 1
    BEGIN
        BEGIN TRY
            UPDATE TOP (1) nk
            SET ThoiGianRa = CASE WHEN @Now > nk.ThoiGianVao THEN @Now
                                  ELSE DATEADD(SECOND, 1, nk.ThoiGianVao) END
            FROM dbo.NHAT_KY_CHECKIN nk
            WHERE nk.MaHV = @MaHV
              AND nk.ThoiGianRa IS NULL
              AND nk.KetQuaXacThuc <> N'Từ chối' AND nk.KetQuaXacThuc <> N'Vô hiệu';
            SET @So = @@ROWCOUNT;
            BREAK;
        END TRY
        BEGIN CATCH
            IF ERROR_NUMBER() = 1205 AND @@TRANCOUNT = 0 AND @Thu < 3
                SET @Thu += 1;
            ELSE
                THROW;
        END CATCH;
    END;

    SELECT CASE WHEN @So = 1 THEN N'Đã check-out' ELSE N'Không có lượt đang mở' END AS KetQua;
END;
GO

/* ---------------------------------------------------------------------------
   KB02 - sp_TuDongDongLuot: tác vụ nền lúc đóng cửa, mỗi chi nhánh một lần/ngày (CN35)
   Đóng theo lô nhỏ (mỗi lô một lệnh, giữ khóa ngắn): một lệnh UPDATE khổng lồ đi qua index có điều kiện theo thứ tự
   khác với check-out (đi theo MaHV) nên deadlock với check-out đang chạy. Lô bị deadlock thì thử lại.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_TuDongDongLuot
    @MaCN  VARCHAR(20),
    @Ngay  DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NgayDong DATE = ISNULL(@Ngay, CAST(SYSDATETIME() AS DATE));
    DECLARE @GioDong TIME(0) = (SELECT GioDongCua FROM dbo.CHI_NHANH WHERE MaCN = @MaCN);
    DECLARE @Dong DATETIME2(0) =
        DATEADD(SECOND, DATEDIFF(SECOND, CAST('00:00:00' AS TIME(0)), @GioDong), CAST(@NgayDong AS DATETIME2(0)));
    DECLARE @Tong INT = 0, @So INT = 1, @Thu INT = 0;

    WHILE @So > 0
    BEGIN
        BEGIN TRY
            UPDATE TOP (200) nk
            SET ThoiGianRa = CASE WHEN @Dong > nk.ThoiGianVao THEN @Dong
                                  ELSE DATEADD(SECOND, 1, nk.ThoiGianVao) END
            -- Gợi ý index: nếu không, optimizer chọn quét PK theo "ThoiGianVao < ngày mai" (đo thực tế: 30.842 reads,
            -- tệ hơn cả bản không index) thay vì dùng index có điều kiện chỉ chứa lượt đang mở.
            FROM dbo.NHAT_KY_CHECKIN nk WITH (INDEX (IX_NHAT_KY_CHECKIN_Mo_MaCN))
            WHERE nk.MaCN = @MaCN
              AND nk.ThoiGianRa IS NULL
              AND nk.KetQuaXacThuc <> N'Từ chối' AND nk.KetQuaXacThuc <> N'Vô hiệu'
              AND nk.ThoiGianVao < DATEADD(DAY, 1, CAST(@NgayDong AS DATETIME2(0)));
            SET @So = @@ROWCOUNT;
            SET @Tong += @So;
            SET @Thu = 0;
        END TRY
        BEGIN CATCH
            IF ERROR_NUMBER() = 1205 AND @@TRANCOUNT = 0 AND @Thu < 5
            BEGIN
                SET @Thu += 1;
                SET @So = 1;           -- chưa biết hết chưa: lặp lại lô này
            END
            ELSE
                THROW;
        END CATCH;
    END;

    SELECT @Tong AS SoLuotDaDong;
END;
GO

/* ---------------------------------------------------------------------------
   KB03 - sp_CongDiemHang: cộng dồn điểm, chi tiêu, nâng hạng (O(1), RB34-RB38)
   Chỉ NÂNG hạng khi chi tiêu vượt ngưỡng hạng cao hơn; hạ hạng làm ở sp_ChotHangCuoiNam.
   Được gọi từ sp_ThanhToanHoaDon (cùng transaction, vài lệnh theo khóa chính).
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_CongDiemHang
    @MaHV          VARCHAR(20),
    @MaHD          VARCHAR(30),
    @TongTruocGiam DECIMAL(18,2),
    @TongThanhToan DECIMAL(18,2),
    @Now           DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Diem INT = CAST(FLOOR(@TongTruocGiam / 100000) AS INT);
    DECLARE @DiemCu INT, @ChiTieuCu DECIMAL(18,2), @HangCu VARCHAR(20);

    SELECT @DiemCu = DiemHienTai, @ChiTieuCu = ChiTieuKy, @HangCu = MaHangHienTai
    FROM dbo.HOI_VIEN WITH (UPDLOCK, ROWLOCK)
    WHERE MaHV = @MaHV;

    DECLARE @DiemMoi INT = @DiemCu + @Diem;
    DECLARE @ChiTieuMoi DECIMAL(18,2) = @ChiTieuCu + @TongThanhToan;

    DECLARE @NguongHienTai DECIMAL(18,2) =
        (SELECT MucChiTieuToiThieu FROM dbo.HANG_HOI_VIEN WHERE MaHang = @HangCu);
    DECLARE @HangMoi VARCHAR(20), @NguongMoi DECIMAL(18,2);
    SELECT TOP 1 @HangMoi = MaHang, @NguongMoi = MucChiTieuToiThieu
    FROM dbo.HANG_HOI_VIEN
    WHERE MucChiTieuToiThieu <= @ChiTieuMoi
    ORDER BY MucChiTieuToiThieu DESC;
    IF @HangMoi IS NULL OR @NguongMoi <= @NguongHienTai SET @HangMoi = @HangCu;   -- chỉ nâng

    UPDATE dbo.HOI_VIEN
    SET DiemHienTai = @DiemMoi, ChiTieuKy = @ChiTieuMoi, MaHangHienTai = @HangMoi
    WHERE MaHV = @MaHV;

    IF @Diem > 0
        INSERT INTO dbo.LICH_SU_DIEM (MaHV, MaGDDiem, ThoiGianGhiNhan, SoDiemThayDoi, SoDuSauGD, MaHD)
        VALUES (@MaHV,
                (SELECT ISNULL(MAX(MaGDDiem), 0) + 1 FROM dbo.LICH_SU_DIEM WHERE MaHV = @MaHV),
                @Now, @Diem, @DiemMoi, @MaHD);
END;
GO

/* ---------------------------------------------------------------------------
   KB03 - sp_ThanhToanHoaDon: ghi thanh toán, chốt hóa đơn, kích hoạt gói, cộng điểm
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_ThanhToanHoaDon
    @MaHD         VARCHAR(30),
    @PhuongThucTT NVARCHAR(30),
    @SoTien       DECIMAL(18,2) = NULL,   -- NULL = thanh toán phần còn lại
    @ThoiDiem     DATETIME2(0)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @Now DATETIME2(0) = ISNULL(@ThoiDiem, SYSDATETIME());

    DECLARE @MaHV VARCHAR(20), @TrangThai NVARCHAR(30);
    DECLARE @TongThanhToan DECIMAL(18,2), @TongTruocGiam DECIMAL(18,2);

    BEGIN TRAN;

    SELECT @MaHV = MaHV, @TrangThai = TrangThaiHD,
           @TongThanhToan = TongThanhToan, @TongTruocGiam = TongTruocGiam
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
        EXEC dbo.sp_CongDiemHang @MaHV = @MaHV, @MaHD = @MaHD,
                                 @TongTruocGiam = @TongTruocGiam, @TongThanhToan = @TongThanhToan,
                                 @Now = @Now;

    COMMIT TRAN;
    SELECT N'Đã thanh toán' AS KetQua, CAST(NULL AS NVARCHAR(255)) AS GhiChu;
END;
GO

/* ---------------------------------------------------------------------------
   KB03 (CN19) - sp_ChotHangCuoiNam: chốt kỳ, ghi LICH_SU_XET_HANG, nâng/hạ hạng, đặt lại ChiTieuKy
   Chạy theo lô một lần/năm (set-based, không duyệt từng hội viên).
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_ChotHangCuoiNam
    @Ky INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    -- Chỉ áp dụng cho hội viên được chốt TRONG LẦN CHẠY NÀY (OUTPUT), nên chạy lại không đặt ChiTieuKy = 0
    -- cho chi tiêu của kỳ mới. Vẫn cần chạy lúc không có thanh toán (cửa sổ bảo trì) vì reset là toàn cục.
    DECLARE @DaChot TABLE (MaHV VARCHAR(20) PRIMARY KEY, MaHangMoi VARCHAR(20));
    BEGIN TRAN;

    INSERT INTO dbo.LICH_SU_XET_HANG (MaHV, KyXet, NgayThucHien, TongChiTieuChot, MaHangMoi)
    OUTPUT inserted.MaHV, inserted.MaHangMoi INTO @DaChot (MaHV, MaHangMoi)
    SELECT hv.MaHV, @Ky, CAST(SYSDATETIME() AS DATE), hv.ChiTieuKy, h.MaHang
    FROM dbo.HOI_VIEN hv
    CROSS APPLY (SELECT TOP 1 MaHang FROM dbo.HANG_HOI_VIEN
                 WHERE MucChiTieuToiThieu <= hv.ChiTieuKy
                 ORDER BY MucChiTieuToiThieu DESC) h
    WHERE NOT EXISTS (SELECT 1 FROM dbo.LICH_SU_XET_HANG x WHERE x.MaHV = hv.MaHV AND x.KyXet = @Ky);

    UPDATE hv
    SET MaHangHienTai = d.MaHangMoi, ChiTieuKy = 0
    FROM dbo.HOI_VIEN hv
    JOIN @DaChot d ON d.MaHV = hv.MaHV;
    DECLARE @SoDaChot INT = @@ROWCOUNT;

    COMMIT TRAN;
    SELECT @SoDaChot AS SoHoiVienDaChot;
END;
GO

/* ---------------------------------------------------------------------------
   KB03 - sp_DoiSoatDiemHang: đối soát dữ liệu lưu sẵn (RB36, RB37). Chạy định kỳ, không nằm
   trên đường thanh toán. Trả về các hội viên có DiemHienTai khác tổng SoDiemThayDoi.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_DoiSoatDiemHang
    @MaHV VARCHAR(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT hv.MaHV, hv.DiemHienTai, d.TongDiem, hv.ChiTieuKy
    FROM dbo.HOI_VIEN hv
    OUTER APPLY (SELECT ISNULL(SUM(SoDiemThayDoi), 0) AS TongDiem
                 FROM dbo.LICH_SU_DIEM WHERE MaHV = hv.MaHV) d
    WHERE (@MaHV IS NULL OR hv.MaHV = @MaHV)
      AND hv.DiemHienTai <> d.TongDiem;
END;
GO

/* ---------------------------------------------------------------------------
   KB04 - sp_TimHoiVien: tra cứu hội viên cho lễ tân (CN20)
   @Kieu: 'SDT' | 'CCCD' | 'TEN_BAT_DAU' | 'TEN_CHUA'
   Khác bản _base: tách từng nhánh IF (mỗi nhánh một kế hoạch riêng, seek được),
   tách từng nhánh IF (không dùng truy vấn OR catch-all), giới hạn 50 dòng.
   'TEN_CHUA' (LIKE '%abc%') vẫn phải quét; giữ lại để minh họa và khuyên dùng TEN_BAT_DAU.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_TimHoiVien
    @Kieu   VARCHAR(20),
    @GiaTri NVARCHAR(120)
AS
BEGIN
    SET NOCOUNT ON;

    IF @Kieu = 'SDT'
    BEGIN
        DECLARE @Sdt VARCHAR(20) = CAST(@GiaTri AS VARCHAR(20));
        SELECT TOP (50) hv.MaHV, hv.HoTen, hv.SDT, hv.CCCD, hv.TrangThaiThe, hv.MaHangHienTai, g.MaGoi, g.NgayKetThuc
        FROM dbo.HOI_VIEN hv
        OUTER APPLY (SELECT TOP 1 dk.MaGoi, dk.NgayKetThuc FROM dbo.DANG_KY_GOI dk
                     WHERE dk.MaHV = hv.MaHV AND dk.TrangThaiGoi = N'Hiệu lực'
                     ORDER BY dk.NgayKetThuc DESC) g
        WHERE hv.SDT = @Sdt;
    END
    ELSE IF @Kieu = 'CCCD'
    BEGIN
        DECLARE @Cccd VARCHAR(12) = CAST(@GiaTri AS VARCHAR(12));
        SELECT TOP (50) hv.MaHV, hv.HoTen, hv.SDT, hv.CCCD, hv.TrangThaiThe, hv.MaHangHienTai, g.MaGoi, g.NgayKetThuc
        FROM dbo.HOI_VIEN hv
        OUTER APPLY (SELECT TOP 1 dk.MaGoi, dk.NgayKetThuc FROM dbo.DANG_KY_GOI dk
                     WHERE dk.MaHV = hv.MaHV AND dk.TrangThaiGoi = N'Hiệu lực'
                     ORDER BY dk.NgayKetThuc DESC) g
        WHERE hv.CCCD = @Cccd;
    END
    ELSE IF @Kieu = 'TEN_BAT_DAU'
    BEGIN
        DECLARE @Mau NVARCHAR(130) = @GiaTri + N'%';
        SELECT TOP (50) hv.MaHV, hv.HoTen, hv.SDT, hv.CCCD, hv.TrangThaiThe, hv.MaHangHienTai, g.MaGoi, g.NgayKetThuc
        FROM dbo.HOI_VIEN hv
        OUTER APPLY (SELECT TOP 1 dk.MaGoi, dk.NgayKetThuc FROM dbo.DANG_KY_GOI dk
                     WHERE dk.MaHV = hv.MaHV AND dk.TrangThaiGoi = N'Hiệu lực'
                     ORDER BY dk.NgayKetThuc DESC) g
        WHERE hv.HoTen LIKE @Mau
        ORDER BY hv.HoTen;
    END
    ELSE
    BEGIN
        DECLARE @MauChua NVARCHAR(130) = N'%' + @GiaTri + N'%';
        SELECT TOP (50) hv.MaHV, hv.HoTen, hv.SDT, hv.CCCD, hv.TrangThaiThe, hv.MaHangHienTai, g.MaGoi, g.NgayKetThuc
        FROM dbo.HOI_VIEN hv
        OUTER APPLY (SELECT TOP 1 dk.MaGoi, dk.NgayKetThuc FROM dbo.DANG_KY_GOI dk
                     WHERE dk.MaHV = hv.MaHV AND dk.TrangThaiGoi = N'Hiệu lực'
                     ORDER BY dk.NgayKetThuc DESC) g
        WHERE hv.HoTen LIKE @MauChua;
    END;
END;
GO
