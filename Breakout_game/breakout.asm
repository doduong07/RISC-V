# --- Dia chi MMIO & Bitmap Display ---
.eqv DISPLAY_BASE   0x10010000      # Khop voi vung .data (display_buf)
.eqv KBD_CTRL       0xFFFF0000      # Bit 0 = 1 khi co phim moi
.eqv KBD_DATA       0xFFFF0004      # Ma ASCII cua phim vua nhan

# --- Kich thuoc luoi man hinh (512/8 = 64, 256/8 = 32) ---
.eqv SCREEN_W       64
.eqv SCREEN_H       32

# --- Bang mau (0x00RRGGBB) ---
.eqv COLOR_BLACK    0x00000000
.eqv COLOR_YELLOW   0x00FFFF00      # Tuong gach
.eqv COLOR_RED      0x00FF0000      # Qua bong
.eqv COLOR_GREEN    0x0000FF00      # Vot (paddle)

# --- Cau hinh vot (Paddle) ---
.eqv PADDLE_W       12              # Chieu rong vot
.eqv PADDLE_H       1               # Chieu cao vot
.eqv PADDLE_Y       30              # Hang co dinh cua vot
.eqv PADDLE_STEP    2               # So o di chuyen moi lan bam phim

# --- Cau hinh tuong gach (chi can sua 6 thong so nay, ho tro moi kich thuoc) ---
.eqv BRICK_START_X  8               # Le trai (dam bao START_X + COLS*W <= 64)
.eqv BRICK_START_Y  3               # Le tren (dam bao START_Y + ROWS*H < PADDLE_Y)
.eqv BRICK_W        8               # Chieu rong 1 vien gach (bat ky so duong nao)
.eqv BRICK_H        2               # Chieu cao 1 vien gach (bat ky so duong nao)
.eqv BRICK_ROWS     2               # So hang gach (ROWS * COLS <= 256)
.eqv BRICK_COLS     6               # So cot gach

# --- Cau hinh toc do game ---
.eqv TICK_MS        15              # Sleep moi vong lap (ms) - vot rat nhay
.eqv BALL_TICK_DIV  5               # Cu 5 tick (75ms) bong di chuyen 1 o

# --- Ma phim ASCII ---
.eqv KEY_a          97
.eqv KEY_A          65
.eqv KEY_d          100
.eqv KEY_D          68
.eqv KEY_SPACE      32

# ==============================================================================
# VUNG DU LIEU (.data)
# ==============================================================================
.data
# Phai dat display_buf DAU TIEN de nam dung tai 0x10010000 (64 * 32 * 4 = 8192 bytes)
display_buf:    .space 8192

paddle_x:       .word 26            # Giua man hinh: (64 - 12) / 2 = 26
ball_x:         .word 32
ball_y:         .word 29
ball_dx:        .word 1
ball_dy:        .word -1
ball_state:     .word 0             # 0 = nam tren vot cho Space, 1 = dang bay
bricks_left:    .word 0             # Tu dong tinh = BRICK_ROWS * BRICK_COLS luc khoi dong
tick_count:     .word 0

# Mang trang thai gach (toi da 256 vien; 1 = con, 0 = da vo; khoi tao trong init_bricks)
bricks:         .space 256

win_msg:        .asciz "\nCHUC MUNG! Ban da pha vo tat ca vien gach!\n"

# ==============================================================================
# CHUONG TRINH CHINH (.text) - Sap xep theo luong chay tu tren xuong duoi:
#   0. main / game_loop / game_win
#   1. Khoi tao game  : init_bricks, clear_screen, draw_all_bricks,
#                       draw_paddle, reset_ball_on_paddle
#   2. Ban phim & Vot : handle_input, move_paddle
#   3. Bong & Va cham : update_ball, check_and_hit_brick
#   4. Do hoa co ban  : draw_rect, draw_pixel
# ==============================================================================
.text
.globl main

