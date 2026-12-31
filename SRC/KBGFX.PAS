unit KBGfx;
{$G+,R-,S-,A+}

interface

const
  WarningBack = $40;
  ScreenBytes = 80 * 350;
  {$IFDEF LAPLAND}LapTownPicture = 'LAPTOWN.PIC';{$ENDIF}
  BackPage = 32768;
  RimLeft = 1;
  RimRight = 2;
  RimBottom = 3;
  PanelSlot = 4;
  VideoSlots = 7;
  {$IFDEF VRAMTRACE}
  VideoHits: longint = 0;
  VideoMisses: longint = 0;
  VideoRefusals: longint = 0;
  VideoStores: longint = 0;
  VideoBytes: longint = 0;
  {$ENDIF}
  { PicturePage - базовый адрес рисования. Старший бит выбирает
    видеостраницу, остальные биты задают начало области на ней. }
  FieldOrigin = 10 * 80 + 2;
  BattleOrigin = 10 * 80 + 3;
  PanelOrigin = 10 * 80 + 4;
  PanelCovered: byte = 0;
  FieldBuffered: boolean = False;

procedure SetVideoPage(Page: byte);

procedure LoadScreenPicture;

procedure DrawHeader(X, Skip, Attribute: byte; Text: string);
procedure DrawColorText(X: byte; Y: word; Attribute: byte; const Text: string);
procedure DrawDisabledText(X: byte; Y: word; Text: string);

procedure DrawText(Highlighted: boolean; X: byte; Y: word; Text: string);

procedure ClearRectangle(X1, Y1, X2, Y2: word);

procedure DrawPictureTile(Destination: word; Picture: byte);

procedure DrawGrassStrip(Destination: word);

procedure DrawTile(Destination: word; Foreground, Background: byte);

procedure ComposeTile(Picture: byte);

procedure DrawMaskedTile(Destination: word; Foreground, Background: byte);

procedure MirrorTileArt(Picture: byte);

procedure ClearPicturePlanes(Destination: word; Mask: byte);

procedure DrawPicturePlanes(Destination: word; Picture, Mask: byte);

procedure StoreMutantFrames(Packet, Picture: byte);

{ Start and W are in bytes. H and Skip are in scan lines. }
procedure FreeVideo(Slot: byte);
function SaveVideo(Slot: byte; Start: word; W, H: byte): boolean;
function CopyVideo(Slot: byte; Store: boolean; Skip: byte): boolean;

procedure DrawLine(X1, Y1, X2, Y2: word; Color: byte);
procedure DrawScreenFrame;

implementation

uses KBState;

procedure SetVideoPage(Page: byte);
begin
  asm
    mov al, byte ptr [bp + 6]
    mov ah, 5
    int $10
  end;
end;

{ Перед каждой плоскостью записана её длина. }
procedure LoadScreenPicture;
begin
  asm
  mov FieldBuffered, 0
  push bp
  push ds
  mov ax, $a000
  mov es, ax
  xor cx, cx
  lea bx, Game.Runtime.PictureFileName
  mov dx, bx
  mov al, byte ptr [bx]
  xor ah, ah
  add bx, ax
  inc bx
  mov al, 0
  mov byte ptr [bx], al
  inc dx
  mov ax, $3d00
  int $21
  mov bx, ax
  mov di, word ptr Game.Runtime.PicturePage
  lea si, Game.Runtime.PictureBanks
  add si, $10
  mov dx, word ptr [si]
  mov ax, word ptr [si + 2]
  mov ds, ax
  mov si, dx
  mov ax, $802

@ScreenPlane:
  push di
  push si
  mov bp, ax
  mov dx, si
  mov cx, 2
  mov ah, $3f
  int $21
  mov cx, word ptr [si]
  push cx
  and ch, $7f
  mov ah, $3f
  int $21
  mov dx, $3c4
  mov ax, bp
  out dx, ax
  { Плоскость без сжатия занимает 28000 байт. }
  pop dx
  test dh, $80
  jnz @ScreenBlocks
  cmp cx, ScreenBytes
  jne @InvalidPlane
  shr cx, 1
  rep movsw
  jmp @ScreenPlaneDone

@InvalidPlane:
  pop si
  pop di
  jmp @ScreenDone

{ 1..127 - блок байтов, 129..255 - повтор, 128 - повтор с длиной в слове. }
@ScreenBlocks:
  mov dx, si
  add dx, cx
  xor cx, cx
@ScreenBlock:
  lodsb
  mov cl, al
  or al, al
  js @ScreenRun
  shr cx, 1
  jnc @CopyWords
  movsb
@CopyWords:
  rep movsw
  jmp @NextBlock
@ScreenRun:
  and cl, 127
  jnz @RunValue
  lodsw
  xchg ax, cx
@RunValue:
  lodsb
  mov ah, al
  shr cx, 1
  jnc @FillWords
  stosb
@FillWords:
  rep stosw
@NextBlock:
  cmp si, dx
  jb @ScreenBlock

@ScreenPlaneDone:
  mov ax, bp
  pop si
  pop di
  shr ah, 1
  je @ScreenDone
  jmp @ScreenPlane
