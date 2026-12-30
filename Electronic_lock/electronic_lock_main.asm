# ==============================================================================
# DU AN: KHOA DIEN TU (ELECTRONIC LOCK) - RISC-V (RARS Digital Lab Sim)
# Phien ban dung NGAT NGOAI (Interrupt-driven) - khong polling MMIO, khong lag!
# ==============================================================================
# Mo ta:
#   - Mat khau mac dinh: 1234 (do dai n >= 4, toi da 32 chu so).
#   - Mo khoa: Nhap cac phim so (0-9) -> nhan 'f' de xac nhan.
#       + Dung: LED hien thi "On" (reset so lan sai).
#       + Sai : LED hien thi "OF". Sai >= MAX_FAIL lan -> khoa 60 giay (dem nguoc).
#   - Doi mat khau: Nhan 'a' (LED hien "C1") -> nhap MK cu -> nhan 'f'.
#       + Dung MK cu: LED hien "C2" -> nhap MK moi (>= 4 so) -> nhan 'f' de luu.
#       + Sai MK cu : LED hien "OF", quay ve che do cho mo khoa.
#       + MK moi < 4 so: LED hien "Er", yeu cau nhap lai MK moi.
#   - Phim 'c': Xoa du lieu dang nhap / Huy doi mat khau, quay ve trang thai cho.
#

# --- Dia chi MMIO cua Digital Lab Sim ---
.eqv SEVENSEG_RIGHT     0xFFFF0010      # LED 7 doan phai
.eqv SEVENSEG_LEFT      0xFFFF0011      # LED 7 doan trai
.eqv KEY_ROW_ADDR       0xFFFF0012      # Chon hang & bit 7 (0x80) bat ngat
.eqv KEY_DATA_ADDR      0xFFFF0014      # Doc ma phim (scan code)

# --- Hang so cau hinh ---
.eqv MIN_PASS_LEN       4               # Do dai mat khau toi thieu
.eqv MAX_PASS_LEN       32              # Do dai mat khau toi da
.eqv MAX_FAIL           3               # So lan sai toi da truoc khi treo (doi thanh 4 neu hieu > 3)
.eqv LOCK_DURATION_MS   60000           # Thoi gian khoa: 1 phut = 60,000 ms

# --- Trang thai FSM ---
.eqv STATE_UNLOCK       0               # Cho nhap mat khau mo khoa
.eqv STATE_CHANGE_OLD   1               # Nhap mat khau cu de doi mat khau
.eqv STATE_CHANGE_NEW   2               # Nhap mat khau moi

# --- Ma phim chuc nang ---
.eqv KEY_A              10              # Phim 'a': Doi mat khau
.eqv KEY_C              12              # Phim 'c': Xoa / Huy thao tac
.eqv KEY_F              15              # Phim 'f': Xac nhan (Enter)

# --- Ma LED 7 doan cho cac ky tu dac biet ---
.eqv SEG_BLANK          0x00            # Tat LED
.eqv SEG_DASH           0x40            # '-'
.eqv SEG_O              0x3F            # 'O'
.eqv SEG_n              0x54            # 'n' (hoac 0x37 cho 'N' hoa)
.eqv SEG_F              0x71            # 'F'
.eqv SEG_C              0x39            # 'C'
.eqv SEG_E              0x79            # 'E'
.eqv SEG_r              0x50            # 'r'

# ==============================================================================
# VUNG DU LIEU (.data) - Dat cac .word truoc de dam bao can chinh 4-byte
# ==============================================================================
.data
pass_len:       .word 4                 # Do dai mat khau hien tai (mac dinh 4)
input_len:      .word 0                 # So chu so nguoi dung da nhap
fail_count:     .word 0                 # Dem so lan nhap sai lien tiep
state:          .word 0                 # Trang thai hien tai cua FSM
pending_key:    .word -1                # Phim nhan duoc tu ngat (-1 = chua co phim)