main:
    # 1. Khoi tao du lieu gach va giao dien ban dau
    jal     init_bricks		# tinh so bricks va gan 1 cho tat ca bricks
    jal     clear_screen	# to den toan bo man hinh
    jal     draw_all_bricks	#
    jal     draw_paddle
    jal     reset_ball_on_paddle

# 2. Vong lap chinh (Game Loop)
game_loop:
    # Doc va xu ly phim (A, D, Space)
    jal     handle_input

    # Dem tick de cap nhat bong cham hon vot
    la      t0, tick_count
    lw      t1, 0(t0)
    addi    t1, t1, 1
    li      t2, BALL_TICK_DIV
    blt     t1, t2, skip_ball_update

    # Du so tick -> reset bo dem va di chuyen bong
    sw      zero, 0(t0)
    jal     update_ball

    # Kiem tra dieu kien thang (bricks_left == 0)
    la      t0, bricks_left
    lw      t1, 0(t0)
    blez    t1, game_win
    j       sleep_frame

skip_ball_update:
    sw      t1, 0(t0)

sleep_frame:
    li      a0, TICK_MS
    li      a7, 32                  # Syscall 32: Sleep (ms)
    ecall
    j       game_loop

game_win:
    la      a0, win_msg
    li      a7, 4                   # Syscall 4: PrintString
    ecall
    li      a7, 10                  # Syscall 10: Exit
    ecall

# ==============================================================================
# 1. NHOM KHOI TAO GAME (dung thu tu goi trong main)
# ==============================================================================

# ------------------------------------------------------------------------------
# init_bricks()
# Khoi tao mang bricks (BRICK_ROWS * BRICK_COLS vien = 1) va bricks_left
# ------------------------------------------------------------------------------
init_bricks:
    li      t0, BRICK_ROWS
    li      t1, BRICK_COLS
    mul     t2, t0, t1              # t2 = tong so vien gach
    la      t0, bricks_left
    sw      t2, 0(t0)

    la      t0, bricks
    li      t1, 1
ib_loop:
    beqz    t2, ib_done
    sb      t1, 0(t0)
    addi    t0, t0, 1
    addi    t2, t2, -1
    j       ib_loop
ib_done:
    ret

# ------------------------------------------------------------------------------
# clear_screen()
# To den toan bo man hinh (chi goi 1 lan luc khoi dong)
# ------------------------------------------------------------------------------
clear_screen:
    li      t0, DISPLAY_BASE
    li      t1, 2048                # 64 * 32 = 2048 o
    li      t2, COLOR_BLACK
cs_loop:
    beqz    t1, cs_done
    sw      t2, 0(t0)
    addi    t0, t0, 4
    addi    t1, t1, -1
    j       cs_loop
cs_done:
    ret

# ------------------------------------------------------------------------------
# draw_all_bricks()
# Ve toan bo tuong gach mau vang
# ------------------------------------------------------------------------------
draw_all_bricks:
    addi    sp, sp, -16
    sw      ra, 12(sp)
    sw      s0, 8(sp)
    sw      s1, 4(sp)
    sw      s2, 0(sp)

    li      s0, 0                   # s0 = row
dab_row:
    li      t0, BRICK_ROWS
    bge     s0, t0, dab_done
    li      s1, 0                   # s1 = col
dab_col:
    li      t0, BRICK_COLS
    bge     s1, t0, dab_next_row

    # Tinh toa do (rx, ry) cua vien gach (row, col) bang phep nhan (mul)
    li      t0, BRICK_W
    mul     a0, s1, t0              # col * BRICK_W
    addi    a0, a0, BRICK_START_X   # a0(x) = brick_start_x + col * brick_w
    li      t0, BRICK_H
    mul     a1, s0, t0              # row * BRICK_H
    addi    a1, a1, BRICK_START_Y   # a1(y) = brick_start_y + row * brick_h
    li      a2, BRICK_W
    li      a3, BRICK_H
    li      a4, COLOR_YELLOW
    jal     draw_rect

    addi    s1, s1, 1
    j       dab_col
