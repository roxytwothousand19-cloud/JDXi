unit uJdxiParams;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{ De parameters van de JD-Xi per soort blok (MIDI Implementation, blz. 8-14): offset in het blok,
  grootte, opschrift op het scherm, bereik en de namen van de waarden. Gereserveerde adressen
  staan er niet in. Geen UI en geen MIDI.

  Een waarde is altijd de ruwe waarde uit de tabel ("raw"). Op het scherm wordt een getal getoond
  als (raw - Center) div Scale; een lijst toont de naam die bij de ruwe waarde hoort. }

interface

uses
{$IFDEF FPC}
  SysUtils,
{$ELSE}
  System.SysUtils,
{$ENDIF}
  uJdxiSysEx;

type
  TJdxiStrings = array of string;

  TJdxiParamKind = (
    jpNumber,     // getal, als knop
    jpList,       // een naam per ruwe waarde, als stepper
    jpChar);      // een teken van een naam (32..127)

  TJdxiParam = record
    Block: TJdxiBlockKind;
    Offset: Integer;           // in het blok, 7 bits per adresbyte ("01 0D" = 141)
    Size: Integer;             // 1 = een byte; 2 of 4 = zoveel nibbles ("#" in de tabel)
    Caption: string;           // opschrift op het scherm, hooguit ongeveer 10 tekens
    Kind: TJdxiParamKind;
    Min: Integer;              // ruwe waarden
    Max: Integer;
    Center: Integer;           // ruwe waarde die als 0 getoond wordt
    Scale: Integer;            // getoond = (raw - Center) div Scale; meestal 1
    Items: TJdxiStrings;       // jpList: de namen
    Raws: array of Integer;    // jpList: de ruwe waarde per naam
  end;

const
  JDXI_NAME_LEN = 12;
  JDXI_EFX_PARAMS = 32;
  JDXI_DELAY_PARAMS = 24;
  JDXI_REVERB_PARAMS = 24;
  JDXI_WMT_LAYERS = 4;

  { Vaste offsets die de schermen en tests gebruiken }
  JDXI_OFS_EFX_PARAM = $11;            // EFX1/EFX2 parameter 1; elke volgende 4 verder
  JDXI_OFS_DELAY_PARAM = $04;
  JDXI_OFS_REVERB_PARAM = $03;
  JDXI_OFS_PRG_TEMPO = $11;
  JDXI_OFS_PART_SCALE_C = $31;
  JDXI_OFS_DRUM_WMT = $21;             // WMT1; elke volgende laag $1D verder
  JDXI_WMT_STRIDE = $1D;

{ Aantal parameters in de tabel. }
function JdxiParamCount: Integer;
{ Parameter AIndex (0 .. JdxiParamCount - 1). }
function JdxiParamAt(AIndex: Integer): TJdxiParam;
{ De index van de parameter op AOffset in een blok van soort AKind, of -1. }
function JdxiParamIndex(AKind: TJdxiBlockKind; AOffset: Integer): Integer;
{ Zet AValue binnen het bereik van de parameter (en bij een lijst op een bestaande waarde). }
function JdxiClamp(const AParam: TJdxiParam; AValue: Integer): Integer;
{ De positie in de lijst bij ruwe waarde ARaw (0 als hij er niet in staat). }
function JdxiItemOfRaw(const AParam: TJdxiParam; ARaw: Integer): Integer;
{ De ruwe waarde bij positie AItem van de lijst. }
function JdxiRawOfItem(const AParam: TJdxiParam; AItem: Integer): Integer;
{ De waarde zoals het scherm hem toont: de naam uit de lijst, het teken of het getal. }
function JdxiValueText(const AParam: TJdxiParam; ARaw: Integer): string;
{ De waarde op de knop bij ruwe waarde ARaw, en andersom. }
function JdxiKnobOfRaw(const AParam: TJdxiParam; ARaw: Integer): Integer;
function JdxiRawOfKnob(const AParam: TJdxiParam; AKnob: Integer): Integer;
{ De beginwaarde: Center als dat binnen het bereik ligt, anders Min; een spatie voor een teken. }
function JdxiDefault(const AParam: TJdxiParam): Integer;
{ Notennaam van MIDI-noot ANote: 60 = C4. }
function JdxiNoteName(ANote: Integer): string;

implementation

var
  GParams: array of TJdxiParam;

const
  cOffOn = 'OFF|ON';
  cSyncNotes = '16|12|8|4|2|1|3/4|2/3|1/2|3/8|1/3|1/4|3/16|1/6|1/8|3/32|1/12|1/16|1/24|1/32';
  cLfoShapes = 'TRI|SIN|SAW|SQR|S&H|RND';
  cOutput = 'EFX1|EFX2|DLY|REV|DIR';
  cVeloCurve = 'FIXED|1|2|3|4|5|6|7';
  cWaveGain = '-6 dB|0 dB|+6 dB|+12 dB';
  cNoteKeys = 'C|C#|D|D#|E|F|F#|G|G#|A|A#|B';
  cNotes: array[0..11] of string = ('C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B');

