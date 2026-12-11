# Templates

Thay `<...>` bằng giá trị thật. Không biết tên developer → để `<Author>` và nhắc người dùng điền.
Ví dụ dùng short code `ZMMR05` với dạng include `ZIN_PG_`. Nếu đội chốt dạng `ZIN_<code>_` thì đổi tương ứng (vd `ZIN_MMR05_TOP`).

## 1. Folder & file

```
ZPG_MMR05/
├── ZPG_MMR05.abap            ← Main
├── ZIN_PG_MMR05_TOP.abap     ← TOP
├── ZIN_PG_MMR05_F01.abap     ← F01
└── ZIN_PG_MMR05_UT.abap      ← Unit test (nếu có logic tính toán)
```
Thứ tự tạo: TOP → F01 → (UT) → Main.

## 2. Main — `ZPG_MMR05.abap`

```abap
*&---------------------------------------------------------------------*
*& Report / Include / Class : ZPG_MMR05
*& Description              : <Mô tả ngắn bằng tiếng Việt>
*& Author                   : <Author>
*& Created on               : YYYY-MM-DD
*& Object type              : Executable Program
*&---------------------------------------------------------------------*
*& Change log:
*&   YYYY-MM-DD  <Author>  Initial version
*&---------------------------------------------------------------------*
REPORT zpg_mmr05 NO STANDARD PAGE HEADING.

INCLUDE zin_pg_mmr05_top.    " Khai báo global + Selection Screen
INCLUDE zin_pg_mmr05_f01.    " Forms / Subroutines

INITIALIZATION.
  PERFORM init_screen.

AT SELECTION-SCREEN.
  PERFORM validate_input.

START-OF-SELECTION.
  PERFORM get_data.
  PERFORM process_data.

END-OF-SELECTION.
  PERFORM display_output.
```

## 3. TOP — `ZIN_PG_MMR05_TOP.abap`

```abap
*&---------------------------------------------------------------------*
*& Report / Include / Class : ZIN_PG_MMR05_TOP
*& Description              : Khai báo global và selection screen cho ZPG_MMR05
*& Author                   : <Author>
*& Created on               : YYYY-MM-DD
*& Object type              : Include
*&---------------------------------------------------------------------*
*& Change log:
*&   YYYY-MM-DD  <Author>  Initial version
*&---------------------------------------------------------------------*

TYPES: BEGIN OF ty_output,
         pspnr   TYPE ps_posnr,
         posid   TYPE ps_posid,
         post1   TYPE ps_post1,
         wtges   TYPE bp_wpl,
         twaer   TYPE twaer,
       END OF ty_output,
       tt_output TYPE STANDARD TABLE OF ty_output WITH EMPTY KEY.

CONSTANTS: c_actvt_display TYPE activ_auth VALUE '03'.

DATA: gs_output  TYPE ty_output,     " work area tham chiếu cho SELECT-OPTIONS
      gt_output  TYPE tt_output,
      gv_err_msg TYPE string.

SELECTION-SCREEN BEGIN OF BLOCK b1 WITH FRAME TITLE TEXT-b01.
  PARAMETERS:     p_bukrs TYPE bukrs.
  SELECT-OPTIONS: s_posid FOR gs_output-posid.
SELECTION-SCREEN END OF BLOCK b1.
```

## 4. F01 — `ZIN_PG_MMR05_F01.abap`

