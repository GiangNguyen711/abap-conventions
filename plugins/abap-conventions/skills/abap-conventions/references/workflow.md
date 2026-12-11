# Quy trình làm việc

Mỗi yêu cầu phát triển đi qua 9 bước. **Bước 1–3 bắt buộc trình bày cho người giao việc trước khi code**;
bước 5–6 là cổng chất lượng trước khi đưa code lên hệ thống DEV.

| Bước | Hoạt động | Nội dung chính | Đầu ra |
|---|---|---|---|
| 1 | Đọc & phân tích FS | Cross-check từng dòng FS; xác định input/output, bảng, phân quyền; flag mâu thuẫn (độ dài field, tên bảng sai, auth object sai); hỏi lại khi mơ hồ, không đoán. | Danh sách câu hỏi / điểm lệch FS |
| 2 | Xác định artifact & tên | Classical Report 3 file (mặc định) hay Global Class/CDS; đặt tên theo `naming.md`; đếm độ dài tên DDIC. | Tên program, include, DDIC |
| 3 | Thiết kế kỹ thuật | Luồng dữ liệu (DB → xử lý → ALV/Excel/Form); danh sách file `.abap` + đường dẫn folder; đề xuất 2–3 phương án nếu có lựa chọn. | Thiết kế được duyệt |
| 4 | Coding | Tạo folder → TOP → F01 → Main; header chuẩn; Modern ABAP trong FORM; comment "tại sao". | File `.abap` trong folder |
| 5 | Self-review checklist | Xem mục 1 bên dưới. | Code sạch lỗi cơ bản |
| 6 | FS-driven audit | Bảng đối chiếu từng requirement FS → vị trí code (FORM/dòng); ghi rõ mục chưa làm hoặc làm khác FS và lý do. | Bảng audit FS ↔ code |
| 7 | Deploy lên hệ thống DEV | DDIC trước (SE11) → include TOP → F01 → Main (SE38); syntax check; activate chỉ object của mình; activate riêng text elements. | Object active, gán TR |
| 8 | Kiểm thử | Chạy ABAP Unit (nếu có `_UT`); test với dữ liệu thật theo test case FS; đối chiếu số liệu với tcode chuẩn (CJI3, CKM3, SE16…). | Kết quả test |
| 9 | Viết TS | TS .docx theo template của dự án, nội dung đọc trực tiếp từ source đã active trên hệ thống (không dựa vào comment); tên file theo quy ước đặt tên tài liệu của dự án. | Tài liệu TS |

## 1. Self-review checklist (bước 5)

- [ ] Không `SELECT` trong `LOOP`; không `SELECT *`; FAE có guard bảng rỗng và đủ key.
- [ ] Authorization đúng auth object / field theo FS, kiểm tra ở `AT SELECTION-SCREEN`.
- [ ] Độ dài field đúng (TDLINE 132, MATNR 40…); không cắt dữ liệu ngầm.
- [ ] Lock end-to-end khi ghi dữ liệu (ENQUEUE → ghi → DEQUEUE, kể cả nhánh lỗi).
- [ ] Không vi phạm anti-patterns (`coding-rules.md` mục 5).
- [ ] Header chuẩn ở mọi file, tên trong header đúng tên file.
- [ ] Không có field selection screen ngoài FS.
- [ ] Đã đọc `lessons-learned.md` cho các chủ đề liên quan (FAE, ALPHA, ALV editable, XLSX, Smart Form).
- [ ] Linter `/abap-review` không còn ERROR.

## 2. FS-driven audit (bước 6) — mẫu bảng

| # | Requirement FS (mục/dòng) | Vị trí code (file / FORM / dòng) | Trạng thái | Ghi chú / lý do khác FS |
|---|---|---|---|---|
| 1 | 3.2 – Lọc theo plant | `ZIN_MMR01_F01` / `get_data` / 120 | Đã làm | |
| 2 | 3.5 – Cột giá trị USD | — | Chưa làm | Chờ tư vấn xác nhận tỷ giá |

Trạng thái: `Đã làm` / `Làm khác FS` / `Chưa làm`. Mọi dòng `Làm khác FS` hoặc `Chưa làm` phải có lý do.

## 3. Thứ tự deploy & activate trên hệ thống DEV

1. Tạo và activate DDIC trước: Domain → Data Element → Structure / Table → Lock Object (SE11). Field CURR/QUAN phải khai reference field.
2. Tạo program ở SE38 (type Executable), sau đó tạo các include (type Include) với đúng tên.
3. Paste code theo thứ tự TOP → F01 → Main, save (inactive) cả bộ.
4. Syntax check main program; khi TOP và F01 phụ thuộc hai chiều thì activate một lần cho cả bộ.
5. Trong popup Inactive Objects **chỉ chọn object của mình** — không dùng Select All.
6. Activate riêng Text Elements (Selection Texts / Text Symbols), nếu không màn hình vẫn hiện tên kỹ thuật.
7. Gán Transport Request; object đã nằm trong request người khác thì tạo task trong request đó.

Activation trên SAP là bước xác nhận cuối, **không phải cách tìm lỗi**. Mỗi lỗi syntax phát hiện sau khi deploy tốn
một vòng sửa – deploy – activate dài hơn nhiều so với review ở local.
