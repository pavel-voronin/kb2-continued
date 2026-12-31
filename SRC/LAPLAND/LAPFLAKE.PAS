unit LapFlake;
{$G+,R-,S-,I+,A+}

interface

procedure BeginSnow;
procedure EndSnow;
procedure WaitInSnow;

implementation

uses Crt, KBState, KBFiles, KBGfx, KBInput;

const
  Count = 512;
  Horizon = 194;
  Bottom = 345;
  FirstRow = 19;
  PanelX = 502;
  PanelEnd = 155;
  Speed = 25;
  Sway = 12;
  MeltTicks = 90;
  TickRate = 30;
  TicksPerDay = $1800B0;
  { 30 simulation steps / 18.2065 BIOS ticks, in ten-thousandths. }
  PerTick = 16478;
  OneStep = 10000;
  OnEdge = 64;
  Covered = 128;
  Material = 63;
  Grass = 1;
  Shadow = 2;
  Bird = 4;
  Horse = 5;
  Soldier = 7;
  Shelf = 10;

type
  { Only while the menu owns the artwork buffers. A byte describes one
    projected pixel. Its high bit is the snow on the static EGA page. }
  TRow = array[0..639] of byte;
  PRow = ^TRow;
  TDepth = record NearZ, FarZ: byte end;
  TFlake = record
    X, Y, Ground: word;
    Phase, Fraction, Rate, Z, Melt, Hidden: byte;
    Address: word;
    Target: word;
  end;
  TField = record
    Depth: array[0..63] of TDepth;
    Rows: array[0..349] of word;
    Delta: array[0..127] of shortint;
    Frames, Steps: word;
    Flakes: array[0..Count-1] of TFlake;
  end;
  PField = ^TField;

var
  Field: PField;
  Seed: longint;
  Clock: longint;
  Fraction: word;

{ Independent of the campaign random stream. }
function Roll(N: word): word;
begin
  Seed := Seed * $08088405 + 1;
  Roll := (longint(word(Seed shr 16)) * N) shr 16
end;

procedure Spawn(var F: TFlake; Initial: boolean);
var
  D: byte;
begin
  with F do
  begin
    X := 4 + Roll(631);
    Ground := Horizon + Roll(Bottom - Horizon + 1);
    if X >= PanelX then Y := PanelEnd + 1 else Y := FirstRow;
    if Initial then Inc(Y, Roll(Ground - Y));
    Phase := Roll(128);
    Rate := (Speed * (152 + Ground - Horizon)) shr 8 + Roll(5);
    if Rate > TickRate then Rate := TickRate;
    Fraction := Roll(TickRate);
    D := Roll(116);
    { Projected depth relative to row 154. Some snow is in front of both figures. }
    if D < 81 then Z := Ground - Horizon + D else Z := Bottom - 154;
    Melt := 0;
    Hidden := 0;
    if Initial then Address := 0
  end
end;

function Aligned(Bank: byte): pointer;
var
  P: pointer;
begin
  P := Game.Runtime.PictureBanks[Bank];
  Aligned := Ptr(Seg(P^) + (Ofs(P^) + 15) shr 4, 0)
end;

{ LAPFLAKE contains 64 depth intervals and (length,material) runs of
  the approved 640x350 title mask. Five banks hold 70 scan lines each. }
procedure ReadMask;
var
  PackedMask: pointer;
  I, J, Base, RunLength: word;
begin
  Field := Aligned(5);
  PackedMask := Game.Runtime.PictureBanks[10];
  LoadResourceFile(PackedMask, 'LAPFLAKE.PIC');
  Move(PackedMask^, Field^.Depth, SizeOf(Field^.Depth));
  for I := 0 to 4 do
  begin
    Base := Seg(Aligned(I)^);
    for J := 0 to 69 do Field^.Rows[I*70+J] := Base + J*40
  end;
  asm
    push ds
    les bx,Field
    add bx,TField.Rows
    lds si,PackedMask
    add si,128
    xor cx,cx
    mov dx,350
  @Row:
    push es
    mov es,es:[bx]
    xor di,di
  @Run:
    or cx,cx
    jnz @Paint
    lodsw
    mov cl,al
    mov al,ah
  @Paint:
    mov RunLength,cx
    add cx,di
    cmp cx,640
    ja @Split
    mov cx,RunLength
    rep stosb
    cmp di,640
    jb @Run
    jmp @Next
  @Split:
    sub cx,640
    push cx
    mov cx,640
    sub cx,di
    rep stosb
    pop cx
  @Next:
    pop es
    add bx,2
    dec dx
    jnz @Row
    pop ds
  end
end;

function Swing(P: integer): integer;
begin
  P := P and 127;
  if P >= 64 then P := 127 - P;
  if P < 32 then P := Sqr(P) shr 5 else P := 63 - Sqr(63-P) shr 5;
  Swing := (P * Sway) shr 5
end;

procedure BeginSnow;
var
  I: integer;
begin
  ReadMask;
  Seed := 4121;
  for I := 0 to 127 do Field^.Delta[I] := Swing(I+1) - Swing(I);
  for I := 0 to Count-1 do Spawn(Field^.Flakes[I], true);
  Field^.Frames := 0;
  Field^.Steps := 0;
  Fraction := 0;
  Clock := MemL[$40:$6C]
