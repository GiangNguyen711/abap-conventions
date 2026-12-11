# Chuẩn viết code

Mức độ: **ERROR** phải sửa trước khi deploy · **WARNING** sửa trừ khi có lý do ghi trong comment · **INFO** khuyến nghị.
Mã quy tắc dùng chung cho linter (`scripts/abap-lint.ps1`), lệnh `/abap-review` và agent `abap-reviewer`.

## 1. Modern ABAP (7.40+) thay cho cú pháp cổ điển (MOD)

| Mã | Mức | Không dùng (Classical) | Dùng (Modern) |
|---|---|---|---|
| MOD-01 | INFO | `DATA: lv_x TYPE i. lv_x = 1.` | `DATA(lv_x) = 1.` |
| MOD-02 | WARNING | `MOVE-CORRESPONDING ls_a TO ls_b.` | `ls_b = CORRESPONDING #( ls_a ).` |
| MOD-03 | INFO | `READ TABLE lt_x INTO ls_x WITH KEY …` | `DATA(ls_x) = lt_x[ key = … ].` + `TRY/CATCH cx_sy_itab_line_not_found` (hoặc `VALUE #( lt_x[ … ] OPTIONAL )`) |
| MOD-04 | INFO | `LOOP … APPEND …` để gom dữ liệu | `VALUE #( FOR … )`, `REDUCE`, `FILTER` |
| MOD-05 | WARNING | `CONCATENATE a b INTO c.` | `DATA(c) = |{ a } { b }|.` |
| MOD-06 | WARNING | `SELECT … INTO TABLE itab.` (INTO ở giữa, không `@`) | `SELECT … FROM … WHERE … INTO TABLE @DATA(lt_x).` (INTO đặt cuối) |
| MOD-07 | INFO | Internal table không key | `SORTED` / `HASHED TABLE … WITH UNIQUE KEY …` |
| MOD-08 | WARNING | `REGEX` (POSIX) | `PCRE` (hỗ trợ `\s`, `*?`) |
| MOD-09 | WARNING | `MOVE`, `COMPUTE`, `ADD … TO`, `REFRESH`, `DESCRIBE TABLE … LINES`, `CREATE OBJECT`, `CALL METHOD` tĩnh | `=`, `+=`, `CLEAR`, `lines( )`, `NEW #( )`, gọi functional |

## 2. Format & Clean ABAP (FMT)

| Mã | Mức | Quy tắc |
|---|---|---|
| FMT-01 | ERROR | Keyword ABAP **VIẾT HOA**; tên biến/field viết thường; code đã Pretty Print (indent 2 space). |
| FMT-02 | WARNING | Mọi file có header chuẩn (Description, Author, Created on, Object type, Change log). |
| FMT-03 | ERROR | Tên object ghi trong header phải trùng tên file/object. |
| FMT-04 | INFO | Một câu lệnh một dòng; method/FORM ngắn, làm một việc. Dòng ≤ 120 ký tự. |
| FMT-05 | WARNING | Comment **tiếng Việt** giải thích **tại sao**, không mô tả lại điều code đã thể hiện (cấm kiểu `" tăng biến i lên 1`). |
| FMT-06 | WARNING | Không `EXIT`, `CHECK` trong method (trừ trong loop) → dùng `RETURN`. |

## 3. Open SQL (SQL)

| Mã | Mức | Quy tắc |
|---|---|---|
| SQL-01 | ERROR | Cấm `SELECT *`, `SELECT SINGLE *` → liệt kê cột (đọc thừa cột, chậm trên HANA). |
| SQL-02 | ERROR | Cấm `SELECT` bên trong `LOOP`/`DO`/`WHILE` → gom key, `FOR ALL ENTRIES` / `JOIN`, đọc trước vào `HASHED TABLE`. |
| SQL-03 | ERROR | `FOR ALL ENTRIES` phải có guard bảng rỗng (`IF lt_x IS NOT INITIAL`) và đưa đủ key vào SELECT list (FAE tự DISTINCT → mất dòng trùng khi cộng tiền). |
| SQL-04 | ERROR | Cấm `SELECT SINGLE … ORDER BY` (không hợp lệ) → `SELECT … ORDER BY … INTO … UP TO 1 ROWS`. |
| SQL-05 | WARNING | `INTO` đặt cuối câu SELECT (New Open SQL báo lỗi khi INTO đứng giữa). |
| SQL-06 | WARNING | `SELECT … INTO TABLE` map theo **vị trí cột**: thứ tự cột SELECT khớp structure đích, hoặc dùng `INTO CORRESPONDING FIELDS OF`. |
| SQL-07 | ERROR | Không `EXEC SQL`, không `UPDATE/INSERT/MODIFY/DELETE` trực tiếp bảng chuẩn SAP. |
| SQL-08 | WARNING | Ghi bảng Z dùng lock object `EZ…` end-to-end khi có thể ghi đồng thời (self-review checklist). |

## 4. Xử lý lỗi (ERR)

