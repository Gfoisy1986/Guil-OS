[org 0x7C00]
[BITS 16]

KERNEL_ADDR_SEG equ 0x0000          ; kernel is assembled with [org 0x8000]
KERNEL_ADDR_OFF equ 0x8000
KERNEL_ENTRY    equ 0x8004          ; skip the 4-byte 'GOS!' signature
KERNEL_LBA      equ 1               ; build.sh: seek=1
KERNEL_SECTORS  equ 192             ; must be a multiple of CHUNK_SECTORS
CHUNK_SECTORS   equ 64              ; safe per-call limit for INT 13h ext
CHUNK_PARAS     equ CHUNK_SECTORS * 512 / 16

start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    sti
    cld

    ;mov [boot_drive], dl
    mov si, msg_loading
    call print

; ============================================================
; SCAN DISKS FOR GUIL-OS SIGNATURE AT KERNEL_LBA
; ============================================================
scan_disks:
    mov si, disk_list

next_disk:
    mov dl, [si]
    cmp dl, 0xFF
    je disk_error

    cmp dl, 0xFE
    jne .use_dl
    mov dl, [boot_drive]
.use_dl:
    ; read 1 sector (kernel's first) to 0x0000:0x8000
    mov word [dap_sectors], 1
    mov word [dap_offset],  KERNEL_ADDR_OFF
    mov word [dap_segment], KERNEL_ADDR_SEG
    mov dword [dap_lba],    KERNEL_LBA
    mov dword [dap_lba+4],  0

    push si                     ; SI is reused for the DAP pointer
    mov si, dap
    mov ah, 0x42
    int 0x13
    pop si
    jc .try_next

    cmp dword [KERNEL_ADDR_OFF], 'GOS!'
    jne .try_next

    jmp load_kernel             ; DL = valid disk

.try_next:
    inc si
    jmp next_disk

; ============================================================
; LOAD FULL KERNEL (chunked LBA reads) -> 0x0000:0x8000
; ============================================================
load_kernel:
    mov word [dap_offset],  KERNEL_ADDR_OFF
    mov word [dap_segment], KERNEL_ADDR_SEG
    mov dword [dap_lba],    KERNEL_LBA
    mov dword [dap_lba+4],  0
    mov cx, KERNEL_SECTORS / CHUNK_SECTORS

.chunk:
    mov word [dap_sectors], CHUNK_SECTORS
    mov si, dap
    mov ah, 0x42
    int 0x13
    jc disk_error

    add word [dap_segment], CHUNK_PARAS
    add dword [dap_lba], CHUNK_SECTORS
    dec cx
    jnz .chunk

    cli
    jmp 0x0000:KERNEL_ENTRY     ; DL still holds the boot drive

; ============================================================
; UTILITIES
; ============================================================
print:
    mov ah, 0x0E
.next:
    lodsb
    test al, al
    jz .done
    int 0x10
    jmp .next
.done:
    ret

disk_error:
    mov si, msg_error
    call print
    jmp $

; ============================================================
; DATA
; ============================================================
boot_drive  db 0

msg_loading db 'Scanning disks for Guil-OS...', 0
msg_error   db 'No valid Guil-OS disk found!', 0

disk_list:  db 0xFE, 0x80, 0x81, 0x00, 0xE0, 0xFF

; Disk Address Packet for INT 13h AH=42h
dap:
    db 0x10
    db 0
dap_sectors: dw 0
dap_offset:  dw 0
dap_segment: dw 0
dap_lba:     dq 0

times 510 - ($ - $$) db 0
dw 0xAA55
