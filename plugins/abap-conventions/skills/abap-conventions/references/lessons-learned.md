# Bài học kỹ thuật

Các lỗi dưới đây đã gặp trong thực tế. Đọc trước khi viết/sửa code liên quan và chủ động áp dụng cách xử lý đúng.

## Open SQL & Internal Table

| Chủ đề | Vấn đề | Cách xử lý đúng |
|---|---|---|
| `SELECT INTO TABLE` | Map dữ liệu theo vị trí cột, không theo tên | Thứ tự cột SELECT khớp structure đích, hoặc dùng `INTO CORRESPONDING` |
| `FOR ALL ENTRIES` | Tự động DISTINCT → mất dòng trùng khi cộng tiền | Đưa đủ key vào SELECT list hoặc dùng `JOIN` + `GROUP BY` + `SUM` |
| Thứ tự mệnh đề | New Open SQL báo lỗi khi `INTO` đứng giữa | Đặt `INTO` ở cuối câu SELECT |
| `APPEND` | Ghi đè `sy-tabix` trong vòng `LOOP` | Lưu index trước khi `APPEND` hoặc dùng `LOOP … GROUP BY` |
| `DELETE ADJACENT` | Lấy key distinct bỏ sót key rỗng | Kiểm tra lại key trống sau khi lọc |

## Conversion & dữ liệu

| Chủ đề | Vấn đề | Cách xử lý đúng |
|---|---|---|
| ALPHA conversion | `ALPHA = IN` không pad đúng nếu thiếu `WIDTH`; MATNR không dùng ALPHA | Khai `WIDTH`; MATNR dùng `CONVERSION_EXIT_MATN1_INPUT` |
| COSP / COSS | `WTG` là tiền giao dịch (lẫn VND và USD) | Dùng `WKG` (tiền đối tượng CO) |
| User status | `GET_USER_STATUS` đọc nhầm JCDS | Đọc trực tiếp bảng `JEST` |
| S/4HANA 2025 | AFIH/IFLOT không còn field vị trí; T003OT không tồn tại; ANLU không có BDATU | Dùng `ILOA`; `T003O-BEZ20`; đọc cấu trúc ANLU mới |

## ALV, Excel, Form

| Chủ đề | Vấn đề | Cách xử lý đúng |
|---|---|---|
| Editable ALV | Dữ liệu sửa chưa vào internal table khi Save | Gọi `cl_gui_cfw=>flush` rồi `check_changed_data` trước khi lưu |
| ALV sort | Dùng index dòng sau khi user sort → sai dòng | Dùng `row_id` |
| `lvc_t_styl` | Là SORTED TABLE, `APPEND` gây dump | `INSERT … INTO TABLE` |
| Đọc XLSX | `CL_FDT_XL_SPREADSHEET` không bỏ dòng header | `LOOP … FROM 2` (hoặc dòng data theo template) |
| Template XLSX | Lỗi "Sheet not found" khi template có defined names | Xoá defined names / formula thừa khỏi template |
| Smart Form | Interface không nhận string/itab lồng; date bị format theo user | Interface phẳng, `TABLES` dùng line type `ZST_*`; format ngày ở driver |

## Deploy

| Chủ đề | Vấn đề | Cách xử lý đúng |
|---|---|---|
| Text Elements | Selection text không hiện sau activate program | Activate text pool riêng trong Text Elements |
| SE80 | Editor SE80 luôn trả source của main program | Sửa include qua SE38 bằng tên include |
| Inactive Objects | Select All kéo theo object của người khác | Chỉ chọn đúng object của mình |