dab_next_row:
    addi    s0, s0, 1
    j       dab_row

dab_done:
    lw      s2, 0(sp)
    lw      s1, 4(sp)
    lw      s0, 8(sp)
    lw      ra, 12(sp)
    addi    sp, sp, 16
    ret
   
# ------------------------------------------------------------------------------
# draw_paddle()
# Ve vot mau xanh la tai vi tri paddle_x hien tai
# ------------------------------------------------------------------------------
draw_paddle:
    addi    sp, sp, -4
    sw      ra, 0(sp)

    la      t0, paddle_x
    lw      a0, 0(t0)
    li      a1, PADDLE_Y
    li      a2, PADDLE_W
    li      a3, PADDLE_H
    li      a4, COLOR_GREEN
    jal     draw_rect

    lw      ra, 0(sp)
    addi    sp, sp, 4
    ret

# ------------------------------------------------------------------------------
# reset_ball_on_paddle()
# Dat lai bong nam giua phia tren vot va chuyen ball_state = 0
# ------------------------------------------------------------------------------
reset_ball_on_paddle:
    addi    sp, sp, -4
    sw      ra, 0(sp)

    # ball_state = 0
    la      t0, ball_state
    sw      zero, 0(t0)

    # ball_x = paddle_x + PADDLE_W / 2
    la      t0, paddle_x
    lw      t1, 0(t0)
    addi    t1, t1, 6               # PADDLE_W / 2 = 6
    la      t0, ball_x
    sw      t1, 0(t0)

    # ball_y = PADDLE_Y - 1
    li      t2, PADDLE_Y
    addi    t2, t2, -1
    la      t0, ball_y
    sw      t2, 0(t0)

    # Ve qua bong do
    mv      a0, t1
    mv      a1, t2
    li      a2, COLOR_RED
    jal     draw_pixel

    lw      ra, 0(sp)
    addi    sp, sp, 4
    ret

# ==============================================================================
# 2. NHOM BAN PHIM & DI CHUYEN VOT (KEYBOARD MMIO)
# ==============================================================================

# ------------------------------------------------------------------------------
# handle_input()
# Kiem tra MMIO: A/D di chuyen vot, Space phong bong
# ------------------------------------------------------------------------------
handle_input:
    addi    sp, sp, -4
    sw      ra, 0(sp)

    li      t0, KBD_CTRL
    lw      t1, 0(t0)
    andi    t1, t1, 1               # Co phim moi?
    beqz    t1, hi_done

    li      t0, KBD_DATA
    lw      t2, 0(t0)               # Doc ma ASCII

    # Phim 'a' hoac 'A' -> sang trai
    li      t3, KEY_a
    beq     t2, t3, hi_left
    li      t3, KEY_A
    beq     t2, t3, hi_left

    # Phim 'd' hoac 'D' -> sang phai
    li      t3, KEY_d
    beq     t2, t3, hi_right
    li      t3, KEY_D
    beq     t2, t3, hi_right

    # Phim Space -> phong bong neu dang nam tren vot
    li      t3, KEY_SPACE
    beq     t2, t3, hi_space
    j       hi_done

hi_left:
    li      a0, -PADDLE_STEP
    jal     move_paddle
    j       hi_done

hi_right:
    li      a0, PADDLE_STEP
    jal     move_paddle
    j       hi_done

hi_space:
    la      t0, ball_state
    lw      t1, 0(t0)
    bnez    t1, hi_done             # Dang bay roi thi bo qua
    li      t1, 1
    sw      t1, 0(t0)               # Bat trang thai bay
    la      t0, ball_dx
    li      t1, 0
    sw      t1, 0(t0)               # Bay cheo len phai
    la      t0, ball_dy
    li      t1, -1
    sw      t1, 0(t0)

hi_done:
    lw      ra, 0(sp)
    addi    sp, sp, 4
    ret