@ScreenDone:
  mov ah, $3e
  int $21
  pop ds
  pop bp
  end;
  with Game.Runtime do
    if (PictureFileName = 'TITL.PIC') or (PictureFileName = 'YOULOSE.PIC') or
      {$IFDEF LAPLAND}(PictureFileName = LapTownPicture) or{$ENDIF}
      (PictureFileName = 'TOWN.PIC') or (PictureFileName = 'CHARM.PIC') or
      (PictureFileName = 'STATUS.PIC') then
    begin
      DrawScreenFrame;
      { Keep the original junctions with the white frame. }
      if PictureFileName = 'TITL.PIC' then DrawLine(4, 18, 4, 18, 0)
      else if PictureFileName <> 'YOULOSE.PIC' then
      begin
        DrawLine(531, 17, 531, 18, 15);
        DrawLine(532, 17, 532, 18, 15);
        DrawLine(531, 346, 531, 347, 15);
        DrawLine(532, 346, 532, 347, 15);
        if PictureFileName = 'STATUS.PIC' then
        begin
          DrawLine(2, 264, 3, 264, 15);
          DrawLine(2, 265, 3, 265, 15);
          DrawLine(200, 17, 200, 18, 15);
          DrawLine(201, 17, 201, 18, 15);
        end;
      end;
    end;
end;

{ Header positions refer to the start of the whole line. Skip counts
  visible characters before this run, even across changes of colour. }
{ Маска EGA сохраняет соседние пиксели из защелок. }
procedure MaskedGlyphs(Address: word; Invert: byte; Text: string);
begin
  asm
    mov ax, $a000
    mov es, ax
    mov di, Address
    mov dl, Invert
    lea bx, Text
    mov ch, ss:[bx]
    or ch, ch
    jz @Done
  @Char:
    inc bx
    mov al, ss:[bx]
    xor ah, ah
    shl ax, 3
    lea si, Game.Runtime.Font
    add si, ax
    mov cl, 8
  @Row:
    mov al, es:[di]
    lodsb
    xor al, dl
    stosb
    add di, 79
    dec cl
    jnz @Row
    sub di, 639
    dec ch
    jnz @Char
  @Done:
  end;
end;

procedure DrawHeader(X, Skip, Attribute: byte; Text: string);
var
  Start, Mask: word;
  Shift, Ink, Back, Inverse: byte;

  procedure ShiftedGlyphs(Invert: byte);
  begin
    PortW[$3CE] := (Word(255 shr Shift) shl 8) or 8;
    MaskedGlyphs(Start, Invert, Text);
    PortW[$3CE] := (Mask and $00FF) shl 8 or 8;
    MaskedGlyphs(Start + 1, Invert, Text);
  end;

begin
  if X = 2 then
  begin
    Dec(X);
    Shift := 4;
    Mask := $0FF0;
  end
  else if (X = 69) or ((Game.Runtime.PicturePage = FieldOrigin) and (X >= 64)) then
  begin
    Inc(X, 5);
    Shift := 3;
    Mask := $1FE0;
  end
  else
  begin
    Start := Game.Runtime.PicturePage;
    Game.Runtime.PicturePage := Start and BackPage;
    if X + Skip < 80 then
    begin
      if Length(Text) > 80 - X - Skip then Text[0] := Chr(80 - X - Skip);
      DrawColorText(X + Skip, 5, Attribute, Text);
    end;
    Game.Runtime.PicturePage := Start;
    Exit;
  end;
  Inc(X, Skip);
  if X >= 79 then Exit;
  if Length(Text) > 79 - X then Text[0] := Chr(79 - X);
  if Text = '' then Exit;
  Start := (Game.Runtime.PicturePage and BackPage) + 5 * 80 + X;
  if (Attribute = $0F) and (Skip = 0) then
  begin
    PortW[$3C4] := $0F02;
    asm
      mov ax, $a000
      mov es, ax
      mov di, Start
      lea bx, Text
      mov cl, Shift
      mov ch, ss:[bx]
      mov dx, Mask
    @Header:
      inc bx
      mov al, ss:[bx]
      xor ah, ah
      shl ax, 3
      lea si, Game.Runtime.Font
      add si, ax
      push cx
      push bx
      mov ch, 8
    @HeaderRow:
      lodsb
      xor ah, ah
      ror ax, cl
      mov bx, es:[di]
      and bx, dx
      or ax, bx
      stosw
      add di, 78
      dec ch
      jnz @HeaderRow
      pop bx
      sub di, 639
      pop cx
      dec ch
      jnz @Header
    end;
  end
  else
  begin
    { Сдвиг выполняет EGA. Отдельно выводим обе части каждого знака. }
    Ink := Attribute and 15;
    Back := Attribute shr 4;
    PortW[$3CE] := Word(Shift) shl 8 or 3;
    PortW[$3CE] := Word(Back) shl 8;
    PortW[$3CE] := (Word(15 xor Ink xor Back) shl 8) or 1;
    ShiftedGlyphs(0);
    PortW[$3CE] := 1;
    PortW[$3CE] := 0;
    Inverse := Back and not Ink;
    if Inverse <> 0 then
    begin
      PortW[$3C4] := Word(Inverse) shl 8 or 2;
      ShiftedGlyphs(255);
    end;
    PortW[$3CE] := 3;
    PortW[$3CE] := $FF08;
  end;
  PortW[$3CE] := 4;
  PortW[$3C4] := $0F02;
  if (Start + Length(Text) = 5 * 80 + 79) and (Shift = 3) then
  begin
    { Keep the three grey pixels of the right border in plane 3. }
    asm
      mov ax, $0802
      mov dx, $3c4
      out dx, ax
      mov ax, $a000
      mov es, ax
      mov di, 479
      mov cx, 8
    @RightEdge:
      and byte ptr es:[di], $e3
      add di, 80
      loop @RightEdge
      mov ax, $0f02
      out dx, ax
    end;
  end;
end;

