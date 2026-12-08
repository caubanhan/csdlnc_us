/* ============================================================================
   FitLife Hub - Giai đoạn 2
   File: 04_indexes_vd1_vd4.sql          (phần của Vũ Anh: VĐ1 + VĐ4, KB01-KB04)
   Chỉ chạy SAU KHI đã đo xong mốc "TRƯỚC" bằng 02_procs_baseline_vd1_vd4.sql.
   Yêu cầu phiên chạy: SET QUOTED_IDENTIFIER ON (mặc định của SSMS, sqlcmd, pyodbc),
                       vì index có điều kiện (filtered index) đòi hỏi tùy chọn này.

   Nguyên tắc chọn index (xem ma trận tham chiếu): NHAT_KY_CHECKIN bị GHI nhiều nhất
   (khoảng 16.000 + 13.700 lần/ngày) nên chỉ gắn 2 index có điều kiện, rất nhỏ vì chỉ
   chứa các lượt ĐANG MỞ (ThoiGianRa IS NULL), thay vì index trên toàn bộ vài triệu dòng.

   PHỐI HỢP VỚI PARTITION (Ngọc, 03_partition.sql): NHAT_KY_CHECKIN sẽ được phân vùng
   theo ThoiGianVao. Các index dưới đây là NON-UNIQUE nên không bị ràng buộc phải chứa
   cột phân vùng; SQL Server tự căn chỉnh (align) theo scheme. Cố ý KHÔNG dùng
   UNIQUE filtered index trên MaHV (sẽ lỗi 1908 khi bảng đã phân vùng); chống mở hai lượt
   đồng thời được xử lý bằng khóa UPDLOCK trên dòng HOI_VIEN trong sp_CheckIn.
   ============================================================================ */
-- USE FitLifeHub;
SET QUOTED_IDENTIFIER ON;
GO

/* KB01 - xác thực quyền vào cổng ------------------------------------------------ */
-- Gói còn hiệu lực của một hội viên: cột "=" (MaHV, TrangThaiGoi) đứng trước, cột khoảng đứng sau.
CREATE NONCLUSTERED INDEX IX_DANG_KY_GOI_MaHV_TrangThai_NgayKetThuc
    ON dbo.DANG_KY_GOI (MaHV, TrangThaiGoi, NgayKetThuc)
    INCLUDE (NgayBatDau, MaGoi, SoLuotSpaConLai);
GO

-- Lượt check-in ĐANG MỞ: KB01 (kiểm tra không có lượt mở), KB02 (check-out) tìm theo MaHV.
CREATE NONCLUSTERED INDEX IX_NHAT_KY_CHECKIN_Mo_MaHV
    ON dbo.NHAT_KY_CHECKIN (MaHV)
    INCLUDE (MaCN)
    WHERE ThoiGianRa IS NULL AND KetQuaXacThuc <> N'Từ chối' AND KetQuaXacThuc <> N'Vô hiệu';
GO

-- KB02 tự đóng lượt theo chi nhánh lúc đóng cửa (và đếm người đang tập của chi nhánh).
CREATE NONCLUSTERED INDEX IX_NHAT_KY_CHECKIN_Mo_MaCN
    ON dbo.NHAT_KY_CHECKIN (MaCN)
    INCLUDE (MaHV)
    WHERE ThoiGianRa IS NULL AND KetQuaXacThuc <> N'Từ chối' AND KetQuaXacThuc <> N'Vô hiệu';
GO

-- Nhánh PT của KB01: tìm lịch PT đã đặt của một gói trong ngày.
CREATE NONCLUSTERED INDEX IX_LICH_HEN_PT_MaDK_NgayTap
    ON dbo.LICH_HEN_PT (MaDK, NgayTap)
    INCLUDE (MaCNDay, GioBatDau, GioKetThuc, TrangThaiLich);
GO

/* KB03 - thanh toán ------------------------------------------------------------- */
-- Kích hoạt các gói của một hóa đơn (UPDATE DANG_KY_GOI WHERE MaHD = ...).
CREATE NONCLUSTERED INDEX IX_DANG_KY_GOI_MaHD
    ON dbo.DANG_KY_GOI (MaHD)
    INCLUDE (TrangThaiGoi, NgayBatDau);
GO

/* KB03 - đối soát điểm/chi tiêu (bản đối soát, KHÔNG nằm trên đường thanh toán nóng) --------- */
CREATE NONCLUSTERED INDEX IX_HOA_DON_MaHV_ThoiGianLap
    ON dbo.HOA_DON (MaHV, ThoiGianLap)
    INCLUDE (TrangThaiHD, TongThanhToan, TongTruocGiam);
GO

/* KB04 - tra cứu hội viên ------------------------------------------------------------------ */
-- SDT, CCCD, MaTheTuQR đã có index nhờ ràng buộc UNIQUE trong 01_schema.sql.
-- Chỉ cần thêm index cho tìm theo họ tên (LIKE 'abc%' dùng được, LIKE '%abc%' thì không).
CREATE NONCLUSTERED INDEX IX_HOI_VIEN_HoTen
    ON dbo.HOI_VIEN (HoTen)
    INCLUDE (SDT, CCCD, TrangThaiThe, MaHangHienTai);
GO

/* Kiểm tra nhanh sau khi tạo ---------------------------------------------------------------- */
SELECT i.name AS TenIndex, OBJECT_NAME(i.object_id) AS Bang, i.is_unique, i.filter_definition
FROM sys.indexes i
WHERE i.name IN (N'IX_DANG_KY_GOI_MaHV_TrangThai_NgayKetThuc', N'IX_NHAT_KY_CHECKIN_Mo_MaHV',
                 N'IX_NHAT_KY_CHECKIN_Mo_MaCN', N'IX_LICH_HEN_PT_MaDK_NgayTap', N'IX_DANG_KY_GOI_MaHD',
                 N'IX_HOA_DON_MaHV_ThoiGianLap', N'IX_HOI_VIEN_HoTen')
ORDER BY Bang, TenIndex;
GO

/* Gỡ index (để đo lại mốc "trước" khi cần) ----------------------------------------------------
DROP INDEX IX_DANG_KY_GOI_MaHV_TrangThai_NgayKetThuc ON dbo.DANG_KY_GOI;
DROP INDEX IX_NHAT_KY_CHECKIN_Mo_MaHV   ON dbo.NHAT_KY_CHECKIN;
DROP INDEX IX_NHAT_KY_CHECKIN_Mo_MaCN   ON dbo.NHAT_KY_CHECKIN;
DROP INDEX IX_LICH_HEN_PT_MaDK_NgayTap  ON dbo.LICH_HEN_PT;
DROP INDEX IX_DANG_KY_GOI_MaHD          ON dbo.DANG_KY_GOI;
DROP INDEX IX_HOA_DON_MaHV_ThoiGianLap  ON dbo.HOA_DON;
DROP INDEX IX_HOI_VIEN_HoTen            ON dbo.HOI_VIEN;
----------------------------------------------------------------------------------------------- */