function JdxiNoteName(ANote: Integer): string;
begin
  Result := cNotes[ANote mod 12] + IntToStr(ANote div 12 - 1);
end;

{ Offset uit twee adresbytes ("01 15"). }
function O(AHigh, ALow: Integer): Integer;
begin
  Result := AHigh * 128 + ALow;
end;

function Split(const AText: string): TJdxiStrings;
var
  lStart, lI: Integer;
begin
  Result := nil;
  lStart := 1;
  for lI := 1 to Length(AText) + 1 do
    if (lI > Length(AText)) or (AText[lI] = '|') then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Copy(AText, lStart, lI - lStart);
      lStart := lI + 1;
    end;
end;

function NewParam(AKind: TJdxiBlockKind; AOffset: Integer; const ACaption: string;
  AParamKind: TJdxiParamKind; AMin, AMax, ACenter: Integer): Integer;
begin
  Result := Length(GParams);
  SetLength(GParams, Result + 1);
  GParams[Result].Block := AKind;
  GParams[Result].Offset := AOffset;
  GParams[Result].Size := 1;
  GParams[Result].Caption := ACaption;
  GParams[Result].Kind := AParamKind;
  GParams[Result].Min := AMin;
  GParams[Result].Max := AMax;
  GParams[Result].Center := ACenter;
  GParams[Result].Scale := 1;
end;

{ Een getal. }
procedure N(AKind: TJdxiBlockKind; AOffset: Integer; const ACaption: string; AMin, AMax: Integer;
  ACenter: Integer = 0);
begin
  NewParam(AKind, AOffset, ACaption, jpNumber, AMin, AMax, ACenter);
end;

{ Een getal met teken: 0 = 64 (-63..+63 of -64..+63). }
procedure S(AKind: TJdxiBlockKind; AOffset: Integer; const ACaption: string; AMin: Integer = 1;
  AMax: Integer = 127);
begin
  NewParam(AKind, AOffset, ACaption, jpNumber, AMin, AMax, 64);
end;

{ Een getal in ASize nibbles. }
procedure NN(AKind: TJdxiBlockKind; AOffset: Integer; const ACaption: string; AMin, AMax, ACenter,
  ASize: Integer; AScale: Integer = 1);
var
  lI: Integer;
begin
  lI := NewParam(AKind, AOffset, ACaption, jpNumber, AMin, AMax, ACenter);
  GParams[lI].Size := ASize;
  GParams[lI].Scale := AScale;
end;

{ Een lijst: de namen in AValues horen bij AMin, AMin + 1, ... }
procedure L(AKind: TJdxiBlockKind; AOffset: Integer; const ACaption: string; AMin: Integer;
  const AValues: string; ASize: Integer = 1; ACenter: Integer = 0);
var
  lI, lJ: Integer;
  lItems: TJdxiStrings;
begin
  lItems := Split(AValues);
  lI := NewParam(AKind, AOffset, ACaption, jpList, AMin, AMin + Length(lItems) - 1, ACenter);
  GParams[lI].Size := ASize;
  SetLength(GParams[lI].Items, Length(lItems));
  SetLength(GParams[lI].Raws, Length(lItems));
  for lJ := 0 to High(lItems) do
  begin
    GParams[lI].Items[lJ] := lItems[lJ];
    GParams[lI].Raws[lJ] := AMin + lJ;
  end;
end;

{ Een lijst met eigen ruwe waarden: 'ruw=naam|ruw=naam'. }
procedure LR(AKind: TJdxiBlockKind; AOffset: Integer; const ACaption, AValues: string);
var
  lI, lJ, lEq: Integer;
  lItems: TJdxiStrings;
begin
  lItems := Split(AValues);
  lI := NewParam(AKind, AOffset, ACaption, jpList, 0, 0, 0);
  SetLength(GParams[lI].Items, Length(lItems));
  SetLength(GParams[lI].Raws, Length(lItems));
  for lJ := 0 to High(lItems) do
  begin
    lEq := Pos('=', lItems[lJ]);
    GParams[lI].Raws[lJ] := StrToInt(Copy(lItems[lJ], 1, lEq - 1));
    GParams[lI].Items[lJ] := Copy(lItems[lJ], lEq + 1, MaxInt);
  end;
  GParams[lI].Min := GParams[lI].Raws[0];
  GParams[lI].Max := GParams[lI].Raws[High(lItems)];
end;

{ Een lijst van getallen AFrom .. ATo bij ruwe waarden AMin ..; AFirst (als niet leeg) is de
  naam van de eerste ruwe waarde, ALast van een extra laatste. }
function Numbers(AFrom, ATo: Integer; const AFirst: string = ''; const ALast: string = ''): string;
var
  lI: Integer;
begin
  Result := AFirst;
  for lI := AFrom to ATo do
  begin
    if Result <> '' then
      Result := Result + '|';
    Result := Result + IntToStr(lI);
  end;
  if ALast <> '' then
    Result := Result + '|' + ALast;
end;

{ Twaalf naamtekens vanaf offset 0. }
procedure Name12(AKind: TJdxiBlockKind);
var
  lI: Integer;