{ В строке экрана 80 байт, в знаке 8 строк. }
procedure DrawText(Highlighted: boolean; X: byte; Y: word; Text: string);
begin
  asm
    cmp Y, 8
    jne @GlyphLine
    push word ptr X
    push 0
    push $0F
    push ss
    lea ax, Text
    push ax
    call DrawHeader
    jmp @Done
  @GlyphLine:
    mov bx, sp
    mov ax, $a000
    mov es, ax
    mov ax, 80
    mul Y
    add al, X
    adc ah, 0
    mov di, ax
    add di, word ptr Game.Runtime.PicturePage
    mov cl, byte ptr ss:[bx]
    xor ch, ch
    jcxz @Done
    mov dx, $3c4
    mov ax, $f02
    out dx, ax

  @DrawGlyph:
    mov si, word ptr ss:[bx]
    inc bx
    shr si, 8
    shl si, 3
    add si, offset Game.Runtime.Font
    movsb
    add di, $4f
    movsb
    add di, $4f
    movsb
    add di, $4f
    movsb
    add di, $4f
    movsb
    add di, $4f
    movsb
    add di, $4f
    movsb
    add di, $4f
    movsb
    sub di, 560
    cmp byte ptr [bp + $e], 0
    je @GlyphDone
    push di
    dec di
    mov ax, $402
    out dx, ax
    mov al, $ff
    stosb
    add di, $4f
    stosb
    add di, $4f
    stosb
    add di, $4f
    stosb
    add di, $4f
    stosb
    add di, $4f
    stosb
    add di, $4f
    stosb
    add di, $4f
    stosb
    pop di
    mov ax, $f02
    out dx, ax

  @GlyphDone:
    loop @DrawGlyph
  @Done:
  end;
end;

procedure DrawColorText(X: byte; Y: word; Attribute: byte; const Text: string);
var
  Ink, Back, Mask: byte;
begin
  if Text = '' then Exit;
  if Y = 8 then
  begin
    DrawHeader(X, 0, Attribute, Text);
    Exit;
  end;
  if Attribute = $0F then
  begin
    DrawText(false, X, Y, Text);
    Exit;
  end;
  Ink := Attribute and 15;
  Back := Attribute shr 4;
  { Equal bits of ink and paper are constant on the entire EGA plane. }
  PortW[$3CE] := Word(Back) shl 8;
  PortW[$3CE] := (Word(15 xor Ink xor Back) shl 8) or 1;
  DrawText(false, X, Y, Text);
  PortW[$3CE] := 1;
  PortW[$3CE] := 0;
  Mask := Back and not Ink;
  if Mask <> 0 then
  begin
    PortW[$3C4] := (Word(Mask) shl 8) or 2;
    MaskedGlyphs(Game.Runtime.PicturePage + Y * 80 + X, 255, Text);
  end;
  PortW[$3C4] := $0F02;
end;

procedure DrawDisabledText(X: byte; Y: word; Text: string);
begin
  { Обнуляем плоскость яркости EGA, оставляя маску букв в плоскостях RGB. }
  PortW[$3CE] := $0000;
  PortW[$3CE] := $0801;
  DrawText(false, X, Y, Text);
  PortW[$3CE] := $0001;
end;

procedure ClearRectangle(X1, Y1, X2, Y2: word);
begin
  asm
    mov ax, $a000
    mov es, ax
    mov cl, 4
    mov si, word ptr [bp + 8]
    sub si, word ptr [bp + $c]
    shr si, cl
    mov ax, word ptr [bp + $a]
    mov dx, $50
    mul dx
    mov di, word ptr [bp + $c]
    dec cl
    shr di, cl
    add di, ax
    mov dx, word ptr Game.Runtime.PicturePage
    cmp word ptr [bp + $a], 8
    jne @ClearPage
    sub di, 240
    cmp word ptr [bp + $c], 16
    jne @PageCheck
    dec di
    inc si
  @PageCheck:
    and dx, BackPage
  @ClearPage:
    add di, dx
    mov bx, word ptr [bp + 6]
    sub bx, word ptr [bp + $a]
    inc bx
    mov ax, $f02
    mov dx, $3c4
    out dx, ax
    mov dx, $50
    xor ax, ax

  @ClearScanline:
    push di
    mov cx, si
    rep stosw
    pop di
    add di, dx
    dec bx
    jne @ClearScanline
  end;
end;

procedure DrawPictureTile(Destination: word; Picture: byte);
begin
  asm
    push ds
    mov ax, $a000
    mov es, ax
    lea bx, [bp + 8]
    mov di, word ptr ss:[bx]
    add di, word ptr Game.Runtime.PicturePage
    mov ax, $b40
    mov cl, 4
    lea bx, [bp + 6]
    mov ch, byte ptr ss:[bx]
    mov bl, ch
    shr ch, cl
    and bl, $f
    xor bh, bh
    mul bx
    mov cl, ch
    shl cl, 1
    shl cl, 1
    xor ch, ch
    lea bx, Game.Runtime.PictureBanks
    add bx, cx
    mov si, word ptr [bx]
    add si, ax
    inc bx
    inc bx
    mov ax, word ptr [bx]
    mov ds, ax
    mov ax, $802
    mov bh, 6
    xor ch, ch

  @PortraitPlane:
    push di
    mov dx, $3c4
    out dx, ax
    mov bl, $3c
    mov dx, $44

  @PortraitScanline:
    mov cl, bh
    rep movsw
    add di, dx
    dec bl
    jne @PortraitScanline
    pop di
    shr ah, 1
    jae @PortraitPlane
    pop ds
  end;
