unit KBInput;
{$G+,R-,S-,I+,A+}

interface

function ReadCharCode: byte;
function ReadScanCode: byte;
function BIOSKeyPressed: boolean;

implementation

uses Dos, Crt;

function ReadCharCode: byte;
var
  Code: byte;
begin
  Code := Ord(ReadKey);
  ReadCharCode := Code;
  if Code = 0 then Code := Ord(ReadKey);
end;

function ReadScanCode: byte; assembler;
asm
  xor ah, ah
  int $16
  mov al, ah
end;

function BIOSKeyPressed: boolean; assembler;
asm
  xor ah, ah
  mov bl, ah
  inc ah
  int $16
  mov al, bl
  je @KeyResult
  inc al

@KeyResult:
end;

end.