end;

{ Write mode 2, read mode 1. Compare with white so that a flake is
  visible against a white wall too. }
procedure DrawingMode;
begin
  PortW[$3C4] := $0F02;
  PortW[$3CE] := $0F02;
  PortW[$3CE] := $0F07;
  PortW[$3CE] := $0A05
end;

{ Compose on page zero. Save one background byte per flake in unused
  EGA memory after that page. Copy both old and new positions only
  when all flakes are ready, then undo the temporary dots. }
procedure Paint;
begin
  asm
    push ds
    mov ax,$A000
    mov es,ax
    lds si,Field
    add si,TField.Flakes
    mov dx,$3CE
    mov ax,$0105
    out dx,ax
    mov bx,ScreenBytes
  @Save:
    xor di,di
    cmp byte ptr [si+TFlake.Hidden],0
    jne @Skip
    mov ax,[si+TFlake.Y]
    imul di,ax,80
    mov ax,[si+TFlake.X]
    shr ax,3
    add di,ax
    mov al,es:[di]
    mov es:[bx],al
  @Skip:
    mov [si+TFlake.Target],di
    inc bx
    add si,TYPE TFlake
    cmp si,TYPE TField
    jb @Save
    mov ax,$0A05
    out dx,ax
    xor si,si
    add si,TField.Flakes
  @Draw:
    mov di,[si+TFlake.Target]
    or di,di
    jz @Pass
    mov cl,byte ptr [si+TFlake.X]
    and cl,7
    mov ax,$8008
    shr ah,cl
    out dx,ax
    test es:[di],ah
    mov al,15
    jz @White
    mov al,11
  @White:
    mov es:[di],al
  @Pass:
    add si,TYPE TFlake
    cmp si,TYPE TField
    jb @Draw
    mov ax,$FF08
    out dx,ax
    mov ax,$0105
    out dx,ax
    xor si,si
    add si,TField.Flakes
  @Show:
    mov di,[si+TFlake.Address]
    or di,di
    jz @New
    mov al,es:[di]
    mov es:[di+$8000],al
  @New:
    mov di,[si+TFlake.Target]
    mov [si+TFlake.Address],di
    or di,di
    jz @Next
    mov al,es:[di]
    mov es:[di+$8000],al
  @Next:
    add si,TYPE TFlake
    cmp si,TYPE TField
    jb @Show
    xor si,si
    add si,TField.Flakes
    mov bx,ScreenBytes
  @Restore:
    mov di,[si+TFlake.Target]
    or di,di
    jz @Hidden
    mov al,es:[bx]
    mov es:[di],al
  @Hidden:
    inc bx
    add si,TYPE TFlake
    cmp si,TYPE TField
    jb @Restore
    pop ds
    mov ax,5
    out dx,ax
    mov ax,2
    out dx,ax
  end;
  Inc(Field^.Frames)
end;

function Row(Y: word): PRow;
begin
  Row := Ptr(Field^.Rows[Y], 0)
end;

function Supported(X, Y, Z: word): boolean;
var
  C: byte;
begin
  C := Row(Y)^[X];
  with Field^.Depth[C and Material] do
    Supported := (C and Material >= Shelf) and (C and Covered = 0) and
      (Z >= NearZ) and (Z <= FarZ) and
      ((C and OnEdge <> 0) or (Row(Y+1)^[X] and Covered <> 0))
end;

procedure Land(X, Y: word);
var
  Addr: word;
  Bit, Ink: byte;
begin
  if Row(Y)^[X] and Material = Shadow then Ink := 7 else Ink := 15;
  Row(Y)^[X] := Row(Y)^[X] or Covered;
  Addr := Y * 80 + X shr 3;
  Bit := $80 shr (X and 7);
  asm
    mov ax,$A000
    mov es,ax
    mov di,Addr
    mov ah,Bit
    mov al,8
    mov dx,$3CE
    out dx,ax
    test es:[di],ah
    mov al,Ink
    jz @Put
    mov al,7
  @Put:
    mov bl,al
    mov es:[di],al
    mov es:[di+$8000],bl
  end
end;

procedure Contact(var F: TFlake);
var
  C, K: byte;
  Other: integer;
begin
  with F do
  begin
    C := Row(Y)^[X];
    K := C and Material;
    if K >= Shelf then
    begin
      if C and Covered = 0 then
      begin
        { The first two layers stick. A higher pile may spill one dot sideways. }
        Other := X;
        if (Row(Y+1)^[X] and Covered <> 0) and (Row(Y+2)^[X] and Covered <> 0) then
        begin
          if Odd(Phase) then Inc(Other) else Dec(Other);
          if not Supported(Other,Y+1,Z) then Other := 2*X-Other;
          if not Supported(Other,Y+1,Z) then Other := X
        end;
        Land(Other, Y+Ord(Other<>X))
      end
    end
    else if K in [Bird,Horse,Soldier] then
    begin
      Melt := MeltTicks;
      Exit
    end
    else if K in [Grass,Shadow] then
    begin
      if C and Covered = 0 then Land(X,Y)
      else
      begin
        if Odd(Phase) then Other := X+1 else Other := X-1;
        if not (Row(Ground)^[Other] in [Grass,Shadow]) then Other := 2*X-Other;
        if Row(Ground)^[Other] in [Grass,Shadow] then Land(Other,Ground)
      end
    end;
    Spawn(F, false)
  end