# Mat khau mac dinh: 1, 2, 3, 4 (du tru them 28 byte -> tong 32 byte)
password:       .byte 1, 2, 3, 4
                .space 28

# Bo dem luu cac chu so nguoi dung dang nhap
input_buf:      .space 32

# Bang ma LED 7 doan cho cac chu so 0..9
seg_digits:     .byte 0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07, 0x7F, 0x6F

# Bang anh xa scan code (0xFFFF0014) -> gia tri phim 0..15 (chi so mang la gia tri phim)
key_codes:      .byte 0x11, 0x21, 0x41, 0x81    # Hang 1: 0, 1, 2, 3
                .byte 0x12, 0x22, 0x42, 0x82    # Hang 2: 4, 5, 6, 7
                .byte 0x14, 0x24, 0x44, 0x84    # Hang 3: 8, 9, a, b
                .byte 0x18, 0x28, 0x48, 0x88    # Hang 4: c, d, e, f

# ==============================================================================
# CHUONG TRINH CHINH (.text)
# ==============================================================================
.text
.globl main

main:
    # 1. Cai dat trinh xu ly ngat (Interrupt Handler)
    la      t0, kbd_handler
    csrrw   zero, utvec, t0             # utvec = dia chi kbd_handler

    li      t1, 0x100                   # Bat User External Interrupt (UEIE, bit 8)
    csrrs   zero, uie, t1

    csrrsi  zero, ustatus, 0x1          # Bat ngat toan cuc (UIE, bit 0)

    # 2. Bat ngat cho ban phim Digital Lab Sim (ghi 0x80 vao 0xFFFF0012)
    li      t0, KEY_ROW_ADDR
    li      t1, 0x80
    sb      t1, 0(t0)

    # 3. Khoi tao man hinh LED hien thi "--"
    li      a0, SEG_DASH
    li      a1, SEG_DASH
    jal     ra, display_leds

main_loop:
    # Cho phim tu bien pending_key (KHONG polling MMIO -> RARS chay cuc muot)
    jal     ra, wait_for_key
    mv      s0, a0                      # s0 = phim vua nhan (0..15)

    # Kiem tra phim 'c' (Cancel / Clear): luon reset ve STATE_UNLOCK
    li      t0, KEY_C
    beq     s0, t0, handle_cancel

    # Kiem tra trang thai hien tai cua FSM
    la      t0, state
    lw      t1, 0(t0)

    li      t2, STATE_UNLOCK
    beq     t1, t2, state_unlock_handler

    li      t2, STATE_CHANGE_OLD
    beq     t1, t2, state_change_old_handler

    li      t2, STATE_CHANGE_NEW
    beq     t1, t2, state_change_new_handler

    j       main_loop

# ------------------------------------------------------------------------------
# XU LY PHIM 'c' (Xoa buffer va quay ve trang thai cho)
# ------------------------------------------------------------------------------
handle_cancel:
    jal     ra, clear_input
    la      t0, state
    li      t1, STATE_UNLOCK
    sw      t1, 0(t0)
    li      a0, SEG_DASH
    li      a1, SEG_DASH
    jal     ra, display_leds
    j       main_loop

# ------------------------------------------------------------------------------
# TRANG THAI 0: STATE_UNLOCK (Cho nhap mat khau mo khoa)
# ------------------------------------------------------------------------------
state_unlock_handler:
    # Neu nhan 'a' -> chuyen sang che do doi mat khau (STATE_CHANGE_OLD)
    li      t0, KEY_A
    beq     s0, t0, enter_change_mode
    
    # Neu nhan 'f' -> xac nhan mat khau mo khoa
    li      t0, KEY_F
    beq     s0, t0, unlock_submit

    # Neu nhan phim so (0..9) -> luu vao input_buf
    li      t0, 10
    blt     s0, t0, append_digit_common

    # Cac phim khac (b, d, e) -> bo qua
    j       main_loop

