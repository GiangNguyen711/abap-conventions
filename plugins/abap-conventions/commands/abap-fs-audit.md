---
description: Lập bảng FS-driven audit (đối chiếu từng requirement FS với vị trí trong code) trước khi deploy
argument-hint: "<folder program, vd ZPG_MMR01> [đường dẫn file FS]"
---

Thực hiện **bước 6 — FS-driven audit** (`references/workflow.md`, phần FS-driven audit) cho: `$ARGUMENTS`

1. Xác định file FS: theo đường dẫn được đưa, hoặc tìm trong folder `FS/` theo short code (vd program `ZPG_MMR01` → short code `ZMMR01`). Không tìm thấy → hỏi người dùng.
2. Đọc FS (dùng skill đọc docx/xlsx/pdf phù hợp) và tách thành danh sách requirement có đánh số theo mục/dòng của FS: selection screen, logic lấy dữ liệu, công thức tính, layout output, phân quyền, thông báo lỗi.
3. Đọc toàn bộ file `.abap` trong folder program. Với mỗi requirement, tìm vị trí code tương ứng (file / FORM / dòng).
4. Xuất bảng:

| # | Requirement FS (mục/dòng) | Vị trí code (file / FORM / dòng) | Trạng thái | Ghi chú / lý do khác FS |
|---|---|---|---|---|

   Trạng thái: `Đã làm` / `Làm khác FS` / `Chưa làm`. Mọi dòng `Làm khác FS` hoặc `Chưa làm` phải có lý do.
5. Liệt kê riêng: field/chức năng có trong code nhưng **không có trong FS** (vi phạm "không tự thêm field ngoài FS").
6. Kết luận: số requirement đã làm / tổng; các điểm cần tư vấn chức năng xác nhận.

Không sửa code trong lệnh này. Trích dẫn đúng nguyên văn số mục FS; không suy diễn requirement không có trong FS.