| Mã | Mức | Quy tắc |
|---|---|---|
| ERR-01 | ERROR | Không `CATCH cx_root` rồi bỏ qua → catch exception cụ thể và báo lỗi. |
| ERR-02 | WARNING | `CATCH` rỗng (không xử lý, không có pragma `##NO_HANDLER` kèm lý do). |
| ERR-03 | WARNING | Dùng class-based exception (`TRY…CATCH cx_*`); trong FORM ghi lỗi vào `gv_err_msg` hoặc `MESSAGE`, caller kiểm tra sau `PERFORM`. |
| ERR-04 | WARNING | Kiểm tra `sy-subrc` / `IS ASSIGNED` / `line_exists( )` sau `SELECT SINGLE`, `READ TABLE`, `AUTHORITY-CHECK`, `CALL FUNCTION … EXCEPTIONS`. |

## 5. Các điều cấm (anti-patterns)

| # | Cấm | Mã | Lý do / thay thế |
|---|---|---|---|
| 1 | `SELECT *`, `SELECT SINGLE *` | SQL-01 | Liệt kê cột |
| 2 | `SELECT` bên trong `LOOP` | SQL-02 | Gom key, FAE / JOIN, HASHED TABLE |
| 3 | Statement `TABLES`, `HEADER LINE` | OBS-01 | Cú pháp legacy (ngoại lệ: `TABLES sscrfields` cho function key selection screen) |
| 4 | `CATCH cx_root` rồi bỏ qua | ERR-01 | Catch exception cụ thể |
| 5 | Keyword viết thường | FMT-01 | Sai chuẩn format |
| 6 | Sửa / extend domain, data element chuẩn SAP | CC-01 | Clean Core → cắt giá trị cho vừa field chuẩn hoặc dùng field khác |
| 7 | Program thiếu prefix `ZPG_`; include sai folder | NAM-01, STR-05 | Naming convention |
| 8 | File `.prog.abap`, `.clas.xml` (abapGit) | FILE-01 | Chỉ `.abap` đơn giản |
| 9 | `SELECT SINGLE … ORDER BY` | SQL-04 | `SELECT … ORDER BY … UP TO 1 ROWS` |
| 10 | Code không có unit test (mục tiêu) | UT-01 | Bổ sung include `_UT` cho logic tính toán |

Ngoài ra: không dịch thuật ngữ SAP sang tiếng Việt; không gộp nhiều program vào một folder.

## 6. Cấu trúc (STR) — xem `structure.md`

| Mã | Mức | Quy tắc |
|---|---|---|
| STR-01 | WARNING | Main program chỉ chứa `REPORT`, `INCLUDE`, event và `PERFORM`. |
| STR-02 | WARNING | Khai báo global (`DATA`, `TYPES`, `CONSTANTS`, selection screen) nằm trong TOP, không nằm trong F01/Main. |
| STR-03 | WARNING | `FORM` nằm trong F01, không nằm trong TOP/Main. |
| STR-04 | WARNING | Local class chỉ dùng cho event handler ALV (method `FOR EVENT`) hoặc test class `FOR TESTING`. |
| STR-05 | ERROR | Include nằm cùng folder với program của nó; main program nằm trong folder trùng tên. |
| STR-06 | ERROR | `FORM` không dùng `TABLES`; tham số FORM không khai `TYPE c LENGTH n`. |

## 7. Bảo mật & an toàn

| Mã | Mức | Quy tắc |
|---|---|---|
| SEC-01 | ERROR | Không hardcode user/client (`sy-uname = '…'`), password, token. |
| SEC-02 | ERROR | Không `BREAK-POINT`, `BREAK <user>`, `CALL 'SYSTEM'`; không macro `DEFINE`, `OCCURS`, `ON CHANGE OF`. |
| SEC-03 | ERROR | `CALL TRANSACTION` phải `WITH AUTHORITY-CHECK`; report kiểm tra quyền đúng auth object/field ở `AT SELECTION-SCREEN`. |
| SEC-04 | WARNING | Không hardcode giá trị nghiệp vụ → `CONSTANTS`, domain value hoặc bảng customizing. |

## 8. Tên (NAM) — xem `naming.md`

| Mã | Mức | Quy tắc |
|---|---|---|
| NAM-01 | ERROR | Tên object (program, include, class, FM, function group, DDIC) sai pattern. |
| NAM-02 | ERROR/WARNING | Biến thiếu prefix (ERROR) / sai phạm vi hoặc sai loại (WARNING). |
| NAM-03 | ERROR | Constant không theo `c_` / `co_`. |
| NAM-04 | WARNING | Type không theo `ty_`/`gty_`/`tt_`/`gtt_`. |
| NAM-05 | WARNING | Tham số method/FORM không theo `i?_`/`e?_`/`c?_`/`r?_`. |
| NAM-06 | WARNING | Selection screen không theo `p_`/`s_`/`rb_`/`cb_`. |
| NAM-07 | ERROR | Tên vượt độ dài DDIC (table/lock 16, auth/number range 10, message class 20). |
| NAM-08 | WARNING | Tên chung chung: `lv_data`, `lt_temp`, `ls_struct`, `lt_tab`... |
| NAM-09 | INFO | Module trong tên không thuộc danh sách module của dự án. |