enter_change_mode:
    jal     ra, clear_input
    la      t0, state
    li      t1, STATE_CHANGE_OLD
    sw      t1, 0(t0)

    # Hien thi "C1" (yeu cau nhap mat khau cu)
    li      a0, SEG_C
    li      a1, 0x06                    # So '1'
    jal     ra, display_leds
    j       main_loop

unlock_submit:
    jal     ra, compare_password        # a0 = 1 neu dung, 0 neu sai
    beqz    a0, unlock_wrong

    # --- Mat khau DUNG ---
    jal     ra, clear_input
    la      t0, fail_count
    sw      zero, 0(t0)                 # Reset so lan sai ve 0

    # Hien thi "On"
    li      a0, SEG_O
    li      a1, SEG_n
    jal     ra, display_leds
    j       main_loop

unlock_wrong:
    # --- Mat khau SAI ---
    jal     ra, clear_input

    # Hien thi "OF"
    li      a0, SEG_O
    li      a1, SEG_F
    jal     ra, display_leds

    # Tang fail_count
    la      t0, fail_count
    lw      t1, 0(t0)
    addi    t1, t1, 1
    sw      t1, 0(t0)

    # Kiem tra neu sai qua so lan cho phep -> treo khoa 1 phut
    li      t2, MAX_FAIL
    blt     t1, t2, main_loop           # Chua du nguong -> cho nhap tiep

    # Cho 500ms de nguoi dung kip thay "OF" truoc khi bat dau dem nguoc 60s
    li      a0, 500
    li      a7, 32
    ecall

    jal     ra, lock_system_60s

    # Het 1 phut: reset fail_count va hien thi "--"
    la      t0, fail_count
    sw      zero, 0(t0)
    li      a0, SEG_DASH
    li      a1, SEG_DASH
    jal     ra, display_leds
    j       main_loop

# ------------------------------------------------------------------------------
# TRANG THAI 1: STATE_CHANGE_OLD (Xac thuc mat khau cu)
# ------------------------------------------------------------------------------
state_change_old_handler:
    # Neu nhan 'f' -> kiem tra mat khau cu
    li      t0, KEY_F
    beq     s0, t0, change_old_submit

    # Neu nhan phim so (0..9) -> luu vao input_buf
    li      t0, 10
    blt     s0, t0, append_digit_common

    j       main_loop

change_old_submit:
    jal     ra, compare_password        # a0 = 1 neu dung, 0 neu sai
    beqz    a0, change_old_wrong

    # Dung mat khau cu -> chuyen sang nhap mat khau moi
    jal     ra, clear_input
    la      t0, state
    li      t1, STATE_CHANGE_NEW
    sw      t1, 0(t0)

    # Hien thi "C2" (yeu cau nhap mat khau moi)
    li      a0, SEG_C
    li      a1, 0x5B                    # So '2'
    jal     ra, display_leds
    j       main_loop

change_old_wrong:
    # Sai mat khau cu -> bao "OF" va quay ve STATE_UNLOCK
    jal     ra, clear_input
    la      t0, state
    li      t1, STATE_UNLOCK
    sw      t1, 0(t0)

    li      a0, SEG_O
    li      a1, SEG_F
    jal     ra, display_leds
    j       main_loop

# ------------------------------------------------------------------------------
# TRANG THAI 2: STATE_CHANGE_NEW (Nhap va luu mat khau moi)
# ------------------------------------------------------------------------------
state_change_new_handler:
    # Neu nhan 'f' -> kiem tra do dai >= 4 va luu mat khau moi
    li      t0, KEY_F
    beq     s0, t0, change_new_submit

    # Neu nhan phim so (0..9) -> luu vao input_buf
    li      t0, 10
    blt     s0, t0, append_digit_common

    j       main_loop