# ------------------------------------------------------------------------------
# move_paddle(a0 = delta)
# Dich vot sang trai/phai, dong thoi keo bong theo neu bong dang nam tren vot
# ------------------------------------------------------------------------------
move_paddle:
    addi    sp, sp, -12
    sw      ra, 8(sp)
    sw      s0, 4(sp)
    sw      s1, 0(sp)

    la      t0, paddle_x
    lw      s0, 0(t0)               # s0 = old_x
    add     s1, s0, a0              # s1 = new_x

    # Gioi han trong [0, SCREEN_W - PADDLE_W]
    bgez    s1, mp_chk_max
    li      s1, 0	#if (new_w < 0) new_w = 0
mp_chk_max:	#check_max
    li      t1, SCREEN_W
    addi    t1, t1, -PADDLE_W	# Screen_W - Paddle_W
    ble     s1, t1, mp_chk_diff	# new_x > screen_w - paddle_w then new_x = screen_w - paddle_w
    mv      s1, t1
	
mp_chk_diff:	#check_difference
    beq     s0, s1, mp_done         # Khong doi vi tri -> thoat

    # Xoa vot cu
    mv      a0, s0
    li      a1, PADDLE_Y
    li      a2, PADDLE_W
    li      a3, PADDLE_H
    li      a4, COLOR_BLACK
    jal     draw_rect

    # Cap nhat va ve vot moi
    la      t0, paddle_x
    sw      s1, 0(t0)
    jal     draw_paddle

    # Neu bong dang nam tren vot (ball_state == 0) thi dich bong theo
    la      t0, ball_state
    lw      t1, 0(t0)
    bnez    t1, mp_done

    # Xoa bong cu
    la      t0, ball_x
    lw      a0, 0(t0)
    la      t0, ball_y
    lw      a1, 0(t0)
    li      a2, COLOR_BLACK
    jal     draw_pixel

    # Ve bong o vi tri giua vot moi
    addi    t1, s1, 6               # PADDLE_W / 2 = 6 and s1 = new_x
    la      t0, ball_x
    sw      t1, 0(t0)
    mv      a0, t1
    li      a1, PADDLE_Y
    addi    a1, a1, -1
    li      a2, COLOR_RED
    jal     draw_pixel

mp_done:
    lw      s1, 0(sp)
    lw      s0, 4(sp)
    lw      ra, 8(sp)
    addi    sp, sp, 12
    ret

# ==============================================================================
# 3. NHOM VAT LY & VA CHAM (BALL + BRICKS + PADDLE)
# ==============================================================================

# ------------------------------------------------------------------------------
# update_ball()
# Cap nhat vi tri bong va xu ly va cham tuong / vot / gach / roi day
# ------------------------------------------------------------------------------
update_ball:
    addi    sp, sp, -28
    sw      ra, 24(sp)
    sw      s0, 20(sp)
    sw      s1, 16(sp)
    sw      s2, 12(sp)
    sw      s3, 8(sp)
    sw      s4, 4(sp)
    sw      s5, 0(sp)

    # Chi di chuyen khi ball_state == 1
    la      t0, ball_state
    lw      t1, 0(t0)
    beqz    t1, ub_done

    la      t0, ball_x
    lw      s0, 0(t0)               # s0 = bx
    la      t0, ball_y
    lw      s1, 0(t0)               # s1 = by
    la      t0, ball_dx
    lw      s2, 0(t0)               # s2 = dx
    la      t0, ball_dy
    lw      s3, 0(t0)               # s3 = dy

    # --- 1. Va cham tuong trai / phai / tren ---
    add     t0, s0, s2              # x + dx
    bltz    t0, ub_flip_x_wall
    li      t2, SCREEN_W
    bge     t0, t2, ub_flip_x_wall
    j       ub_chk_top_wall

ub_flip_x_wall:                     # Cham tuong trai/phai -> dao huong ngang (dx = -dx)
    neg     s2, s2