end;

procedure DrawGrassStrip(Destination: word);
begin
  { Copy the first eight pixels of each row of tile zero. }
  asm
    push ds
    mov ax, $a000
    mov es, ax
    mov di, Destination
    add di, word ptr Game.Runtime.PicturePage
    lds si, dword ptr Game.Runtime.PictureBanks[0]
    mov dx, $3c4
    mov ax, $802
  @StripPlane:
    out dx, ax
    push di
    mov cx, 60
  @StripRow:
    movsb
    add si, 11
    add di, 79
    loop @StripRow
    pop di
    shr ah, 1
    jnc @StripPlane
    pop ds
  end;
end;

procedure DrawTile(Destination: word; Foreground, Background: byte);
var
  Band: array[0..239] of byte;  { 5 строк по 12 байт для каждой из 4 плоскостей }
begin
  asm
    push bp
    mov ax, $b40
    mov cl, 4
    lea bx, [bp + 8]
    mov ch, byte ptr ss:[bx]
    mov bl, ch
    shr ch, cl
    and bl, $f
    xor bh, bh
    mul bx
    mov cl, ch
    shl cl, 1
    shl cl, 1
    xor ch, ch
    lea bx, Game.Runtime.PictureBanks
    add bx, cx
    mov di, word ptr [bx]
    add di, ax
    mov word ptr Game.Runtime.BlitOverlayOffset, di
    inc bx
    inc bx
    mov ax, word ptr [bx]
    mov word ptr Game.Runtime.BlitOverlaySegment, ax
    mov ax, $b40
    mov cl, 4
    lea bx, [bp + 6]
    mov ch, byte ptr ss:[bx]
    mov bl, ch
    shr ch, cl
    and bl, $f
    xor bh, bh
    mul bx
    mov cl, ch
    shl cl, 1
    shl cl, 1
    xor ch, ch
    lea bx, Game.Runtime.PictureBanks
    add bx, cx
    mov si, word ptr [bx]
    add si, ax
    mov word ptr Game.Runtime.BlitSourceOffset, si
    inc bx
    inc bx
    mov ax, word ptr [bx]
    mov word ptr Game.Runtime.BlitSourceSegment, ax
    mov bx, si
    mov ax, $a000
    mov word ptr Game.Runtime.BlitDestSegment, ax
    lea bp, [bp + $a]
    mov bp, word ptr [bp]
    add bp, word ptr Game.Runtime.PicturePage
    mov word ptr Game.Runtime.BlitDestOffset, bp
    pop bp
    lea di, Band
    push ds
    push bp
    mov bp, word ptr Game.Runtime.BlitDestOffset
    mov bx, word ptr Game.Runtime.BlitOverlayOffset
    mov es, word ptr Game.Runtime.BlitOverlaySegment
    mov si, word ptr Game.Runtime.BlitSourceOffset
    mov ds, word ptr Game.Runtime.BlitSourceSegment
    push 12
  @Block:
    push di
    mov cx, 30
  @Blend:
    { Одна маска на 16 точек для всех плоскостей. Цвет 10 прозрачен. }
    mov dx, [si]
    and dx, [si+1440]
    not dx
    or dx, [si+720]
    or dx, [si+2160]
    jz @Transparent
    cmp dx, $ffff
    je @Solid
    mov ax, es:[bx]
    xor ax, [si]
    and ax, dx
    xor ax, es:[bx]
    mov ss:[di], ax
    mov ax, es:[bx+720]
    xor ax, [si+720]
    and ax, dx
    xor ax, es:[bx+720]
    mov ss:[di+60], ax
    mov ax, es:[bx+1440]
    xor ax, [si+1440]
    and ax, dx
    xor ax, es:[bx+1440]
    mov ss:[di+120], ax
    mov ax, es:[bx+2160]
    xor ax, [si+2160]
    and ax, dx
    xor ax, es:[bx+2160]
    mov ss:[di+180], ax
    jmp @Next
  @Transparent:
    mov ax, es:[bx]
    mov ss:[di], ax
    mov ax, es:[bx+720]
    mov ss:[di+60], ax
    mov ax, es:[bx+1440]
    mov ss:[di+120], ax
    mov ax, es:[bx+2160]
    mov ss:[di+180], ax
    jmp @Next
  @Solid:
    mov ax, [si]
    mov ss:[di], ax
    mov ax, [si+720]
    mov ss:[di+60], ax
    mov ax, [si+1440]
    mov ss:[di+120], ax
    mov ax, [si+2160]
    mov ss:[di+180], ax
  @Next:
    add di, 2
    add si, 2
    add bx, 2
    dec cx
    jz @Done
    jmp @Blend
  @Done:
    { Вывести готовую полосу в EGA по плоскостям. }
    pop di
    push si
    push di
    push bx
    push ds
    push es
    mov si, di
    mov di, bp
    push ss
    pop ds
    mov ax, $a000
    mov es, ax
    mov ax, $802
    mov dx, $3c4
  @Plane:
    out dx, ax
    push di
    mov bl, 5
  @Row:
    mov cx, 6
    rep movsw
    add di, 68
    dec bl
    jne @Row
    pop di
    shr ah, 1
    jnc @Plane
    pop es
    pop ds
    pop bx
    pop di
    pop si
    add bp, 400
    pop ax
    dec ax
    jz @Finish
    push ax
    jmp @Block
  @Finish:
    pop bp
    pop ds
  end;
end;