change_new_submit:
    # Kiem tra do dai mat khau moi phai >= MIN_PASS_LEN (4)
    la      t0, input_len
    lw      t1, 0(t0)
    li      t2, MIN_PASS_LEN
    blt     t1, t2, change_new_too_short
    

    # Luu de mat khau moi vao bo nho va reset so lan nhap sai
    jal     ra, save_new_password
    jal     ra, clear_input
    la      t0, fail_count
    sw      zero, 0(t0)                 # Reset fail_count = 0 sau khi doi MK thanh cong

    # Quay ve STATE_UNLOCK va hien thi "On" bao thanh cong
    la      t0, state
    li      t1, STATE_UNLOCK
    sw      t1, 0(t0)

    li      a0, SEG_O
    li      a1, SEG_n
    jal     ra, display_leds
    j       main_loop
     
    
change_new_too_short:
    # Mat khau moi < 4 chu so -> hien thi "Er" va cho nhap lai
    jal     ra, clear_input
    li      a0, SEG_E
    li      a1, SEG_r
    jal     ra, display_leds
    j       main_loop

# ------------------------------------------------------------------------------
# XU LY CHUNG: Them 1 chu so (s0 = 0..9) vao input_buf va hien thi len LED
# ------------------------------------------------------------------------------
append_digit_common:
    mv      a0, s0
    jal     ra, push_input_digit

    # Hien thi '-' o LED trai va chu so vua nhap o LED phai
    la      t0, seg_digits
    add     t0, t0, s0
    lbu     a1, 0(t0)                   # Ma 7 doan cua chu so vua nhap
    li      a0, SEG_DASH                # LED trai hien '-'
    jal     ra, display_leds
    j       main_loop
    
# ------------------------------------------------------------------------------
# push_input_digit: Luu 1 chu so (a0 = 0..9) vao input_buf neu chua day
# ------------------------------------------------------------------------------
push_input_digit:
    la      t0, input_len
    lw      t1, 0(t0)
    li      t2, MAX_PASS_LEN
    bge     t1, t2, pid_done            # Bo qua neu da day buffer (chong tran)

    la      t3, input_buf
    add     t3, t3, t1
    sb      a0, 0(t3)                   # input_buf[input_len] = digit

    addi    t1, t1, 1
    sw      t1, 0(t0)                   # input_len++
pid_done:
    ret


# ==============================================================================
# TRINH XU LY NGAT BAN PHIM (INTERRUPT HANDLER)
# Chi chay dung 1 lan moi khi nguoi dung bam phim -> khong lag, khong doc lap!
# ==============================================================================
kbd_handler:
    # Luu toan bo thanh ghi tam (t0..t6) len stack
    addi    sp, sp, -28
    sw      t0, 0(sp)
    sw      t1, 4(sp)
    sw      t2, 8(sp)
    sw      t3, 12(sp)
    sw      t4, 16(sp)
    sw      t5, 20(sp)
    sw      t6, 24(sp)

    # Kiem tra ucause: chi xu ly neu la ngat (bit 31 = 1 -> so am)
    csrr    t0, ucause
    bgez    t0, kbd_done

    # Quet 4 hang voi bit 7 = 1 (0x81, 0x82, 0x84, 0x88) de giu trang thai bat ngat
    li      t0, KEY_ROW_ADDR
    li      t1, KEY_DATA_ADDR
    li      t2, 0x01                    # Hang 1..4: 0x01, 0x02, 0x04, 0x08
    li      t3, 0x08

kbd_row_loop:
    ori     t5, t2, 0x80                # Giu bit 7 = 1 (Interrupt Enable)
    sb      t5, 0(t0)
    lbu     t4, 0(t1)                   # Doc scan code (khong dau)
    bnez    t4, kbd_decode

    beq     t2, t3, kbd_restore_int    # Neu duyet den hang cuoi -> thoat
    slli    t2, t2, 1
    j       kbd_row_loop

kbd_decode:
    la      t5, key_codes
    li      t6, 0                       # i = 0..15
    li      t2, 16