begin
  for lI := 0 to JDXI_NAME_LEN - 1 do
    NewParam(AKind, lI, 'NAME ' + IntToStr(lI + 1), jpChar, 32, 127, 0);
end;

procedure InitSystem;
begin
  NN(jbSystemCommon, $00, 'TUNE', 24, 2024, 1024, 4);
  S(jbSystemCommon, $04, 'KEY SHIFT', 40, 88);
  N(jbSystemCommon, $05, 'LEVEL', 0, 127);
  L(jbSystemCommon, $11, 'CTRL CH', 0, Numbers(1, 16, '', 'OFF'));
  L(jbSystemCommon, $29, 'RX PC', 0, cOffOn);
  L(jbSystemCommon, $2A, 'RX BANK', 0, cOffOn);

  L(jbSystemController, $00, 'TX PC', 0, cOffOn);
  L(jbSystemController, $01, 'TX BANK', 0, cOffOn);
  L(jbSystemController, $02, 'VELOCITY', 0, Numbers(1, 127, 'REAL'));
  L(jbSystemController, $03, 'VELO CURVE', 1, 'LIGHT|MEDIUM|HEAVY');
  S(jbSystemController, $04, 'CURVE OFS', 54, 73);
end;

procedure InitProgram;
var
  lI: Integer;