ub_chk_top_wall:                    # Kiem tra cham tuong tren (y + dy < 0 -> dao dy)
    add     t1, s1, s3              # y + dy
    bgez    t1, ub_chk_bottom
    neg     s3, s3

    # --- 2. Kiem tra roi xuong day ---
ub_chk_bottom:                      # Kiem tra bong roi qua day man hinh (y + dy >= 32)
    add     t1, s1, s3              # y + dy (removable nhung giu dam bao luong code chay chuan)
    li      t2, SCREEN_H
    blt     t1, t2, ub_chk_paddle

    # Bong bi roi -> xoa bong cu va dat lai len vot
    mv      a0, s0
    mv      a1, s1
    li      a2, COLOR_BLACK
    jal     draw_pixel
    li      t2, PADDLE_Y
    bne     s1, t2, ub_do_reset
    jal     draw_paddle             # Bao ve vot neu bong tung di ngang hang vot

ub_do_reset:                        # Dat lai bong len giua vot (ball_state = 0) va thoat
    jal     reset_ball_on_paddle
    j       ub_done

    # --- 3. Va cham vot (Paddle) ---
ub_chk_paddle:                      # Kiem tra bong roi xuong cham vao thanh vot
    blez    s3, ub_chk_bricks       # Chi kiem tra khi bong dang roi xuong (dy > 0)
    li      t2, PADDLE_Y
    bne     t1, t2, ub_chk_bricks

    add     t0, s0, s2              # t0 = x + dx
    la      t3, paddle_x
    lw      t3, 0(t3)               # paddle_x
    blt     t0, t3, ub_chk_bricks
    addi    t4, t3, PADDLE_W
    bge     t0, t4, ub_chk_bricks

    # Cham vot -> bat len + lai huong theo nua trai/phai cua vot
    li      s3, -1
    addi    t4, t3, 6               # Tam vot = paddle_x + PADDLE_W/2
    blt     t0, t4, ub_steer_left
    j       ub_steer_right

ub_steer_left:                      # Cham nua trai vot -> lai sang trai (dx = -1)
    li      s2, -1
    j       ub_paddle_reclamp

ub_steer_right:                     # Cham nua phai vot -> lai sang phai (dx = +1)
    li      s2, 1

ub_paddle_reclamp:                  # Kiem tra lai bien trai/phai sau khi lai huong tu vot
    add     t0, s0, s2
    bltz    t0, ub_pr_flip
    li      t2, SCREEN_W
    blt     t0, t2, ub_chk_bricks

ub_pr_flip:                         # Neu sat mep tuong thi dao nguoc dx lai vao trong
    neg     s2, s2

    # --- 4. Va cham tuong gach ---
ub_chk_bricks:                      # Do 3 o lan can (ngang, doc, cheo) de xoa gach va nay bong
    # Kiem tra canh ngang (bx + dx, by)
    add     a0, s0, s2
    mv      a1, s1
    jal     check_and_hit_brick     # kiem tra trung gach ko neu co thi xoa o gach do
    mv      s4, a0                  # s4 = hit_x

    # Kiem tra canh doc (bx, by + dy)
    mv      a0, s0
    add     a1, s1, s3
    jal     check_and_hit_brick
    mv      s5, a0                  # s5 = hit_y

ub_chk_hx:                          # Kiem tra ket qua va cham canh ngang (hit_x)
    beqz    s4, ub_chk_hy
    neg     s2, s2                  # Trung canh ngang -> dao dx

ub_chk_hy:                          # Kiem tra ket qua va xet canh doc (hit_y)
    beqz    s5, ub_chk_diag
    neg     s3, s3                  # Trung canh doc -> dao dy