procedure ComposeTile(Picture: byte);
begin
  asm
    push bp
    mov ax, $b40
    mov cl, 4
    lea bx, [bp + 6]
    mov ch, byte ptr ss:[bx]
    mov bl, ch
    shr ch, cl
    and bl, $f
    xor bh, bh
    mul bx
    mov cl, ch
    shl cl, 1
    shl cl, 1
    xor ch, ch
    lea bx, Game.Runtime.PictureBanks
    add bx, cx
    mov di, word ptr [bx]
    add di, ax
    mov word ptr Game.Runtime.BlitOverlayOffset, di
    inc bx
    inc bx
    mov ax, word ptr [bx]
    mov word ptr Game.Runtime.BlitOverlaySegment, ax
    les bx, dword ptr Game.Runtime.PictureBanks[14*4]
    mov word ptr Game.Runtime.BlitSourceOffset, bx
    mov ax, es
    mov word ptr Game.Runtime.BlitSourceSegment, ax
    lea bx, Game.Runtime.PictureBanks
    mov ax, word ptr [bx]
    add ax, $9d80
    mov word ptr Game.Runtime.BlitDestOffset, ax
    inc bx
    inc bx
    mov ax, word ptr [bx]
    mov word ptr Game.Runtime.BlitDestSegment, ax
    lea di, Game.Runtime.PictureMask
    mov bx, di
    mov si, word ptr Game.Runtime.BlitSourceOffset
    mov ax, ds
    mov es, ax
    mov cx, $168
    xor ax, ax
    rep stosw
    mov di, bx
    mov ds, word ptr Game.Runtime.BlitSourceSegment
    mov bl, 4
    mov bp, 0
    mov dx, $ffff

  @ComposeMaskPlane:
    push di
    not bp
    mov cx, $168
    cmp bp, dx
    je @ComposeInvertedMaskWord
    jmp @ComposeMaskWord

  @ComposeInvertedMaskWord:
    lodsw
    xor ax, dx
    or word ptr es:[di], ax
    inc di
    inc di
    loop @ComposeInvertedMaskWord
    jmp @ComposeMaskPlaneDone

  @ComposeMaskWord:
    lodsw
    or word ptr es:[di], ax
    inc di
    inc di
    loop @ComposeMaskWord

  @ComposeMaskPlaneDone:
    pop di
    dec bl
    jne @ComposeMaskPlane
    mov ax, es
    mov ds, ax
    mov di, word ptr Game.Runtime.BlitDestOffset
    mov bx, word ptr Game.Runtime.BlitSourceOffset
    mov bp, word ptr Game.Runtime.BlitOverlayOffset
    lea si, Game.Runtime.PictureMask
    mov ah, 4

  @ComposePlane:
    push si
    mov al, $3c

  @ComposeScanline:
    push ax
    mov byte ptr Game.Runtime.BlitWordsLeft, 6

  @ComposeWord:
    lodsw
    mov es, word ptr Game.Runtime.BlitSourceSegment
    mov cx, word ptr es:[bx]
    and cx, ax
    not ax
    mov es, word ptr Game.Runtime.BlitOverlaySegment
    mov dx, word ptr es:[bp]
    and ax, dx
    or ax, cx
    mov es, word ptr Game.Runtime.BlitDestSegment
    stosw
    inc bx
    inc bx
    inc bp
    inc bp
    dec byte ptr Game.Runtime.BlitWordsLeft
    jne @ComposeWord
    pop ax
    dec al
    jne @ComposeScanline
    pop si
    dec ah
    jne @ComposePlane
    pop bp
  end;
end;

procedure DrawMaskedTile(Destination: word; Foreground, Background: byte);
begin
  asm
    mov ax, $b40
    mov cl, 4
    lea bx, [bp + 8]
    mov ch, byte ptr ss:[bx]
    mov bl, ch
    shr ch, cl
    and bl, $f
    xor bh, bh
    mul bx
    mov cl, ch
    shl cl, 1
    shl cl, 1
    xor ch, ch
    lea bx, Game.Runtime.PictureBanks
    add bx, cx
    mov si, word ptr [bx]
    add si, ax
    mov word ptr Game.Runtime.BlitSourceOffset, si
    inc bx
    inc bx
    mov ax, word ptr [bx]
    mov word ptr Game.Runtime.BlitSourceSegment, ax
    lea bx, [bp + $a]
    mov ax, word ptr ss:[bx]
    add ax, word ptr Game.Runtime.PicturePage
    mov word ptr Game.Runtime.BlitDestOffset, ax
    lea di, Game.Runtime.PictureMask
    mov bx, di
    mov si, word ptr Game.Runtime.BlitSourceOffset
    mov ax, ds
    mov es, ax
    mov cx, $168
    xor ax, ax
    rep stosw
    mov di, bx
    mov ds, word ptr Game.Runtime.BlitSourceSegment
    mov bl, 4
    mov dx, 0

  @LandscapeMaskPlane:
    push di
    not dx
    mov cx, $168
    cmp dx, $ffff
    je @LandscapeInvertedMaskWord
    jmp @LandscapeMaskWord

  @LandscapeInvertedMaskWord:
    lodsw
    xor ax, dx
    or word ptr es:[di], ax
    inc di
    inc di
    loop @LandscapeInvertedMaskWord
    jmp @LandscapeMaskPlaneDone

  @LandscapeMaskWord:
    lodsw
    or word ptr es:[di], ax
    inc di
    inc di
    loop @LandscapeMaskWord

  @LandscapeMaskPlaneDone:
    pop di
    dec bl
    jne @LandscapeMaskPlane
    lea bx, [bp + 6]
    mov bh, byte ptr ss:[bx]
    mov dx, $3c4
    mov ah, bh
    mov al, 2
    out dx, ax
    cmp ah, 8
    jne @TestPlaneFour
    mov ax, $304
    jmp @SelectReadPlane

  @TestPlaneFour:
    cmp ah, 4
    jne @TestPlaneTwo
    mov ax, $204
    jmp @SelectReadPlane

  @TestPlaneTwo:
    cmp ah, 2
    jne @ReadPlaneZero
    mov ax, $104
    jmp @SelectReadPlane

  @ReadPlaneZero:
    mov ax, 4

  @SelectReadPlane:
    mov dx, $3ce
    out dx, ax
    mov ax, es
    mov ds, ax
    mov ax, $a000
    mov es, ax
    mov di, word ptr Game.Runtime.BlitDestOffset
    lea si, Game.Runtime.PictureMask
    mov bl, $3c

  @LandscapeScanline:
    mov cx, 6

  @LandscapeWord:
    lodsw
    mov dx, word ptr es:[di]
    or ax, dx
    stosw
    loop @LandscapeWord
    add di, $44
    dec bl
    jne @LandscapeScanline
  end;