begin
  Name12(jbProgramCommon);
  N(jbProgramCommon, $10, 'LEVEL', 0, 127);
  NN(jbProgramCommon, JDXI_OFS_PRG_TEMPO, 'TEMPO', 500, 30000, 0, 4, 100);
  L(jbProgramCommon, $16, 'VOCAL FX', 0, 'OFF|VOCODER|AUTO-PITCH');
  L(jbProgramCommon, $1C, 'VFX NUMBER', 0, Numbers(1, 21));
  L(jbProgramCommon, $1D, 'VFX PART', 0, '1|2');
  L(jbProgramCommon, $1E, 'AUTO NOTE', 0, cOffOn);

  N(jbVocalEffect, $00, 'LEVEL', 0, 127);
  S(jbVocalEffect, $01, 'PAN', 0, 127);
  N(jbVocalEffect, $02, 'DLY SEND', 0, 127);
  N(jbVocalEffect, $03, 'REV SEND', 0, 127);
  L(jbVocalEffect, $04, 'OUTPUT', 0, cOutput);
  L(jbVocalEffect, $05, 'AUTO PITCH', 0, cOffOn);
  L(jbVocalEffect, $06, 'TYPE', 0, 'SOFT|HARD|ELECTRIC1|ELECTRIC2');
  L(jbVocalEffect, $07, 'SCALE', 0, 'CHROMATIC|Maj(Min)');
  L(jbVocalEffect, $08, 'KEY', 0,
    'C|Db|D|Eb|E|F|F#|G|Ab|A|Bb|B|Cm|C#m|Dm|D#m|Em|Fm|F#m|Gm|G#m|Am|Bbm|Bm');
  L(jbVocalEffect, $09, 'NOTE', 0, cNoteKeys);
  N(jbVocalEffect, $0A, 'GENDER', 0, 20, 10);
  N(jbVocalEffect, $0B, 'OCTAVE', 0, 2, 1);
  N(jbVocalEffect, $0C, 'BALANCE', 0, 100);
  L(jbVocalEffect, $0D, 'VOCODER', 0, cOffOn);
  L(jbVocalEffect, $0E, 'ENVELOPE', 0, 'SHARP|SOFT|LONG');
  N(jbVocalEffect, $10, 'MIC SENS', 0, 127);
  N(jbVocalEffect, $11, 'SYNTH LVL', 0, 127);
  N(jbVocalEffect, $12, 'MIC MIX', 0, 127);
  L(jbVocalEffect, $13, 'MIC HPF', 0,
    'BYPASS|1000|1250|1600|2000|2500|3150|4000|5000|6300|8000|10000|12500|16000');

  // de namen van de typen staan niet in de MIDI Implementation; volgorde als in de handleiding
  L(jbEffect1, $00, 'TYPE', 0, 'THRU|DISTORTION|FUZZ|COMPRESSOR|BIT CRUSHER');
  N(jbEffect1, $01, 'LEVEL', 0, 127);
  N(jbEffect1, $02, 'DLY SEND', 0, 127);
  N(jbEffect1, $03, 'REV SEND', 0, 127);
  L(jbEffect1, $04, 'OUTPUT', 0, 'DIR|EFX2');
  LR(jbEffect2, $00, 'TYPE', '0=OFF|5=FLANGER|6=PHASER|7=RING MOD|8=SLICER');
  N(jbEffect2, $01, 'LEVEL', 0, 127);
  N(jbEffect2, $02, 'DLY SEND', 0, 127);
  N(jbEffect2, $03, 'REV SEND', 0, 127);
  for lI := 0 to JDXI_EFX_PARAMS - 1 do
  begin
    NN(jbEffect1, JDXI_OFS_EFX_PARAM + 4 * lI, 'PARAM ' + IntToStr(lI + 1), 12768, 52768, 32768, 4);
    NN(jbEffect2, JDXI_OFS_EFX_PARAM + 4 * lI, 'PARAM ' + IntToStr(lI + 1), 12768, 52768, 32768, 4);
  end;

  N(jbDelay, $01, 'LEVEL', 0, 127);
  N(jbDelay, $03, 'REV SEND', 0, 127);
  for lI := 0 to JDXI_DELAY_PARAMS - 1 do
    NN(jbDelay, JDXI_OFS_DELAY_PARAM + 4 * lI, 'PARAM ' + IntToStr(lI + 1), 12768, 52768, 32768, 4);
  N(jbReverb, $01, 'LEVEL', 0, 127);
  for lI := 0 to JDXI_REVERB_PARAMS - 1 do
    NN(jbReverb, JDXI_OFS_REVERB_PARAM + 4 * lI, 'PARAM ' + IntToStr(lI + 1), 12768, 52768, 32768, 4);

  L(jbPart, $00, 'RX CH', 0, Numbers(1, 16));
  L(jbPart, $01, 'SWITCH', 0, cOffOn);
  N(jbPart, $06, 'BANK MSB', 0, 127);
  N(jbPart, $07, 'BANK LSB', 0, 127);
  N(jbPart, $08, 'PROGRAM', 0, 127, -1);
  N(jbPart, $09, 'LEVEL', 0, 127);
  S(jbPart, $0A, 'PAN', 0, 127);
  S(jbPart, $0B, 'COARSE', 16, 112);
  S(jbPart, $0C, 'FINE', 14, 114);
  L(jbPart, $0D, 'MONO/POLY', 0, 'MONO|POLY|TONE');
  L(jbPart, $0E, 'LEGATO', 0, 'OFF|ON|TONE');
  L(jbPart, $0F, 'BEND', 0, Numbers(0, 24, '', 'TONE'));
  L(jbPart, $10, 'PORTAMENTO', 0, 'OFF|ON|TONE');
  L(jbPart, $11, 'PORTA TIME', 0, Numbers(0, 127, '', 'TONE'), 2);
  S(jbPart, $13, 'CUTOFF', 0, 127);
  S(jbPart, $14, 'RESONANCE', 0, 127);
  S(jbPart, $15, 'ATTACK', 0, 127);
  S(jbPart, $16, 'DECAY', 0, 127);
  S(jbPart, $17, 'RELEASE', 0, 127);
  S(jbPart, $18, 'VIB RATE', 0, 127);
  S(jbPart, $19, 'VIB DEPTH', 0, 127);
  S(jbPart, $1A, 'VIB DELAY', 0, 127);
  S(jbPart, $1B, 'OCTAVE', 61, 67);
  S(jbPart, $1C, 'VELO SENS');
  N(jbPart, $21, 'VEL LOW', 1, 127);
  N(jbPart, $22, 'VEL HIGH', 0, 127);
  N(jbPart, $23, 'FADE LOW', 0, 127);
  N(jbPart, $24, 'FADE HIGH', 0, 127);
  L(jbPart, $25, 'MUTE', 0, 'OFF|MUTE');
  N(jbPart, $2B, 'DLY SEND', 0, 127);
  N(jbPart, $2C, 'REV SEND', 0, 127);
  L(jbPart, $2D, 'OUTPUT', 0, cOutput);
  L(jbPart, $2F, 'SCALE', 0,
    'CUSTOM|EQUAL|JUST-MAJ|JUST-MIN|PYTHAGORE|KIRNBERGE|MEANTONE|WERCKMEIS|ARABIC');
  L(jbPart, $30, 'SCALE KEY', 0, cNoteKeys);
  for lI := 0 to 11 do
    S(jbPart, JDXI_OFS_PART_SCALE_C + lI, cNotes[lI], 0, 127);
  L(jbPart, $3D, 'RX PC', 0, cOffOn);
  L(jbPart, $3E, 'RX BANK', 0, cOffOn);
  L(jbPart, $3F, 'RX BEND', 0, cOffOn);
  L(jbPart, $40, 'RX POLY AT', 0, cOffOn);
  L(jbPart, $41, 'RX CH AT', 0, cOffOn);
  L(jbPart, $42, 'RX MOD', 0, cOffOn);
  L(jbPart, $43, 'RX VOLUME', 0, cOffOn);
  L(jbPart, $44, 'RX PAN', 0, cOffOn);
  L(jbPart, $45, 'RX EXPR', 0, cOffOn);
  L(jbPart, $46, 'RX HOLD-1', 0, cOffOn);

  L(jbZone, $03, 'ARPEGGIO', 0, cOffOn);
  S(jbZone, $19, 'ZONE OCT', 61, 67);

  L(jbController, $01, 'GRID', 0, '04_|08_|08L|08H|08t|16_|16L|16H|16t');
  L(jbController, $02, 'DURATION', 0, '30|40|50|60|70|80|90|100|120|FUL');
  L(jbController, $03, 'SWITCH', 0, cOffOn);
  N(jbController, $05, 'STYLE', 0, 127, -1);
  L(jbController, $06, 'MOTIF', 0, 'UP/L|UP/H|UP/_|dn/L|dn/H|dn/_|Ud/L|Ud/H|Ud/_|rn/L|rn/_|PHRASE');
  S(jbController, $07, 'OCTAVE', 61, 67);
  N(jbController, $09, 'ACCENT', 0, 100);
  L(jbController, $0A, 'VELOCITY', 0, Numbers(1, 127, 'REAL'));
