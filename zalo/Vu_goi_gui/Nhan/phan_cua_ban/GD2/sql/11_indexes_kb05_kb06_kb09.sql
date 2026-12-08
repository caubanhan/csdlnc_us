/* ============================================================================
   11_indexes_kb05_kb06_kb09.sql - index và sequence cho KB05, KB06, KB09 (chạy SAU khi đo "trước")
   ============================================================================ */
SET QUOTED_IDENTIFIER ON;
GO

/* KB05 (chống trùng) + KB06 (xem lịch PT): MỘT index đảm nhiệm cả hai.
   - UNIQUE (MaPT, NgayTap, GioBatDau) loại lịch đã hủy: lớp chặn cuối cùng trong CSDL cho hai phiên cùng đặt một khung giờ.
   - Cột khóa MaPT, NgayTap đứng đầu nên truy vấn lịch của một PT theo ngày/tuần chỉ cần seek; INCLUDE đủ cột hiển thị
     nên không phải quay lại bảng (covering).
   Truy vấn phải lặp lại đúng điều kiện TrangThaiLich <> N'Hủy' thì optimizer mới dùng được index lọc này. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_LICH_HEN_PT_MaPT_NgayTap_Gio' AND object_id = OBJECT_ID(N'dbo.LICH_HEN_PT'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_LICH_HEN_PT_MaPT_NgayTap_Gio
        ON dbo.LICH_HEN_PT (MaPT, NgayTap, GioBatDau)
        INCLUDE (GioKetThuc, TrangThaiLich, MaDK, MaCNDay)
        WHERE TrangThaiLich <> N'Hủy';
GO

/* Mã lịch hẹn mới: dùng SEQUENCE (không đọc MAX rồi cộng 1, vì hai phiên sẽ cùng ra một mã). */
IF OBJECT_ID(N'dbo.SEQ_LICH_HEN_PT') IS NULL
BEGIN
    DECLARE @bd BIGINT = ISNULL((SELECT MAX(TRY_CAST(SUBSTRING(MaLichHen, 3, 20) AS BIGINT)) FROM dbo.LICH_HEN_PT WHERE MaLichHen LIKE 'LH[0-9]%'), 0) + 1;
    EXEC (N'CREATE SEQUENCE dbo.SEQ_LICH_HEN_PT AS BIGINT START WITH ' + @bd + N' INCREMENT BY 1');
END;
GO

/* KB09: tra chi nhánh công tác theo ngày dùng PK (MaNV, TuNgay) sẵn có của LICH_SU_CONG_TAC, không cần index mới.

   -- Hoàn tác:
   -- DROP INDEX UX_LICH_HEN_PT_MaPT_NgayTap_Gio ON dbo.LICH_HEN_PT;  DROP SEQUENCE dbo.SEQ_LICH_HEN_PT; */