kbd_find_loop:
    lbu     t3, 0(t5)
    beq     t3, t4, kbd_found # Da tim thay phim bam
    addi    t5, t5, 1
    addi    t6, t6, 1
    blt     t6, t2, kbd_find_loop
    j       kbd_restore_int

kbd_found:
    la      t5, pending_key
    sw      t6, 0(t5)                   # Luu gia tri phim (0..15) cho main_loop xu ly

kbd_restore_int:
    # Ghi lai 0x80 vao 0xFFFF0012 de san sang cho lan bam phim tiep theo
    li      t0, KEY_ROW_ADDR
    li      t1, 0x80
    sb      t1, 0(t0)

kbd_done:
    # Khoi phuc thanh ghi va thoat ngat
    lw      t0, 0(sp)
    lw      t1, 4(sp)
    lw      t2, 8(sp)
    lw      t3, 12(sp)
    lw      t4, 16(sp)
    lw      t5, 20(sp)
    lw      t6, 24(sp)
    addi    sp, sp, 28
    uret		


# ==============================================================================
# CAC HAM CON (SUBROUTINES)
# ==============================================================================

# ------------------------------------------------------------------------------
# wait_for_key: Cho den khi ngat ghi phim moi vao pending_key
# Tra ve: a0 = gia tri phim (0..15)
# ------------------------------------------------------------------------------
wait_for_key:
    la      t0, pending_key
    li      t1, -1

wfk_loop:
    lw      a0, 0(t0)
    bne     a0, t1, wfk_got_key         # Co phim moi -> lay va xoa co

    # Ngu 20ms de CPU ranh, khong gay lag RARS
    li      a0, 20
    li      a7, 32
    ecall
    j       wfk_loop

wfk_got_key:
    sw      t1, 0(t0)                   # Dat lai pending_key = -1
    ret

# ------------------------------------------------------------------------------
# clear_input: Dat input_len = 0
# ------------------------------------------------------------------------------
clear_input:
    la      t0, input_len
    sw      zero, 0(t0)
    ret

# ------------------------------------------------------------------------------
# compare_password: So sanh input_buf voi password
# Tra ve: a0 = 1 (khop hoan toan), a0 = 0 (sai)
# ------------------------------------------------------------------------------
compare_password:
    la      t0, pass_len
    lw      t1, 0(t0)                   # t1 = pass_len
    la      t0, input_len
    lw      t2, 0(t0)                   # t2 = input_len

    bne     t1, t2, cmp_fail            # Khac do dai -> sai ngay

    la      t3, password
    la      t4, input_buf
    li      t5, 0                       # i = 0

cmp_loop:
    bge     t5, t1, cmp_match           # Da duyet het ma khong lech -> dung
    lbu     t6, 0(t3)
    lbu     t2, 0(t4)
    bne     t6, t2, cmp_fail

    addi    t3, t3, 1
    addi    t4, t4, 1
    addi    t5, t5, 1
    j       cmp_loop

cmp_match:
    li      a0, 1
    ret

cmp_fail:
    li      a0, 0
    ret

# ------------------------------------------------------------------------------
# save_new_password: Copy input_buf ghi de vao password, cap nhat pass_len
# ------------------------------------------------------------------------------
save_new_password:
    la      t0, input_len
    lw      t1, 0(t0)                   # t1 = input_len
    la      t0, pass_len
    sw      t1, 0(t0)                   # pass_len = input_len

    la      t2, input_buf
    la      t3, password
    li      t4, 0                       # i = 0

snp_loop:
    bge     t4, t1, snp_clear_rest
    lbu     t5, 0(t2)
    sb      t5, 0(t3)
    addi    t2, t2, 1
    addi    t3, t3, 1
    addi    t4, t4, 1
    j       snp_loop

snp_clear_rest:
    # Xoa sach cac byte du con lai trong mang password (tu pass_len den MAX_PASS_LEN - 1)
    li      t6, MAX_PASS_LEN