end;

procedure InitDigital;
begin
  Name12(jbSnCommon);
  N(jbSnCommon, $0C, 'LEVEL', 0, 127);
  L(jbSnCommon, $12, 'PORTAMENTO', 0, cOffOn);
  N(jbSnCommon, $13, 'PORTA TIME', 0, 127);
  L(jbSnCommon, $14, 'MONO', 0, cOffOn);
  S(jbSnCommon, $15, 'OCTAVE', 61, 67);
  N(jbSnCommon, $16, 'BEND UP', 0, 24);
  N(jbSnCommon, $17, 'BEND DOWN', 0, 24);
  L(jbSnCommon, $19, 'P1 SWITCH', 0, cOffOn);
  L(jbSnCommon, $1A, 'P1 SELECT', 0, cOffOn);
  L(jbSnCommon, $1B, 'P2 SWITCH', 0, cOffOn);
  L(jbSnCommon, $1C, 'P2 SELECT', 0, cOffOn);
  L(jbSnCommon, $1D, 'P3 SWITCH', 0, cOffOn);
  L(jbSnCommon, $1E, 'P3 SELECT', 0, cOffOn);
  L(jbSnCommon, $1F, 'RING', 0, 'OFF|---|ON');
  L(jbSnCommon, $2E, 'UNISON', 0, cOffOn);
  L(jbSnCommon, $31, 'PORTA MODE', 0, 'NORMAL|LEGATO');
  L(jbSnCommon, $32, 'LEGATO', 0, cOffOn);
  N(jbSnCommon, $34, 'ANALOG FEEL', 0, 127);
  N(jbSnCommon, $35, 'WAVE SHAPE', 0, 127);
  N(jbSnCommon, $36, 'CATEGORY', 0, 127);
  L(jbSnCommon, $3C, 'UNI SIZE', 0, '2|4|6|8');

  N(jbSnModify, $01, 'ATK INTV', 0, 127);
  N(jbSnModify, $02, 'REL INTV', 0, 127);
  N(jbSnModify, $03, 'PORTA INTV', 0, 127);
  L(jbSnModify, $04, 'ENV LOOP', 0, 'OFF|FREE-RUN|TEMPO-SYNC');
  L(jbSnModify, $05, 'LOOP SYNC', 0, cSyncNotes);
  L(jbSnModify, $06, 'CHROMATIC', 0, cOffOn);

  L(jbSnPartial, $00, 'WAVE', 0, 'SAW|SQR|PW-SQR|TRI|SINE|NOISE|SUPER-SAW|PCM');
  L(jbSnPartial, $01, 'VARIATION', 0, 'A|B|C');
  S(jbSnPartial, $03, 'PITCH', 40, 88);
  S(jbSnPartial, $04, 'DETUNE', 14, 114);
  N(jbSnPartial, $05, 'PWM DEPTH', 0, 127);
  N(jbSnPartial, $06, 'PW', 0, 127);
  N(jbSnPartial, $07, 'P.ENV ATK', 0, 127);
  N(jbSnPartial, $08, 'P.ENV DEC', 0, 127);
  S(jbSnPartial, $09, 'P.ENV DPT');
  L(jbSnPartial, $0A, 'MODE', 0, 'BYPASS|LPF|HPF|BPF|PKG|LPF2|LPF3|LPF4');
  L(jbSnPartial, $0B, 'SLOPE', 0, '-12 dB|-24 dB');
  N(jbSnPartial, $0C, 'CUTOFF', 0, 127);
  S(jbSnPartial, $0D, 'KEYFOLLOW', 54, 74);
  S(jbSnPartial, $0E, 'ENV VELO');
  N(jbSnPartial, $0F, 'RESONANCE', 0, 127);
  N(jbSnPartial, $10, 'ATTACK', 0, 127);
  N(jbSnPartial, $11, 'DECAY', 0, 127);
  N(jbSnPartial, $12, 'SUSTAIN', 0, 127);
  N(jbSnPartial, $13, 'RELEASE', 0, 127);
  S(jbSnPartial, $14, 'ENV DEPTH');
  N(jbSnPartial, $15, 'LEVEL', 0, 127);
  S(jbSnPartial, $16, 'VELO SENS');
  N(jbSnPartial, $17, 'ATTACK', 0, 127);
  N(jbSnPartial, $18, 'DECAY', 0, 127);
  N(jbSnPartial, $19, 'SUSTAIN', 0, 127);
  N(jbSnPartial, $1A, 'RELEASE', 0, 127);
  S(jbSnPartial, $1B, 'PAN', 0, 127);
  L(jbSnPartial, $1C, 'SHAPE', 0, cLfoShapes);
  N(jbSnPartial, $1D, 'RATE', 0, 127);
  L(jbSnPartial, $1E, 'TEMPO SYNC', 0, cOffOn);
  L(jbSnPartial, $1F, 'SYNC NOTE', 0, cSyncNotes);
  N(jbSnPartial, $20, 'FADE', 0, 127);
  L(jbSnPartial, $21, 'KEY TRIG', 0, cOffOn);
  S(jbSnPartial, $22, 'PITCH');
  S(jbSnPartial, $23, 'FILTER');
  S(jbSnPartial, $24, 'AMP');
  S(jbSnPartial, $25, 'PAN');
  L(jbSnPartial, $26, 'SHAPE', 0, cLfoShapes);
  N(jbSnPartial, $27, 'RATE', 0, 127);
  L(jbSnPartial, $28, 'TEMPO SYNC', 0, cOffOn);
  L(jbSnPartial, $29, 'SYNC NOTE', 0, cSyncNotes);
  N(jbSnPartial, $2A, 'PW SHIFT', 0, 127);
  S(jbSnPartial, $2C, 'PITCH');
  S(jbSnPartial, $2D, 'FILTER');
  S(jbSnPartial, $2E, 'AMP');
  S(jbSnPartial, $2F, 'PAN');
  S(jbSnPartial, $30, 'CUTOFF AT');
  S(jbSnPartial, $31, 'LEVEL AT');
  L(jbSnPartial, $34, 'WAVE GAIN', 0, cWaveGain);
  NN(jbSnPartial, $35, 'PCM WAVE', 0, 16384, 0, 4);
  N(jbSnPartial, $39, 'HPF', 0, 127);
  N(jbSnPartial, $3A, 'SAW DETUNE', 0, 127);
  S(jbSnPartial, $3B, 'RATE CTRL');
  S(jbSnPartial, $3C, 'KEYFOLLOW', 54, 74);
