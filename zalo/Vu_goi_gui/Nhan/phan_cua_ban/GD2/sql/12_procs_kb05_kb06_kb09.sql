/* ============================================================================
   12_procs_kb05_kb06_kb09.sql - thủ tục BẢN TỐI ƯU cho KB05 (đặt lịch PT), KB06 (lịch của PT), KB09 (hoàn thành buổi,
   chốt hoa hồng) và sp_HuyLichPT (hủy lịch, hoàn buổi). Chạy sau 11_indexes_kb05_kb06_kb09.sql. App chỉ gọi các thủ tục này.

   Quy tắc nghiệp vụ cài trong sp_DatLichPT (mỗi quy tắc có thông báo riêng):
     - gói phải là PT 1-1, đang "Hiệu lực", ngày tập nằm trong hạn gói, còn buổi (SoBuoiPTConLai > 0);
     - PT phải đang công tác tại một chi nhánh vào ngày tập (theo LICH_SU_CONG_TAC); MaCNDay = chi nhánh đó;
     - buổi nằm trong giờ mở cửa của chi nhánh; không đặt vào quá khứ;
     - PT không có lịch (chưa hủy) trùng khoảng giờ; hội viên không có hai buổi PT trùng giờ ở bất kỳ gói PT nào.
   Chống trùng khi hai phiên cùng đặt (3 lớp):
     1. khóa dòng gói (UPDLOCK) để hai phiên cùng gói xếp hàng, trừ buổi không âm;
     2. khóa khoảng (UPDLOCK, HOLDLOCK) trên lịch (MaPT, NgayTap) khi kiểm tra trùng, chặn chèn "ma";
     3. UNIQUE (MaPT, NgayTap, GioBatDau) trong CSDL là lớp cuối: nếu vẫn lọt thì lỗi 2601/2627 được bắt và trả "Trùng lịch".
   ============================================================================ */
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE dbo.sp_DatLichPT
    @MaDK       VARCHAR(30),
    @MaPT       VARCHAR(20),
    @NgayTap    DATE,
    @GioBatDau  TIME(0),
    @ThoiDiem   DATETIME2(0) = NULL,
    @DoTreMs    INT = 0                -- chỉ để demo/kiểm thử đồng thời: chờ giữa kiểm tra và ghi (0 = không chờ)