end;

procedure MirrorTileArt(Picture: byte);
const
  Flip: array[0..255] of byte = (
    0,128,64,192,32,160,96,224,16,144,80,208,48,176,112,240,
    8,136,72,200,40,168,104,232,24,152,88,216,56,184,120,248,
    4,132,68,196,36,164,100,228,20,148,84,212,52,180,116,244,
    12,140,76,204,44,172,108,236,28,156,92,220,60,188,124,252,
    2,130,66,194,34,162,98,226,18,146,82,210,50,178,114,242,
    10,138,74,202,42,170,106,234,26,154,90,218,58,186,122,250,
    6,134,70,198,38,166,102,230,22,150,86,214,54,182,118,246,
    14,142,78,206,46,174,110,238,30,158,94,222,62,190,126,254,
    1,129,65,193,33,161,97,225,17,145,81,209,49,177,113,241,
    9,137,73,201,41,169,105,233,25,153,89,217,57,185,121,249,
    5,133,69,197,37,165,101,229,21,149,85,213,53,181,117,245,
    13,141,77,205,45,173,109,237,29,157,93,221,61,189,125,253,
    3,131,67,195,35,163,99,227,19,147,83,211,51,179,115,243,
    11,139,75,203,43,171,107,235,27,155,91,219,59,187,123,251,
    7,135,71,199,39,167,103,231,23,151,87,215,55,183,119,247,
    15,143,79,207,47,175,111,239,31,159,95,223,63,191,127,255);
begin
  asm
    mov ax, $b40
    mov cl, 4
    lea bx, [bp + 6]
    mov ch, byte ptr ss:[bx]
    mov bl, ch
    shr ch, cl
    and bl, $f
    xor bh, bh
    mul bx
    mov cl, ch
    shl cl, 1
    shl cl, 1
    xor ch, ch
    lea bx, Game.Runtime.PictureBanks
    add bx, cx
    mov di, word ptr [bx]
    add di, ax
    inc bx
    inc bx
    mov ax, word ptr [bx]
    mov es, ax
    lea si, Game.Runtime.PictureMask
    mov dh, 4
    lea bx, Flip

  @MirrorPlane:
    push si
    push si
    push di
    add si, $b
    mov dl, $3c

  @MirrorScanline:
    { Отражаем шесть пар байтов строки через таблицу Flip. }
    mov ax, word ptr es:[di]
    xlat
    xchg ah, al
    xlat
    mov word ptr [si-1], ax
    mov ax, word ptr es:[di+2]
    xlat
    xchg ah, al
    xlat
    mov word ptr [si-3], ax
    mov ax, word ptr es:[di+4]
    xlat
    xchg ah, al
    xlat
    mov word ptr [si-5], ax
    mov ax, word ptr es:[di+6]
    xlat
    xchg ah, al
    xlat
    mov word ptr [si-7], ax
    mov ax, word ptr es:[di+8]
    xlat
    xchg ah, al
    xlat
    mov word ptr [si-9], ax
    mov ax, word ptr es:[di+10]
    xlat
    xchg ah, al
    xlat
    mov word ptr [si-11], ax
    add di, 12
    add si, 12
    dec dl
    jne @MirrorScanline
    pop di
    pop si
    mov cx, $168
    rep movsw
    pop si
    dec dh
    jne @MirrorPlane
  end;
end;

procedure ClearPicturePlanes(Destination: word; Mask: byte);
begin
  asm
    mov ax, $a000
    mov es, ax
    lea bx, [bp + 8]
    mov di, word ptr ss:[bx]
    add di, word ptr Game.Runtime.PicturePage
    lea bx, [bp + 6]
    mov bh, byte ptr ss:[bx]
    mov ax, $802

  @BackgroundPlane:
    test ah, bh
    je @NextBackgroundPlane
    push ax
    push di
    mov dx, $3c4
    out dx, ax
    mov bl, $3c
    mov dx, $44
    xor ax, ax

  @BackgroundScanline:
    mov cx, 6
    rep stosw
    add di, dx
    dec bl
    jne @BackgroundScanline
    pop di
    pop ax

  @NextBackgroundPlane:
    shr ah, 1
    jae @BackgroundPlane
  end;
end;