end;

procedure InitAnalog;
begin
  Name12(jbAnalog);
  L(jbAnalog, $0D, 'SHAPE', 0, cLfoShapes);
  N(jbAnalog, $0E, 'RATE', 0, 127);
  N(jbAnalog, $0F, 'FADE', 0, 127);
  L(jbAnalog, $10, 'TEMPO SYNC', 0, cOffOn);
  L(jbAnalog, $11, 'SYNC NOTE', 0, cSyncNotes);
  S(jbAnalog, $12, 'PITCH');
  S(jbAnalog, $13, 'FILTER');
  S(jbAnalog, $14, 'AMP');
  L(jbAnalog, $15, 'KEY TRIG', 0, cOffOn);
  L(jbAnalog, $16, 'WAVE', 0, 'SAW|TRI|PW-SQR');
  S(jbAnalog, $17, 'PITCH', 40, 88);
  S(jbAnalog, $18, 'FINE', 14, 114);
  N(jbAnalog, $19, 'PW', 0, 127);
  N(jbAnalog, $1A, 'PWM DEPTH', 0, 127);
  S(jbAnalog, $1B, 'P.ENV VELO');
  N(jbAnalog, $1C, 'P.ENV ATK', 0, 127);
  N(jbAnalog, $1D, 'P.ENV DEC', 0, 127);
  S(jbAnalog, $1E, 'P.ENV DPT');
  L(jbAnalog, $1F, 'SUB OSC', 0, 'OFF|OCT-1|OCT-2');
  L(jbAnalog, $20, 'FILTER', 0, 'BYPASS|LPF');
  N(jbAnalog, $21, 'CUTOFF', 0, 127);
  S(jbAnalog, $22, 'KEYFOLLOW', 54, 74);
  N(jbAnalog, $23, 'RESONANCE', 0, 127);
  S(jbAnalog, $24, 'ENV VELO');
  N(jbAnalog, $25, 'ATTACK', 0, 127);
  N(jbAnalog, $26, 'DECAY', 0, 127);
  N(jbAnalog, $27, 'SUSTAIN', 0, 127);
  N(jbAnalog, $28, 'RELEASE', 0, 127);
  S(jbAnalog, $29, 'ENV DEPTH');
  N(jbAnalog, $2A, 'LEVEL', 0, 127);
  S(jbAnalog, $2B, 'KEYFOLLOW', 54, 74);
  S(jbAnalog, $2C, 'VELO SENS');
  N(jbAnalog, $2D, 'ATTACK', 0, 127);
  N(jbAnalog, $2E, 'DECAY', 0, 127);
  N(jbAnalog, $2F, 'SUSTAIN', 0, 127);
  N(jbAnalog, $30, 'RELEASE', 0, 127);
  L(jbAnalog, $31, 'PORTAMENTO', 0, cOffOn);
  N(jbAnalog, $32, 'PORTA TIME', 0, 127);
  L(jbAnalog, $33, 'LEGATO', 0, cOffOn);
  L(jbAnalog, $34, 'OCTAVE', 61, '-3|-2|-1|0|+1|+2|+3', 1, 64);
  N(jbAnalog, $35, 'BEND UP', 0, 24);
  N(jbAnalog, $36, 'BEND DOWN', 0, 24);
  S(jbAnalog, $38, 'PITCH');
  S(jbAnalog, $39, 'FILTER');
  S(jbAnalog, $3A, 'AMP');
  S(jbAnalog, $3B, 'RATE');