ub_chk_diag:                        # Neu ca ngang & doc deu truot -> kiem tra goc cheo (bx+dx, by+dy)
    or      t0, s4, s5
    bnez    t0, ub_move_ball

    add     a0, s0, s2
    add     a1, s1, s3
    jal     check_and_hit_brick
    beqz    a0, ub_move_ball
    neg     s2, s2                  # Trung goc cheo -> dao ca dx lan dy
    neg     s3, s3

    # --- 5. Xoa bong cu, cap nhat toa do va ve bong moi ---
ub_move_ball:                       # Kiem tra lai bien an toan sau khi doi huong tu gach
    add     t0, s0, s2
    bltz    t0, ub_safe_fx
    li      t2, SCREEN_W
    blt     t0, t2, ub_safe_y

ub_safe_fx:                         # Dao lai dx neu buoc tiep theo vuot bien trai/phai
    neg     s2, s2

ub_safe_y:                          # Kiem tra lai bien tren (y + dy < 0 -> dao dy)
    add     t1, s1, s3
    bgez    t1, ub_draw_step
    neg     s3, s3

ub_draw_step:                       # Xoa bong cu (to den) va ve lai vot neu trung hang vot
    mv      a0, s0
    mv      a1, s1
    li      a2, COLOR_BLACK
    jal     draw_pixel

    li      t2, PADDLE_Y
    bne     s1, t2, ub_adv
    jal     draw_paddle

ub_adv:                             # Cong (dx, dy), luu trang thai moi vao RAM va ve bong do
    add     s0, s0, s2
    add     s1, s1, s3

    la      t0, ball_x
    sw      s0, 0(t0)
    la      t0, ball_y
    sw      s1, 0(t0)
    la      t0, ball_dx
    sw      s2, 0(t0)
    la      t0, ball_dy
    sw      s3, 0(t0)

    mv      a0, s0
    mv      a1, s1
    li      a2, COLOR_RED
    jal     draw_pixel

ub_done:                            # Khoi phuc thanh ghi tu stack va ket thuc update_ball
    lw      s5, 0(sp)
    lw      s4, 4(sp)
    lw      s3, 8(sp)
    lw      s2, 12(sp)
    lw      s1, 16(sp)
    lw      s0, 20(sp)
    lw      ra, 24(sp)
    addi    sp, sp, 28
    ret

# ------------------------------------------------------------------------------
# check_and_hit_brick(a0 = x, a1 = y) -> a0 = 1 (trung gach) / 0 (khong trung)
# Neu trung vien gach con song: xoa gach tren mang va tren Bitmap Display
# ------------------------------------------------------------------------------
check_and_hit_brick:
    addi    sp, sp, -16
    sw      ra, 12(sp)
    sw      s0, 8(sp)
    sw      s1, 4(sp)
    sw      s2, 0(sp)

    # Kiem tra x co nam trong vung tuong gach khong
    li      t0, BRICK_START_X
    blt     a0, t0, chb_miss
    li      t1, BRICK_COLS
    li      t2, BRICK_W
    mul     t1, t1, t2
    add     t0, t0, t1              # end_x = BRICK_START_X + BRICK_COLS * BRICK_W
    bge     a0, t0, chb_miss
    # Kiem tra y co nam trong vung tuong gach khong
    li      t0, BRICK_START_Y
    blt     a1, t0, chb_miss
    li      t1, BRICK_ROWS
    li      t2, BRICK_H
    mul     t1, t1, t2
    add     t0, t0, t1              # end_y = BRICK_START_Y + BRICK_ROWS * BRICK_H
    bge     a1, t0, chb_miss

    # Quy doi sang (col, row) bang phep chia nguyen (div)
    li      t2, BRICK_START_X
    sub     t0, a0, t2
    li      t2, BRICK_W
    div     s0, t0, t2              # s0 = col = (x - BRICK_START_X) / BRICK_W

    li      t2, BRICK_START_Y
    sub     t1, a1, t2
    li      t2, BRICK_H
    div     s1, t1, t2              # s1 = row = (y - BRICK_START_Y) / BRICK_H

    # idx = row * BRICK_COLS + col vi ta gom bricks vao mang 1 chieu
    li      t2, BRICK_COLS
    mul     t2, s1, t2
    add     s2, t2, s0              # s2 = idx

    # Kiem tra bricks[idx] == 1?
    la      t0, bricks
    add     t0, t0, s2
    lbu     t1, 0(t0)
    beqz    t1, chb_miss

    # Trung gach! Danh dau da vo va giam bricks_left
    sb      zero, 0(t0)
    la      t0, bricks_left
    lw      t1, 0(t0)
    addi    t1, t1, -1
    sw      t1, 0(t0)

    # Xoa vien gach tren Bitmap Display (to den)
    li      t2, BRICK_W
    mul     a0, s0, t2              # col * BRICK_W
    addi    a0, a0, BRICK_START_X   # a0 = col * Brick_W + BRICK_START_X
    li      t2, BRICK_H
    mul     a1, s1, t2              # row * BRICK_H
    addi    a1, a1, BRICK_START_Y   # a1 = row * BRICK_W + BRICK_START_Y
    li      a2, BRICK_W
    li      a3, BRICK_H
    li      a4, COLOR_BLACK
    jal     draw_rect

    li      a0, 1
    j       chb_ret