procedure DrawPicturePlanes(Destination: word; Picture, Mask: byte);
begin
  asm
    push ds
    mov ax, $a000
    mov es, ax
    lea bx, [bp + $a]
    mov di, word ptr ss:[bx]
    add di, word ptr Game.Runtime.PicturePage
    mov ax, $b40
    mov cl, 4
    lea bx, [bp + 8]
    mov ch, byte ptr ss:[bx]
    mov bl, ch
    shr ch, cl
    and bl, $f
    xor bh, bh
    mul bx
    mov cl, ch
    shl cl, 1
    shl cl, 1
    xor ch, ch
    lea bx, Game.Runtime.PictureBanks
    add bx, cx
    mov si, word ptr [bx]
    add si, ax
    inc bx
    inc bx
    mov ax, word ptr [bx]
    mov ds, ax
    lea bx, [bp + 6]
    mov bh, byte ptr ss:[bx]
    mov ax, $802

  @OverlayPlane:
    test ah, bh
    jne @CopyOverlayPlane
    add si, $2d0
    jmp @NextOverlayPlane

  @CopyOverlayPlane:
    push ax
    push di
    mov dx, $3c4
    out dx, ax
    mov ax, 6
    mov bl, $3c
    mov dx, $44

  @OverlayScanline:
    mov cx, ax
    rep movsw
    add di, dx
    dec bl
    jne @OverlayScanline
    pop di
    pop ax

  @NextOverlayPlane:
    shr ah, 1
    jae @OverlayPlane
    pop ds
  end;
end;

procedure StoreMutantFrames(Packet, Picture: byte);
begin
  asm
    push ds
    les di, dword ptr Game.Runtime.PictureBanks[10*4]
    mov al, byte ptr [bp + 6]
    xor ah, ah
    mov dx, $b40
    mul dx
    add di, ax
    push di
    add di, $870
    push es
    mov cx, $168
    xor ax, ax
    rep stosw
    lea dx, Game.Runtime.ReservePictureFileName
    mov bx, dx
    inc dx
    mov al, byte ptr [bx]
    xor ah, ah
    add bx, ax
    inc bx
    mov al, 0
    mov byte ptr [bx], al
    mov ax, $3d01
    int $21
    mov bx, ax
    mov al, byte ptr [bp + 8]
    xor ah, ah
    mov si, $21c0
    mul si
    mov dx, ax
    xor cx, cx
    mov ax, $4201
    int $21
    pop ds
    pop dx
    mov ah, $40
    mov cx, si
    int $21
    mov ah, $3e
    int $21
    pop ds
  end;
end;

procedure CopyBand(Screen, Buffer: word; Width, Height: byte; Store: boolean);
begin
  if (Width = 0) or (Height = 0) then Exit;
  { Write mode 1 copies all four EGA planes. Pack the rows in the
    unused bytes after either screen. Only the screen has a stride. }
  asm
    push ds
    mov ax, $a000
    mov es, ax
    mov ds, ax
    mov dx, $3c4
    mov ax, $0f02
    out dx, ax
    mov dx, $3ce
    mov ax, $0105
    out dx, ax
    mov ah, Height
    mov al, Width
    mov si, Screen
    mov di, Buffer
    xor cx, cx
    mov bx, 80
    sub bl, al
    xor dx, dx
    cmp Store, 0
    jne @Row
    xchg si, di
    xchg bx, dx
  @Row:
    mov cl, al
    rep movsb
    add si, bx
    add di, dx
    dec ah
    jne @Row
    mov dx, $3ce
    mov ax, 5
    out dx, ax
    pop ds
  end;
end;

const
  { The three rim bands must survive replacement of the combat artwork.
    Only the other slots can be released. Sizes are per EGA plane. }
  SideBytes = 4 * 92;
  PoolStart = ScreenBytes + 2 * SideBytes + 80 * 14;
  PoolSize = BackPage - ScreenBytes;
type
  TVideoBlock = record
    Screen, Address: word;
    Width, Height: byte;
  end;
const
  Blocks: array[1..VideoSlots] of TVideoBlock = (
    (Screen: 240 * 80; Address: ScreenBytes; Width: 4; Height: 92),
    (Screen: 240 * 80 + 76; Address: ScreenBytes + SideBytes; Width: 4; Height: 92),
    (Screen: 332 * 80; Address: ScreenBytes + 2 * SideBytes; Width: 80; Height: 14),
    (Screen: 0; Address: 0; Width: 0; Height: 0),
    (Screen: 0; Address: 0; Width: 0; Height: 0),
    (Screen: 0; Address: 0; Width: 0; Height: 0),
    (Screen: 0; Address: 0; Width: 0; Height: 0));

procedure FreeVideo(Slot: byte);
begin
  if (Slot >= PanelSlot) and (Slot <= VideoSlots) then Blocks[Slot].Address := 0;
end;

{ First fit in either page tail. Compare relative lengths so the end
  of the second tail at 65536 never has to fit in a word. }
function FindVideo(Size: word): word;
var
  I: byte;
  Base, Pos, Used: word;
begin
  FindVideo := 0;
  if (Size = 0) or (Size > PoolSize) then Exit;
  Base := 0;
  Pos := PoolStart;
  I := PanelSlot;
  repeat
    if BackPage - Pos < Size then
    begin
      if Base <> 0 then Exit;
      Base := BackPage;
      Pos := ScreenBytes;
      I := PanelSlot;
    end;
    with Blocks[I] do
    begin
      Used := Address - Base - Pos;
      if Used < Size then
      begin
        Inc(Pos, Used + Width * Height);
        I := PanelSlot;
      end
      else Inc(I);
    end;
  until I > VideoSlots;
  FindVideo := Base + Pos;