end;

{ DS points at the aligned work bank. ES addresses one mask row.
  Only a contact with the scene or an expired flake calls Pascal. }
procedure Step;
begin
  asm
    push ds
    lds si,Field
    add si,TField.Flakes
  @Next:
    cmp byte ptr [si+TFlake.Melt],0
    je @Move
    dec byte ptr [si+TFlake.Melt]
    jnz @Continue
    jmp @Renew
  @Move:
    mov al,[si+TFlake.Rate]
    add [si+TFlake.Fraction],al
    cmp byte ptr [si+TFlake.Fraction],TickRate
    jb @Continue
    sub byte ptr [si+TFlake.Fraction],TickRate
    xor bx,bx
    mov bl,[si+TFlake.Phase]
    inc byte ptr [si+TFlake.Phase]
    and byte ptr [si+TFlake.Phase],127
    mov al,byte ptr [bx+TField.Delta]
    cbw
    add ax,[si+TFlake.X]
    cmp ax,4
    jb @KeepX
    cmp ax,634
    ja @KeepX
    mov [si+TFlake.X],ax
  @KeepX:
    mov di,[si+TFlake.X]
    mov dx,[si+TFlake.Y]
    mov byte ptr [si+TFlake.Hidden],0
    cmp di,PanelX
    jb @Check
    cmp dx,PanelEnd
    jbe @Hide
  @Check:
    mov bx,dx
    shl bx,1
    mov es,word ptr [bx+TField.Rows]
    mov al,es:[di]
    mov ah,al
    and al,Material
    cmp al,Shadow
    jbe @Floor
    mov bl,al
    xor bh,bh
    shl bx,1
    mov cl,[si+TFlake.Z]
    cmp cl,byte ptr [bx+TField.Depth]
    jb @Hide
    cmp cl,byte ptr [bx+TField.Depth+1]
    ja @Pass
    cmp al,Shelf
    jb @Hit
    test ah,OnEdge
    jnz @Hit
    mov bx,dx
    inc bx
    shl bx,1
    mov es,word ptr [bx+TField.Rows]
    test byte ptr es:[di],Covered
    jnz @Hit
    jmp @Pass
  @Hide:
    inc byte ptr [si+TFlake.Hidden]
    jmp @Pass
  @Floor:
    or al,al
    jz @Pass
    cmp dx,[si+TFlake.Ground]
    jae @Hit
    mov bx,dx
    inc bx
    cmp bx,[si+TFlake.Ground]
    jne @Fall
    shl bx,1
    mov es,word ptr [bx+TField.Rows]
    test byte ptr es:[di],Covered
    jnz @Hit
    jmp @Fall
  @Pass:
    cmp dx,[si+TFlake.Ground]
    jae @Renew
  @Fall:
    inc word ptr [si+TFlake.Y]
    jmp @Continue
  @Hit:
    pop ax
    push ax
    push ds
    push si
    push ds
    push si
    mov ds,ax
    call Contact
    pop si
    pop ds
    jmp @Continue
  @Renew:
    pop ax
    push ax
    push ds
    push si
    push ds
    push si
    mov ds,ax
    push 0
    call Spawn
    pop si
    pop ds
  @Continue:
    add si,TYPE TFlake
    cmp si,TYPE TField
    jb @Next
    pop ds
  end;
  Inc(Field^.Steps)
end;

{ The web runtime ends its startup boost on the first BIOS key read.
  If the keyboard is empty, perform that handshake with a buffered space.
  Never consume a player's pending key. }
procedure FinishStartup; assembler;
asm
  mov ah,1
  int $16
  jnz @Done
  mov cx,$3920
  mov ah,5
  int $16
  or al,al
  jnz @Done
  mov ah,1
  int $16
  jz @Done
  cmp ax,$3920
  jne @Done
  xor ah,ah
  int $16
@Done:
end;

procedure EndSnow;
begin
  { The submenus and the game can now reuse the picture banks. }
  Field := nil
end;

procedure WaitInSnow;
var
  Now: longint;
begin
  if Field = nil then Exit;
  if Field^.Frames = 0 then FinishStartup;
  while not BIOSKeyPressed do
  begin
    Now := MemL[$40:$6C];
    if Now = Clock then Delay(1)
    else
    begin
      if Now < Clock then Dec(Clock,TicksPerDay);
      DrawingMode;
      { Render once for the elapsed interval. Check every crossed pixel,
        including when a slow frame takes more than two BIOS ticks. }
      repeat
        Inc(Clock);
        Inc(Fraction,PerTick);
        repeat
          Step;
          Dec(Fraction,OneStep)
        until Fraction < OneStep
      until (Clock = Now) or BIOSKeyPressed;
      Paint
    end
  end
end;

end.