end;

procedure InitDrums;
var
  lI, lBase: Integer;
  lNotes: string;
begin
  Name12(jbDrumCommon);
  N(jbDrumCommon, $0C, 'KIT LEVEL', 0, 127);

  lNotes := '';
  for lI := 0 to 127 do
  begin
    if lI > 0 then
      lNotes := lNotes + '|';
    lNotes := lNotes + JdxiNoteName(lI);
  end;

  Name12(jbDrumPartial);
  L(jbDrumPartial, $0C, 'ASSIGN', 0, 'MULTI|SINGLE');
  L(jbDrumPartial, $0D, 'MUTE GROUP', 0, Numbers(1, 31, 'OFF'));
  N(jbDrumPartial, $0E, 'LEVEL', 0, 127);
  L(jbDrumPartial, $0F, 'COARSE', 0, lNotes);
  S(jbDrumPartial, $10, 'FINE', 14, 114);
  L(jbDrumPartial, $11, 'RND PITCH', 0,
    '0|1|2|3|4|5|6|7|8|9|10|20|30|40|50|60|70|80|90|100|200|300|400|500|600|700|800|900|1000|1100|1200');
  S(jbDrumPartial, $12, 'PAN', 0, 127);
  N(jbDrumPartial, $13, 'RND PAN', 0, 63);
  S(jbDrumPartial, $14, 'ALT PAN');
  L(jbDrumPartial, $15, 'ENV MODE', 0, 'NO-SUS|SUSTAIN');
  N(jbDrumPartial, $16, 'OUT LEVEL', 0, 127);
  N(jbDrumPartial, $19, 'CHO SEND', 0, 127);
  N(jbDrumPartial, $1A, 'REV SEND', 0, 127);
  L(jbDrumPartial, $1B, 'OUTPUT', 0, cOutput);
  N(jbDrumPartial, $1C, 'BEND', 0, 48);
  L(jbDrumPartial, $1D, 'RX EXPR', 0, cOffOn);
  L(jbDrumPartial, $1E, 'RX HOLD-1', 0, cOffOn);
  L(jbDrumPartial, $20, 'WMT VELO', 0, 'OFF|ON|RANDOM');
  for lI := 0 to JDXI_WMT_LAYERS - 1 do
  begin
    lBase := JDXI_OFS_DRUM_WMT + lI * JDXI_WMT_STRIDE;
    L(jbDrumPartial, lBase + $00, 'SWITCH', 0, cOffOn);
    NN(jbDrumPartial, lBase + $02, 'GROUP ID', 0, 16384, 0, 4);
    NN(jbDrumPartial, lBase + $06, 'WAVE L', 0, 16384, 0, 4);
    NN(jbDrumPartial, lBase + $0A, 'WAVE R', 0, 16384, 0, 4);
    L(jbDrumPartial, lBase + $0E, 'GAIN', 0, '-6|0|+6|+12');
    L(jbDrumPartial, lBase + $0F, 'FXM', 0, cOffOn);
    L(jbDrumPartial, lBase + $10, 'COLOR', 0, '1|2|3|4');
    N(jbDrumPartial, lBase + $11, 'FXM DEPTH', 0, 16);
    L(jbDrumPartial, lBase + $12, 'SYNC', 0, cOffOn);
    S(jbDrumPartial, lBase + $13, 'COARSE', 16, 112);
    S(jbDrumPartial, lBase + $14, 'FINE', 14, 114);
    S(jbDrumPartial, lBase + $15, 'PAN', 0, 127);
    L(jbDrumPartial, lBase + $16, 'RND PAN', 0, cOffOn);
    L(jbDrumPartial, lBase + $17, 'ALT PAN', 0, 'OFF|ON|REV');
    N(jbDrumPartial, lBase + $18, 'LEVEL', 0, 127);
    N(jbDrumPartial, lBase + $19, 'VEL LOW', 1, 127);
    N(jbDrumPartial, lBase + $1A, 'VEL HIGH', 1, 127);
    N(jbDrumPartial, lBase + $1B, 'FADE LOW', 0, 127);
    N(jbDrumPartial, lBase + $1C, 'FADE HIGH', 0, 127);
  end;

  S(jbDrumPartial, O(1, $15), 'DEPTH', 52, 76);
  S(jbDrumPartial, O(1, $16), 'VELO SENS');
  S(jbDrumPartial, O(1, $17), 'T1 VELO');
  S(jbDrumPartial, O(1, $18), 'T4 VELO');
  for lI := 0 to 3 do
    N(jbDrumPartial, O(1, $19 + lI), 'TIME ' + IntToStr(lI + 1), 0, 127);
  for lI := 0 to 4 do
    S(jbDrumPartial, O(1, $1D + lI), 'LEVEL ' + IntToStr(lI));

  L(jbDrumPartial, O(1, $22), 'FILTER', 0, 'OFF|LPF|BPF|HPF|PKG|LPF2|LPF3');
  N(jbDrumPartial, O(1, $23), 'CUTOFF', 0, 127);
  L(jbDrumPartial, O(1, $24), 'CUT CURVE', 0, cVeloCurve);
  S(jbDrumPartial, O(1, $25), 'CUT VELO');
  N(jbDrumPartial, O(1, $26), 'RESONANCE', 0, 127);
  S(jbDrumPartial, O(1, $27), 'RES VELO');
  S(jbDrumPartial, O(1, $28), 'DEPTH');
  L(jbDrumPartial, O(1, $29), 'ENV CURVE', 0, cVeloCurve);
  S(jbDrumPartial, O(1, $2A), 'VELO SENS');
  S(jbDrumPartial, O(1, $2B), 'T1 VELO');
  S(jbDrumPartial, O(1, $2C), 'T4 VELO');
  for lI := 0 to 3 do
    N(jbDrumPartial, O(1, $2D + lI), 'TIME ' + IntToStr(lI + 1), 0, 127);
  for lI := 0 to 4 do
    N(jbDrumPartial, O(1, $31 + lI), 'LEVEL ' + IntToStr(lI), 0, 127);

  L(jbDrumPartial, O(1, $36), 'VELO CURVE', 0, cVeloCurve);
  S(jbDrumPartial, O(1, $37), 'VELO SENS');
  S(jbDrumPartial, O(1, $38), 'T1 VELO');
  S(jbDrumPartial, O(1, $39), 'T4 VELO');
  for lI := 0 to 3 do
    N(jbDrumPartial, O(1, $3A + lI), 'TIME ' + IntToStr(lI + 1), 0, 127);
  for lI := 0 to 2 do
    N(jbDrumPartial, O(1, $3E + lI), 'LEVEL ' + IntToStr(lI + 1), 0, 127);
  L(jbDrumPartial, O(1, $41), 'ONE SHOT', 0, cOffOn);
  S(jbDrumPartial, O(1, $42), 'REL LEVEL', 0, 127);