end;

function CopyVideo(Slot: byte; Store: boolean; Skip: byte): boolean;
begin
  CopyVideo := false;
  if (Slot = 0) or (Slot > VideoSlots) then Exit;
  with Blocks[Slot] do
  begin
    if (Address = 0) or (Skip >= Height) then
    begin
      {$IFDEF VRAMTRACE} Inc(VideoMisses); {$ENDIF}
      Exit;
    end;
    CopyBand(Screen + Skip * 80, Address + Skip * Width, Width, Height - Skip, Store);
    {$IFDEF VRAMTRACE}
    if Store then Inc(VideoStores) else Inc(VideoHits);
    Inc(VideoBytes, Width * (Height - Skip));
    {$ENDIF}
  end;
  CopyVideo := true;
end;

function SaveVideo(Slot: byte; Start: word; W, H: byte): boolean;
begin
  SaveVideo := false;
  if (Slot < PanelSlot) or (Slot > VideoSlots) then Exit;
  with Blocks[Slot] do
  begin
    if (W <> Width) or (H <> Height) then Address := 0;
    if (W = 0) or (H = 0) or (Start >= ScreenBytes) or
       (Start mod 80 + W > 80) or (Start div 80 + H > 350) then
    begin
      Address := 0;
      Exit;
    end;
    if Address = 0 then Address := FindVideo(W * H);
    if Address = 0 then
    begin
      {$IFDEF VRAMTRACE} Inc(VideoRefusals); {$ENDIF}
      Exit;
    end;
    Screen := Start;
    Width := W;
    Height := H;
  end;
  SaveVideo := CopyVideo(Slot, true, 0);
end;

procedure DrawScreenFrame;
var
  I, Color: byte;
begin
  for I := 0 to 3 do
  begin
    if I < 2 then Color := 15 else Color := 7;
    DrawLine(I, I, I, 349 - I, Color);
    DrawLine(639 - I, I, 639 - I, 349 - I, Color);
    DrawLine(I, I, 639 - I, I, Color);
    DrawLine(I, 349 - I, 639 - I, 349 - I, Color);
  end;
  DrawLine(635, 2, 635, 347, 7);
  for I := 13 to 18 do
  begin
    if I in [15, 16] then Color := 15 else Color := 7;
    DrawLine(2, I, 637, I, Color);
  end;
end;

procedure DrawLine(X1, Y1, X2, Y2: word; Color: byte);
begin
  asm
    push ds
    mov ax, $a000
    mov es, ax
    mov dx, $3c4
    mov ax, $f02
    out dx, ax
    mov dx, $3ce
    mov si, $50
    mov ax, word ptr [bp + $c]
    cmp ax, word ptr [bp + 8]
    jbe @OrderedLineY
    xchg word ptr [bp + 8], ax
    mov word ptr [bp + $c], ax

  @OrderedLineY:
    mov ax, word ptr [bp + $e]
    cmp ax, word ptr [bp + $a]
    jbe @OrderedLineX
    xchg word ptr [bp + $a], ax
    mov word ptr [bp + $e], ax

  @OrderedLineX:
    xor al, al
    mov ah, byte ptr [bp + 6]
    out dx, ax
    mov ax, $f01
    out dx, ax
    mov ax, word ptr [bp + $c]
    mov bx, word ptr [bp + $e]
    mov cl, bl
    mul si
    shr bx, 1
    shr bx, 1
    shr bx, 1
    add bx, word ptr Game.Runtime.PicturePage
    add bx, ax
    and cl, 7
    xor cl, 7
    mov ah, 1
    mov di, es
    mov ds, di
    mov dx, word ptr [bp + $e]
    cmp dx, word ptr [bp + $a]
    je @VerticalLine
    mov dx, word ptr [bp + $c]
    cmp dx, word ptr [bp + 8]
    je @HorizontalLine
    jmp @RestoreGraphicsRegisters

  @VerticalLine:
    mov di, word ptr [bp + $c]
    mov dx, word ptr [bp + 8]
    sub dx, di
    inc dx
    push dx
    shl ah, cl
    mov al, 8
    mov dx, $3ce
    out dx, ax
    pop cx

  @VerticalPixel:
    or byte ptr [bx], al
    add bx, si
    loop @VerticalPixel
    jmp @RestoreGraphicsRegisters

  @HorizontalLine:
    mov di, bx
    mov dh, ah
    not dh
    shl dh, cl
    not dh
    mov cx, word ptr [bp + $a]
    and cl, 7
    xor cl, 7
    mov dl, $ff
    shl dl, cl
    mov ax, word ptr [bp + $a]
    mov bx, word ptr [bp + $e]
    mov cl, 3
    shr ax, cl
    shr bx, cl
    mov cx, ax
    sub cx, bx
    mov bx, dx
    mov dx, $3ce
    mov al, 8
    mov si, di
    or bh, bh
    js @FullHorizontalBytes
    or cx, cx
    jne @FirstHorizontalByte
    and bl, bh
    jmp @LastHorizontalByte

  @FirstHorizontalByte:
    mov ah, bh
    out dx, ax
    movsb
    dec cx

  @FullHorizontalBytes:
    mov ah, $ff
    out dx, ax
    rep movsb

  @LastHorizontalByte:
    mov ah, bl
    and ah, $ff
    out dx, ax
    movsb

  @RestoreGraphicsRegisters:
    xor ax, ax
    out dx, ax
    inc ax
    out dx, ax
    mov ax, $ff08
    out dx, ax
    pop ds
  end;
end;

begin
end.