chb_miss:
    li      a0, 0
chb_ret:
    lw      s2, 0(sp)
    lw      s1, 4(sp)
    lw      s0, 8(sp)
    lw      ra, 12(sp)
    addi    sp, sp, 16
    ret

# ==============================================================================
# 4. NHOM DO HOA CO BAN (BITMAP DISPLAY)
# ==============================================================================

# ------------------------------------------------------------------------------
# draw_rect(a0 = x, a1 = y, a2 = w, a3 = h, a4 = color)
# Ve hinh chu nhat kich thuoc w x h tai (x, y)
# ------------------------------------------------------------------------------
draw_rect:
    addi    sp, sp, -28
    sw      ra, 24(sp)
    sw      s0, 20(sp)
    sw      s1, 16(sp)
    sw      s2, 12(sp)
    sw      s3, 8(sp)
    sw      s4, 4(sp)
    sw      s5, 0(sp)

    mv      s0, a0                  # s0 = start_x
    mv      s1, a1                  # s1 = cur_y
    add     s2, a0, a2              # s2 = end_x
    add     s3, a1, a3              # s3 = end_y
    mv      s4, a4                  # s4 = color

dr_loop_y:
    bge     s1, s3, dr_done
    mv      s5, s0                  # s5 = cur_x
dr_loop_x:
    bge     s5, s2, dr_next_y
    mv      a0, s5	# x = a0
    mv      a1, s1	# t = s1
    mv      a2, s4	# color = s4
    jal     draw_pixel	# draw_pixel(x, y, color) 
    addi    s5, s5, 1
    j       dr_loop_x
dr_next_y:
    addi    s1, s1, 1
    j       dr_loop_y

dr_done:
    lw      s5, 0(sp)
    lw      s4, 4(sp)
    lw      s3, 8(sp)
    lw      s2, 12(sp)
    lw      s1, 16(sp)
    lw      s0, 20(sp)
    lw      ra, 24(sp)
    addi    sp, sp, 28
    ret

# ------------------------------------------------------------------------------
# draw_pixel(a0 = x, a1 = y, a2 = color)
# Ve 1 o mau tai toa do (x, y)
# ------------------------------------------------------------------------------
draw_pixel:
    bltz    a0, dp_ret
    li      t0, SCREEN_W
    bge     a0, t0, dp_ret
    bltz    a1, dp_ret
    li      t0, SCREEN_H
    bge     a1, t0, dp_ret

    slli    t0, a1, 6               # t0 = y * 64
    add     t0, t0, a0              # t0 = y * 64 + x
    slli    t0, t0, 2               # t0 = (y * 64 + x) * 4
    li      t1, DISPLAY_BASE
    add     t0, t1, t0
    sw      a2, 0(t0)
dp_ret:
    ret