AS
BEGIN
    SET NOCOUNT ON;       -- không bật XACT_ABORT: lỗi UNIQUE được bắt bên dưới và giao dịch vẫn hoàn tác được về savepoint
    DECLARE @Own BIT = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;   -- 0: người gọi đã mở giao dịch (ví dụ kiểm thử/đo), dùng savepoint
    DECLARE @Now DATETIME2(0) = ISNULL(@ThoiDiem, SYSDATETIME());
    DECLARE @GioKetThuc TIME(0) = DATEADD(HOUR, 1, @GioBatDau);
    DECLARE @MaHV VARCHAR(20), @Loai NVARCHAR(30), @TrangThai NVARCHAR(30), @Bd DATE, @Kt DATE, @Con INT;
    DECLARE @MaCN VARCHAR(20), @GioMo TIME(0), @GioDong TIME(0), @Ma VARCHAR(30), @Loi NVARCHAR(200) = NULL;

    DECLARE @Thu INT = 0;
    WHILE 1 = 1                       -- vòng thử lại: chỉ khi bị chọn làm nạn nhân deadlock (1205) và tự mở giao dịch
    BEGIN
    SELECT @MaHV = NULL, @MaCN = NULL, @Ma = NULL, @Loi = NULL;
    BEGIN TRY
        IF @Own = 1 BEGIN TRAN; ELSE SAVE TRAN sv_DatLichPT;

        -- (1) khóa dòng gói: hai phiên cùng gói xếp hàng ở đây
        SELECT @MaHV = d.MaHV, @Loai = g.LoaiDichVu, @TrangThai = d.TrangThaiGoi, @Bd = d.NgayBatDau, @Kt = d.NgayKetThuc, @Con = d.SoBuoiPTConLai
        FROM dbo.DANG_KY_GOI d WITH (UPDLOCK, ROWLOCK)
        JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi
        WHERE d.MaDK = @MaDK;

        IF @MaHV IS NOT NULL                                    -- khóa tiếp dòng hội viên (thứ tự khóa: gói -> hội viên): hai gói PT của cùng hội viên xếp hàng
            SELECT @MaHV = MaHV FROM dbo.HOI_VIEN WITH (UPDLOCK, ROWLOCK) WHERE MaHV = @MaHV;
        IF @MaHV IS NULL                                        SET @Loi = N'Không tìm thấy gói đăng ký';
        ELSE IF @Loai <> N'PT 1-1'                              SET @Loi = N'Gói không phải gói PT 1-1';
        ELSE IF @TrangThai <> N'Hiệu lực'                       SET @Loi = N'Gói không ở trạng thái Hiệu lực';
        ELSE IF @NgayTap < @Bd OR @NgayTap > @Kt                SET @Loi = N'Ngày tập nằm ngoài hạn của gói';
        ELSE IF ISNULL(@Con, 0) <= 0                            SET @Loi = N'Gói đã hết buổi PT';
        ELSE IF DATEADD(SECOND, DATEDIFF(SECOND, CAST('00:00:00' AS TIME(0)), @GioBatDau), CAST(@NgayTap AS DATETIME2(0))) < @Now
                                                                SET @Loi = N'Không đặt lịch vào quá khứ';
        IF @Loi IS NULL
        BEGIN
            SELECT TOP 1 @MaCN = MaCN FROM dbo.LICH_SU_CONG_TAC
            WHERE MaNV = @MaPT AND TuNgay <= @NgayTap AND (DenNgay IS NULL OR DenNgay >= @NgayTap);
            IF @MaCN IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.HUAN_LUYEN_VIEN WHERE MaNV = @MaPT)
                SET @Loi = N'PT không công tác tại chi nhánh nào vào ngày tập';
        END;
        IF @Loi IS NULL
        BEGIN
            SELECT @GioMo = GioMoCua, @GioDong = GioDongCua FROM dbo.CHI_NHANH WHERE MaCN = @MaCN;
            IF @GioBatDau < @GioMo OR @GioKetThuc > @GioDong OR @GioKetThuc <= @GioBatDau   -- <= : buổi vắt qua nửa đêm làm TIME quay về 00:xx
                SET @Loi = N'Ngoài giờ hoạt động của chi nhánh';
        END;
        IF @Loi IS NULL
        BEGIN
            -- (2) kiểm tra trùng của PT trong khóa khoảng (đọc theo index UX_..., giữ khóa tới hết giao dịch)
            IF EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT WITH (UPDLOCK, HOLDLOCK)
                       WHERE MaPT = @MaPT AND NgayTap = @NgayTap AND TrangThaiLich <> N'Hủy'
                         AND GioBatDau < @GioKetThuc AND GioKetThuc > @GioBatDau)
                SET @Loi = N'Trùng lịch: PT đã có buổi trong khung giờ này';
            ELSE IF EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT l JOIN dbo.DANG_KY_GOI d2 ON d2.MaDK = l.MaDK
                            WHERE d2.MaHV = @MaHV AND l.NgayTap = @NgayTap AND l.TrangThaiLich <> N'Hủy'
                              AND l.GioBatDau < @GioKetThuc AND l.GioKetThuc > @GioBatDau)
                SET @Loi = N'Hội viên đã có buổi PT khác trong khung giờ này';
        END;

        IF @Loi IS NULL
        BEGIN
            IF @DoTreMs > 0
            BEGIN
                DECLARE @d CHAR(12) = '00:00:' + RIGHT('0' + CAST(@DoTreMs / 1000 AS VARCHAR(2)), 2) + '.' + RIGHT('000' + CAST(@DoTreMs % 1000 AS VARCHAR(3)), 3);
                WAITFOR DELAY @d;
            END;
            SET @Ma = 'LH' + RIGHT('0000000' + CAST(NEXT VALUE FOR dbo.SEQ_LICH_HEN_PT AS VARCHAR(20)), 7);
            INSERT INTO dbo.LICH_HEN_PT (MaLichHen, NgayTap, GioBatDau, GioKetThuc, ThoiDiemTao, TrangThaiLich, MaDK, MaPT, MaCNDay)
            VALUES (@Ma, @NgayTap, @GioBatDau, @GioKetThuc, @Now, N'Đã đặt', @MaDK, @MaPT, @MaCN);
            UPDATE dbo.DANG_KY_GOI SET SoBuoiPTConLai = SoBuoiPTConLai - 1 WHERE MaDK = @MaDK AND SoBuoiPTConLai > 0;
            IF @@ROWCOUNT <> 1 THROW 50030, N'Không trừ được buổi PT', 1;      -- không xảy ra khi khóa ở (1) đúng; XACT_ABORT hoàn tác
            IF @Own = 1 COMMIT TRAN;
            SELECT N'Thành công' AS KetQua, CAST(NULL AS NVARCHAR(200)) AS GhiChu, @Ma AS MaLichHen, @MaCN AS MaCNDay;
            RETURN;
        END;
        IF @Own = 1 ROLLBACK TRAN; ELSE ROLLBACK TRAN sv_DatLichPT;
        SELECT N'Lỗi' AS KetQua, @Loi AS GhiChu, CAST(NULL AS VARCHAR(30)) AS MaLichHen, CAST(NULL AS VARCHAR(20)) AS MaCNDay;
        RETURN;
    END TRY
    BEGIN CATCH
        DECLARE @Err INT = ERROR_NUMBER(), @Msg NVARCHAR(2000) = ERROR_MESSAGE();
        IF XACT_STATE() = -1 OR (XACT_STATE() = 1 AND @Own = 1) ROLLBACK TRAN;
        ELSE IF XACT_STATE() = 1 ROLLBACK TRAN sv_DatLichPT;
        IF @Err = 1205 AND @Own = 1 AND @Thu < 3 BEGIN SET @Thu += 1; CONTINUE; END;   -- thử lại thay vì báo lỗi
        IF @Err IN (2601, 2627)                                   -- (3) lớp cuối: UNIQUE chặn
            SELECT N'Lỗi' AS KetQua, N'Trùng lịch: PT đã có buổi trong khung giờ này' AS GhiChu, CAST(NULL AS VARCHAR(30)) AS MaLichHen, CAST(NULL AS VARCHAR(20)) AS MaCNDay;
        ELSE IF @Err = 1205                                                 -- deadlock: báo thử lại thay vì văng lỗi
            SELECT N'Lỗi' AS KetQua, N'Hệ thống đang bận, vui lòng thử lại' AS GhiChu, CAST(NULL AS VARCHAR(30)) AS MaLichHen, CAST(NULL AS VARCHAR(20)) AS MaCNDay;
        ELSE THROW 50031, @Msg, 1;
        RETURN;
    END CATCH;
    END;   -- WHILE