snp_zero_loop:
    bge     t4, t6, snp_done
    sb      zero, 0(t3)
    addi    t3, t3, 1
    addi    t4, t4, 1
    j       snp_zero_loop

snp_done:
    ret

# ------------------------------------------------------------------------------
# lock_system_60s: Tat ngat ban phim, treo 60 giay va dem nguoc tren 2 LED
# ------------------------------------------------------------------------------
lock_system_60s:
    addi    sp, sp, -16
    sw      ra, 12(sp)
    sw      s1, 8(sp)
    sw      s2, 4(sp)
    sw      s3, 0(sp)

    # Tat ngat ban phim (ghi 0x00 vao 0xFFFF0012) -> phim bam vo tac dung
    li      t0, KEY_ROW_ADDR
    sb      zero, 0(t0)

    # Lay moc thoi gian bat dau (ms) bang syscall 30
    li      a7, 30
    ecall
    mv      s1, a0                      # s1 = t_start (32-bit low ms)
    li      s2, LOCK_DURATION_MS        # s2 = 60000 ms
    li      s3, -1                      # s3 = giay vua hien thi (tranh ghi thua)

lock_loop:
    li      a7, 30
    ecall
    sub     t0, a0, s1                  # t0 = elapsed_ms (khong dau)
    bgeu    t0, s2, lock_done           # Neu elapsed >= 60000 -> het khoa

    # Tinh so giay con lai: rem_sec = (60000 - elapsed + 999) / 1000 -> dem 60..1
    sub     t1, s2, t0
    addi    t1, t1, 999
    li      t2, 1000
    divu    t3, t1, t2                  # t3 = rem_sec (1..60)

    # Chi cap nhat LED khi gia tri giay thay doi
    beq     t3, s3, lock_sleep
    mv      s3, t3
    mv      a0, t3
    jal     ra, display_number

lock_sleep:
    li      a0, 50
    li      a7, 32
    ecall
    j       lock_loop

lock_done:
    # Hien thi "00" mot nhip ngan
    li      a0, 0
    jal     ra, display_number

    # Xoa phim ton dong (neu co) va bat lai ngat ban phim (0x80)
    la      t0, pending_key
    li      t1, -1
    sw      t1, 0(t0)

    li      t0, KEY_ROW_ADDR
    li      t1, 0x80
    sb      t1, 0(t0)

    lw      s3, 0(sp)
    lw      s2, 4(sp)
    lw      s1, 8(sp)
    lw      ra, 12(sp)
    addi    sp, sp, 16
    ret

# ------------------------------------------------------------------------------
# display_number: Hien thi so nguyen 0..99 len 2 LED 7 doan
# Tham so: a0 = so nguyen (0..99)
# ------------------------------------------------------------------------------
display_number:
    addi    sp, sp, -4
    sw      ra, 0(sp)

    li      t0, 10
    divu    t1, a0, t0                  # t1 = hang chuc (LED trai)
    remu    t2, a0, t0                  # t2 = hang don vi (LED phai)

    la      t3, seg_digits
    add     t4, t3, t1
    lbu     a0, 0(t4)                   # Ma 7 doan hang chuc

    add     t4, t3, t2
    lbu     a1, 0(t4)                   # Ma 7 doan hang don vi

    jal     ra, display_leds

    lw      ra, 0(sp)
    addi    sp, sp, 4
    ret

# ------------------------------------------------------------------------------
# display_leds: Ghi ma 7 doan ra 2 LED
# Tham so: a0 = ma LED trai (0xFFFF0011), a1 = ma LED phai (0xFFFF0010)
# ------------------------------------------------------------------------------
display_leds:
    li      t0, SEVENSEG_LEFT
    sb      a0, 0(t0)
    li      t0, SEVENSEG_RIGHT
    sb      a1, 0(t0)
    ret
