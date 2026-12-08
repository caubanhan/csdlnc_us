/* Đưa CSDL về trạng thái "TRƯỚC": bỏ index của VĐ1/VĐ4/VĐ3/VĐ5, bỏ trigger, xóa bảng tổng hợp, gỡ phân vùng.
   Dùng để đo lặp lại; KHÔNG chạy trên CSDL chung của nhóm. */
SET NOCOUNT ON; SET QUOTED_IDENTIFIER ON;
IF OBJECT_ID(N'dbo.TR_HOA_DON_TongHopDoanhThu', N'TR') IS NOT NULL DROP TRIGGER dbo.TR_HOA_DON_TongHopDoanhThu;
DELETE FROM dbo.TONG_HOP_CHECKIN; DELETE FROM dbo.TONG_HOP_DOANH_THU;
DECLARE @sql NVARCHAR(MAX) = N'';
SELECT @sql += N'DROP INDEX ' + QUOTENAME(i.name) + N' ON ' + QUOTENAME(OBJECT_SCHEMA_NAME(i.object_id)) + N'.' + QUOTENAME(OBJECT_NAME(i.object_id)) + N';' + CHAR(10)
FROM sys.indexes i
WHERE i.name IN (N'IX_DANG_KY_GOI_MaHV_TrangThai_NgayKetThuc', N'IX_NHAT_KY_CHECKIN_Mo_MaHV', N'IX_NHAT_KY_CHECKIN_Mo_MaCN',
                 N'IX_LICH_HEN_PT_MaDK_NgayTap', N'IX_DANG_KY_GOI_MaHD', N'IX_HOA_DON_MaHV_ThoiGianLap', N'IX_HOI_VIEN_HoTen',
                 N'IX_THANH_TOAN_ThoiGianTT_ThanhCong', N'IX_LICH_HEN_PT_HoaHong_NgayTap', N'UX_LICH_HEN_PT_MaPT_NgayTap_Gio');
EXEC (@sql);
IF EXISTS (SELECT 1 FROM sys.indexes i JOIN sys.data_spaces ds ON ds.data_space_id = i.data_space_id
           WHERE i.object_id = OBJECT_ID(N'dbo.NHAT_KY_CHECKIN') AND i.index_id = 1 AND ds.type = 'PS')
    CREATE UNIQUE CLUSTERED INDEX PK_NHAT_KY_CHECKIN ON dbo.NHAT_KY_CHECKIN (ThoiGianVao, MaCheckIn) WITH (DROP_EXISTING = ON) ON [PRIMARY];
ELSE
    ALTER INDEX PK_NHAT_KY_CHECKIN ON dbo.NHAT_KY_CHECKIN REBUILD;     -- cùng điều kiện dồn trang với bản phân vùng
UPDATE STATISTICS dbo.NHAT_KY_CHECKIN WITH FULLSCAN;
-- Đưa dữ liệu về như lúc nạp: các phép đo ghi dữ liệu đều đã ROLLBACK nên không cần khôi phục thêm.