END;
GO

/* KB06 - lịch của một PT trong khoảng ngày [@Tu, @Den] (bao gồm hai đầu), không gồm lịch đã hủy.
   Lặp lại đúng điều kiện TrangThaiLich <> N'Hủy' của index lọc. */
CREATE OR ALTER PROCEDURE dbo.sp_LichCuaPT
    @MaPT VARCHAR(20),
    @Tu   DATE,
    @Den  DATE
AS
BEGIN
    SET NOCOUNT ON;
    SELECT l.MaLichHen, l.NgayTap, l.GioBatDau, l.GioKetThuc, l.TrangThaiLich, l.MaCNDay, hv.MaHV, hv.HoTen
    FROM dbo.LICH_HEN_PT l
    JOIN dbo.DANG_KY_GOI d ON d.MaDK = l.MaDK
    JOIN dbo.HOI_VIEN hv ON hv.MaHV = d.MaHV
    WHERE l.MaPT = @MaPT AND l.NgayTap >= @Tu AND l.NgayTap <= @Den AND l.TrangThaiLich <> N'Hủy'
    ORDER BY l.NgayTap, l.GioBatDau;
END;
GO

/* KB09 - hoàn thành buổi PT (chỉ sau giờ kết thúc buổi): chi nhánh dạy = chi nhánh PT công tác VÀO NGÀY TẬP (theo lịch sử), chốt tỷ lệ và tiền hoa hồng.
   Khóa dòng lịch để hai phiên cùng bấm "hoàn thành" không chốt hai lần. */