end;

function JdxiParamCount: Integer;
begin
  Result := Length(GParams);
end;

function JdxiParamAt(AIndex: Integer): TJdxiParam;
begin
  Result := GParams[AIndex];
end;

function JdxiParamIndex(AKind: TJdxiBlockKind; AOffset: Integer): Integer;
var
  lI: Integer;
begin
  for lI := 0 to High(GParams) do
    if (GParams[lI].Block = AKind) and (GParams[lI].Offset = AOffset) then
      Exit(lI);
  Result := -1;
end;

function JdxiItemOfRaw(const AParam: TJdxiParam; ARaw: Integer): Integer;
var
  lI: Integer;
begin
  for lI := 0 to High(AParam.Raws) do
    if AParam.Raws[lI] = ARaw then
      Exit(lI);
  Result := 0;
end;

function JdxiRawOfItem(const AParam: TJdxiParam; AItem: Integer): Integer;
begin
  if Length(AParam.Raws) = 0 then
    Exit(AParam.Min);
  if AItem < 0 then
    AItem := 0
  else if AItem > High(AParam.Raws) then
    AItem := High(AParam.Raws);
  Result := AParam.Raws[AItem];
end;

function JdxiClamp(const AParam: TJdxiParam; AValue: Integer): Integer;
begin
  if AValue < AParam.Min then
    AValue := AParam.Min
  else if AValue > AParam.Max then
    AValue := AParam.Max;
  if AParam.Kind = jpList then
    AValue := JdxiRawOfItem(AParam, JdxiItemOfRaw(AParam, AValue));
  Result := AValue;
end;

function JdxiKnobOfRaw(const AParam: TJdxiParam; ARaw: Integer): Integer;
begin
  Result := (ARaw - AParam.Center) div AParam.Scale;
end;

function JdxiRawOfKnob(const AParam: TJdxiParam; AKnob: Integer): Integer;
begin
  Result := JdxiClamp(AParam, AKnob * AParam.Scale + AParam.Center);
end;

function JdxiValueText(const AParam: TJdxiParam; ARaw: Integer): string;
var
  lValue: Integer;
begin
  case AParam.Kind of
    jpList:
      Result := AParam.Items[JdxiItemOfRaw(AParam, ARaw)];
    jpChar:
      if (ARaw >= 32) and (ARaw <= 126) then
        Result := Char(ARaw)
      else
        Result := ' ';
  else
    begin
      lValue := JdxiKnobOfRaw(AParam, ARaw);
      Result := IntToStr(lValue);
      if (lValue > 0) and ((AParam.Center > 0) or (AParam.Min < 0)) then
        Result := '+' + Result;
    end;
  end;
end;

function JdxiDefault(const AParam: TJdxiParam): Integer;
begin
  if AParam.Kind = jpChar then
    Result := 32
  else if (AParam.Center >= AParam.Min) and (AParam.Center <= AParam.Max) then
    Result := JdxiClamp(AParam, AParam.Center)
  else
    Result := JdxiClamp(AParam, AParam.Min);
end;

initialization
  InitSystem;
  InitProgram;
  InitDigital;
  InitAnalog;
  InitDrums;

end.