```abap
*&---------------------------------------------------------------------*
*& Report / Include / Class : ZIN_PG_MMR05_F01
*& Description              : Xử lý dữ liệu cho ZPG_MMR05
*& Author                   : <Author>
*& Created on               : YYYY-MM-DD
*& Object type              : Include
*&---------------------------------------------------------------------*
*& Change log:
*&   YYYY-MM-DD  <Author>  Initial version
*&---------------------------------------------------------------------*

FORM init_screen.
  " Giá trị mặc định theo FS
ENDFORM.

FORM validate_input.
  " Kiểm tra ở AT SELECTION-SCREEN để lỗi hiện ở status bar và giữ màn hình
  IF p_bukrs IS INITIAL.
    MESSAGE e001(zmm_msg).
  ENDIF.

  AUTHORITY-CHECK OBJECT 'F_BKPF_BUK'
    ID 'BUKRS' FIELD p_bukrs
    ID 'ACTVT' FIELD c_actvt_display.
  IF sy-subrc <> 0.
    MESSAGE e002(zmm_msg) WITH p_bukrs.
  ENDIF.
ENDFORM.

FORM get_data.
  SELECT prps~pspnr, prps~posid, prps~post1
    FROM prps
    WHERE prps~pbukr = @p_bukrs
      AND prps~posid IN @s_posid
    INTO CORRESPONDING FIELDS OF TABLE @gt_output.

  IF gt_output IS INITIAL.
    gv_err_msg = TEXT-e01.
  ENDIF.
ENDFORM.

FORM process_data.
  " Logic nghiệp vụ: dùng VALUE / REDUCE / table expression thay cho LOOP + APPEND
ENDFORM.

FORM display_output.
  IF gv_err_msg IS NOT INITIAL.
    MESSAGE gv_err_msg TYPE 'S' DISPLAY LIKE 'E'.
    RETURN.
  ENDIF.

  TRY.
      cl_salv_table=>factory( IMPORTING r_salv_table = DATA(lo_alv)
                              CHANGING  t_table      = gt_output ).
      lo_alv->get_functions( )->set_all( abap_true ).
      lo_alv->get_columns( )->set_optimize( abap_true ).
      lo_alv->display( ).
    CATCH cx_salv_msg INTO DATA(lo_salv_error).
      MESSAGE lo_salv_error TYPE 'S' DISPLAY LIKE 'E'.
  ENDTRY.
ENDFORM.

FORM get_fsv_balance USING    iv_gjahr  TYPE gjahr
                              it_keys   TYPE tt_output
                     CHANGING ct_output TYPE tt_output.
  " Tham số FORM: USING iv_/it_, CHANGING cv_/ct_; không dùng TABLES, không TYPE c LENGTH n
ENDFORM.
```

## 5. Local class cho event handler ALV (ngoại lệ duy nhất)

Definition trong TOP, implementation trong F01; method chỉ gọi lại FORM.

```abap
" TOP
CLASS lcl_event_handler DEFINITION FINAL.
  PUBLIC SECTION.
    CLASS-METHODS on_double_click FOR EVENT double_click OF cl_salv_events_table
      IMPORTING row column.
ENDCLASS.

" F01
CLASS lcl_event_handler IMPLEMENTATION.
  METHOD on_double_click.
    PERFORM handle_drilldown USING row column.
  ENDMETHOD.
ENDCLASS.
```

## 6. Selection screen có nút tải template (toolbar)

```abap
" TOP
TABLES sscrfields.   " Bắt buộc cho FUNCTION KEY — ngoại lệ của lệnh cấm TABLES

SELECTION-SCREEN FUNCTION KEY 1.

PARAMETERS: p_file TYPE string LOWER CASE.   " Không OBLIGATORY: sẽ chặn cả nút template

" F01
FORM init_screen.
  sscrfields-functxt_01 = VALUE smp_dyntxt( icon_id   = icon_xls
                                            icon_text = TEXT-t01 ).
ENDFORM.

FORM validate_input.
  CASE sscrfields-ucomm.
    WHEN 'FC01'.
      PERFORM download_template.
    WHEN 'ONLI'.
      " Kiểm tra bắt buộc thủ công vì không dùng OBLIGATORY
      IF p_file IS INITIAL.
        MESSAGE e003(zmm_msg).
      ENDIF.
  ENDCASE.
ENDFORM.
```

## 7. Unit test — `ZIN_PG_MMR05_UT.abap`

Include vào main sau F01 (`INCLUDE zin_pg_mmr05_ut.`). Test cho FORM tính toán: tách phần tính thành FORM có tham số
`USING`/`CHANGING` để gọi được từ test.

```abap
CLASS ltc_calc DEFINITION FINAL FOR TESTING
  DURATION SHORT RISK LEVEL HARMLESS.
  PRIVATE SECTION.
    METHODS net_amount_is_plan_minus_actual FOR TESTING.
ENDCLASS.

CLASS ltc_calc IMPLEMENTATION.
  METHOD net_amount_is_plan_minus_actual.
    DATA lv_net TYPE bp_wpl.
    PERFORM calc_net_amount USING 1000 300 CHANGING lv_net.
    cl_abap_unit_assert=>assert_equals( exp = 700 act = lv_net ).
  ENDMETHOD.
ENDCLASS.
```