CREATE OR ALTER PROCEDURE dbo.sp_HoanThanhBuoiPT
    @MaLichHen VARCHAR(30),
    @ThoiDiem  DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @Own BIT = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    DECLARE @Now DATETIME2(0) = ISNULL(@ThoiDiem, SYSDATETIME());
    DECLARE @MaPT VARCHAR(20), @MaDK VARCHAR(30), @TrangThai NVARCHAR(30), @Ngay DATE, @Gio TIME(0);   -- @Gio = giờ KẾT THÚC buổi
    DECLARE @CN VARCHAR(20), @Rate DECIMAL(5,4), @GiaBuoi DECIMAL(18,2), @Tien DECIMAL(18,2);

    IF @Own = 1 BEGIN TRAN; ELSE SAVE TRAN sv_HoanThanh;
    SELECT @MaPT = MaPT, @MaDK = MaDK, @TrangThai = TrangThaiLich, @Ngay = NgayTap, @Gio = GioKetThuc
    FROM dbo.LICH_HEN_PT WITH (UPDLOCK, ROWLOCK) WHERE MaLichHen = @MaLichHen;

    IF @TrangThai IS NULL OR @TrangThai <> N'Đã đặt'
    BEGIN IF @Own = 1 ROLLBACK TRAN; ELSE ROLLBACK TRAN sv_HoanThanh; SELECT N'Lỗi' AS KetQua, N'Lịch không tồn tại hoặc không ở trạng thái Đã đặt' AS GhiChu, CAST(NULL AS VARCHAR(20)) AS MaCNDay, CAST(NULL AS DECIMAL(18,2)) AS TienHoaHongPT; RETURN; END;
    IF DATEADD(SECOND, DATEDIFF(SECOND, CAST('00:00:00' AS TIME(0)), @Gio), CAST(@Ngay AS DATETIME2(0))) > @Now
    BEGIN IF @Own = 1 ROLLBACK TRAN; ELSE ROLLBACK TRAN sv_HoanThanh; SELECT N'Lỗi' AS KetQua, N'Buổi tập chưa kết thúc' AS GhiChu, CAST(NULL AS VARCHAR(20)) AS MaCNDay, CAST(NULL AS DECIMAL(18,2)) AS TienHoaHongPT; RETURN; END;

    SELECT TOP 1 @CN = MaCN FROM dbo.LICH_SU_CONG_TAC WHERE MaNV = @MaPT AND TuNgay <= @Ngay AND (DenNgay IS NULL OR DenNgay >= @Ngay);
    SELECT @Rate = TyLeHoaHongMacDinh FROM dbo.HUAN_LUYEN_VIEN WHERE MaNV = @MaPT;
    SELECT @GiaBuoi = (d.DonGiaBan - d.GiamGiaRieng) / g.TongBuoiPT
    FROM dbo.DANG_KY_GOI d JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi WHERE d.MaDK = @MaDK;
    IF @CN IS NULL OR @Rate IS NULL OR @GiaBuoi IS NULL
    BEGIN IF @Own = 1 ROLLBACK TRAN; ELSE ROLLBACK TRAN sv_HoanThanh; SELECT N'Lỗi' AS KetQua, N'Thiếu dữ liệu chi nhánh công tác, tỷ lệ hoặc giá buổi' AS GhiChu, CAST(NULL AS VARCHAR(20)) AS MaCNDay, CAST(NULL AS DECIMAL(18,2)) AS TienHoaHongPT; RETURN; END;

    SET @Tien = ROUND(@GiaBuoi * @Rate, 2);
    UPDATE dbo.LICH_HEN_PT SET TrangThaiLich = N'Đã hoàn thành', MaCNDay = @CN, TyLeHoaHongChot = @Rate, TienHoaHongPT = @Tien
    WHERE MaLichHen = @MaLichHen;
    IF @Own = 1 COMMIT TRAN;
    SELECT N'Đã hoàn thành' AS KetQua, CAST(NULL AS NVARCHAR(200)) AS GhiChu, @CN AS MaCNDay, @Tien AS TienHoaHongPT;
END;
GO

/* Hủy lịch (thao tác xóa/sửa): chỉ lịch "Đã đặt" CHƯA bắt đầu; hoàn lại một buổi cho gói (không vượt tổng buổi của gói).
   Thứ tự khóa giống sp_DatLichPT (gói -> lịch) để hai thủ tục không deadlock với nhau. Thiết kế cho cách gọi autocommit của ứng dụng:
   khi người gọi tự mở giao dịch ngoài, thủ tục dùng savepoint cho nhánh nghiệp vụ, nhưng một lỗi SQL (XACT_ABORT) sẽ làm hỏng cả
   giao dịch ngoài và người gọi phải ROLLBACK. Nếu không hoàn được buổi (gói đã đủ tổng buổi) thì vẫn hủy và báo trong GhiChu. Buổi đã bắt đầu mà hội viên không đến
   thì ghi nhận "Không đến" (không hoàn buổi) chứ không hủy. */
CREATE OR ALTER PROCEDURE dbo.sp_HuyLichPT
    @MaLichHen VARCHAR(30),
    @NguoiHuy  NVARCHAR(100),
    @LyDo      NVARCHAR(255),
    @ThoiDiem  DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @Own BIT = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    DECLARE @Now DATETIME2(0) = ISNULL(@ThoiDiem, SYSDATETIME());
    DECLARE @MaDK VARCHAR(30), @MaDK2 VARCHAR(30), @TrangThai NVARCHAR(30), @Ngay DATE, @Gio TIME(0), @Thu INT = 0;
    IF NULLIF(LTRIM(RTRIM(@NguoiHuy)), N'') IS NULL OR NULLIF(LTRIM(RTRIM(@LyDo)), N'') IS NULL
    BEGIN SELECT N'Lỗi' AS KetQua, N'Cần nhập người hủy và lý do' AS GhiChu; RETURN; END;

    SELECT @MaDK = MaDK FROM dbo.LICH_HEN_PT WHERE MaLichHen = @MaLichHen;              -- đọc không khóa, chỉ để biết gói cần khóa trước
    IF @MaDK IS NULL BEGIN SELECT N'Lỗi' AS KetQua, N'Không tìm thấy lịch hẹn' AS GhiChu; RETURN; END;

    WHILE 1 = 1                                              -- thử lại tối đa 3 lần khi bị chọn làm nạn nhân deadlock (chỉ khi tự mở giao dịch)
    BEGIN
    BEGIN TRY
        IF @Own = 1 BEGIN TRAN; ELSE SAVE TRAN sv_Huy;
        SELECT @MaDK2 = MaDK FROM dbo.DANG_KY_GOI WITH (UPDLOCK, ROWLOCK) WHERE MaDK = @MaDK;      -- (1) khóa gói trước
        SELECT @TrangThai = TrangThaiLich, @Ngay = NgayTap, @Gio = GioBatDau
        FROM dbo.LICH_HEN_PT WITH (UPDLOCK, ROWLOCK) WHERE MaLichHen = @MaLichHen AND MaDK = @MaDK;  -- (2) rồi khóa lịch
        IF @TrangThai IS NULL OR @TrangThai <> N'Đã đặt'
        BEGIN IF @Own = 1 ROLLBACK TRAN; ELSE ROLLBACK TRAN sv_Huy; SELECT N'Lỗi' AS KetQua, N'Chỉ hủy được lịch ở trạng thái Đã đặt' AS GhiChu; RETURN; END;
        IF DATEADD(SECOND, DATEDIFF(SECOND, CAST('00:00:00' AS TIME(0)), @Gio), CAST(@Ngay AS DATETIME2(0))) <= @Now
        BEGIN IF @Own = 1 ROLLBACK TRAN; ELSE ROLLBACK TRAN sv_Huy; SELECT N'Lỗi' AS KetQua, N'Buổi đã bắt đầu, không hủy được (ghi nhận Không đến)' AS GhiChu; RETURN; END;
        UPDATE dbo.LICH_HEN_PT SET TrangThaiLich = N'Hủy', ThoiDiemHuy = @Now, NguoiHuy = @NguoiHuy, LyDoHuy = @LyDo WHERE MaLichHen = @MaLichHen;
        UPDATE d SET SoBuoiPTConLai = d.SoBuoiPTConLai + 1                 -- không vượt tổng buổi; nếu đã đủ (dữ liệu bất thường) thì giữ nguyên
        FROM dbo.DANG_KY_GOI d JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi
        WHERE d.MaDK = @MaDK AND d.SoBuoiPTConLai < g.TongBuoiPT;
        DECLARE @HoanDuoc INT = @@ROWCOUNT;
        IF @Own = 1 COMMIT TRAN;
        SELECT N'Đã hủy' AS KetQua,
               CASE WHEN @HoanDuoc = 1 THEN CAST(NULL AS NVARCHAR(200)) ELSE N'Đã hủy nhưng không hoàn được buổi (số buổi của gói đã đủ tổng buổi: dữ liệu bất thường, cần đối soát)' END AS GhiChu;
        RETURN;
    END TRY
    BEGIN CATCH
        DECLARE @Err INT = ERROR_NUMBER(), @Msg NVARCHAR(2000) = ERROR_MESSAGE();
        IF XACT_STATE() <> 0 AND @Own = 1 ROLLBACK TRAN;
        IF @Err = 1205 AND @Own = 1 AND @Thu < 3 BEGIN SET @Thu += 1; CONTINUE; END;
        THROW 50032, @Msg, 1;
    END CATCH;
    END;
END;
GO
