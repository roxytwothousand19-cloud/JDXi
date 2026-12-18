unit uJdxiPageProgram;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{ De pagina's van het programma: EFFECTS (effect 1 en 2, delay, reverb), PROGRAM (naam, tempo,
  arpeggio, vocal effect, en het lezen, versturen, openen en bewaren van alles) en MIXER (de vier
  delen: digital 1, digital 2, analog en drums). }

interface

uses
{$IFDEF FPC}
  Classes, SysUtils,
{$ELSE}
  System.Classes, System.SysUtils,
{$ENDIF}
  uStylePage, uStylePlatform, uJdxiSysEx, uJdxiParams, uJdxiSession, uJdxiPage;

type
  TJdxiEffectsPage = class(TJdxiPage)
  public
    procedure Setup(ASession: TJdxiSession); override;
  end;

  TJdxiProgramPage = class(TJdxiPage)
  private
    FFileName: string;
    FStatusText: Integer;
    procedure ReadClick(Sender: TObject);
    procedure SendClick(Sender: TObject);
    procedure OpenClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
  public
    procedure Setup(ASession: TJdxiSession); override;
    procedure SessionChanged; override;
  end;

  TJdxiMixerPage = class(TJdxiPage)
  public
    procedure Setup(ASession: TJdxiSession); override;
  end;

{ De offsets van ACount effectparameters vanaf AFirst, AStride uit elkaar, achter AHead. }
function JdxiEffectOffsets(const AHead: array of Integer; AFirst, ACount: Integer): TJdxiOffsets;

implementation

function JdxiEffectOffsets(const AHead: array of Integer; AFirst, ACount: Integer): TJdxiOffsets;
var
  lI: Integer;
begin
  Result := nil;
  SetLength(Result, Length(AHead) + ACount);
  for lI := 0 to High(AHead) do
    Result[lI] := AHead[lI];
  for lI := 0 to ACount - 1 do
    Result[Length(AHead) + lI] := AFirst + 4 * lI;
end;

procedure TJdxiEffectsPage.Setup(ASession: TJdxiSession);
begin
  inherited Setup(ASession);
  AddParamPanel(JDXI_GAP, JdxiRowTop(0), 'EFFECT 1', JDXI_BLK_PRG_EFX1,
    JdxiEffectOffsets([$00, $04, $01, $02, $03], JDXI_OFS_EFX_PARAM, 10),
    JDXI_STEPPER_WIDE, JDXI_KNOB_COMPACT);
  AddParamPanel(JDXI_GAP, JdxiRowTop(1), 'EFFECT 2', JDXI_BLK_PRG_EFX2,
    JdxiEffectOffsets([$00, $01, $02, $03], JDXI_OFS_EFX_PARAM, 10),
    JDXI_STEPPER_WIDE, JDXI_KNOB_COMPACT);
  AddParamPanel(JDXI_GAP, JdxiRowTop(2), 'DELAY', JDXI_BLK_PRG_DELAY,
    JdxiEffectOffsets([$01, $03], JDXI_OFS_DELAY_PARAM, 14), JDXI_STEPPER_WIDE, JDXI_KNOB_COMPACT);
  AddParamPanel(JDXI_GAP, JdxiRowTop(3), 'REVERB', JDXI_BLK_PRG_REVERB,
    JdxiEffectOffsets([$01], JDXI_OFS_REVERB_PARAM, 15), JDXI_STEPPER_WIDE, JDXI_KNOB_COMPACT);
end;

procedure TJdxiProgramPage.Setup(ASession: TJdxiSession);
var
  lI: Integer;
  lX, lTop: Single;
begin
  inherited Setup(ASession);
  // de naam in twee rijen van zes tekens, zodat PROGRAM ernaast past
  AddPanel(JDXI_GAP, JdxiRowTop(0), 6 * 74 + 22, JDXI_PANEL_HEIGHT, 'PROGRAM NAME');
  for lI := 0 to JDXI_NAME_LEN - 1 do
    AddParamStepper(22 + (lI mod 6) * 74, JdxiRowTop(0) + 30 + (lI div 6) * 32, 68, 0,
      JDXI_BLK_PRG_COMMON, lI);
  AddText(22, JdxiRowTop(0) + 96, 440, 16, 'Scroll or click the arrows to change a letter.', 8);
  lX := 2 * JDXI_GAP + 6 * 74 + 22;
  AddParamPanel(lX, JdxiRowTop(0), 'PROGRAM', JDXI_BLK_PRG_COMMON,
    [$16, $1C, $1D, $1E, $10, JDXI_OFS_PRG_TEMPO], JDXI_STEPPER_NARROW);

  lX := JDXI_GAP + AddParamPanel(JDXI_GAP, JdxiRowTop(1), 'ARPEGGIO', JDXI_BLK_PRG_CONTROLLER,
    [$03, $01, $02, $06, $0A, $05, $07, $09], JDXI_STEPPER_NARROW, JDXI_KNOB_COMPACT) + JDXI_GAP;
  AddParamPanel(lX, JdxiRowTop(1), 'VOCAL EFFECT MIX', JDXI_BLK_PRG_VOCAL,
    [$04, $00, $01, $02, $03], JDXI_STEPPER_NARROW, JDXI_KNOB_COMPACT);

  lX := JDXI_GAP + AddParamPanel(JDXI_GAP, JdxiRowTop(2), 'AUTO PITCH', JDXI_BLK_PRG_VOCAL,
    [$05, $06, $07, $08, $09, $0A, $0B, $0C], JDXI_STEPPER_NARROW) + JDXI_GAP;
  AddParamPanel(lX, JdxiRowTop(2), 'VOCODER', JDXI_BLK_PRG_VOCAL,
    [$0D, $0E, $13, $10, $11, $12], JDXI_STEPPER_NARROW);

  lTop := JdxiRowTop(3);
  AddPanel(JDXI_GAP, lTop, JDXI_PAGE_WIDTH - 2 * JDXI_GAP, JDXI_PANEL_HEIGHT, 'DATA');
  AddButton(22, lTop + 30, 150, 32, 'READ FROM JD-XI', ReadClick);
  AddButton(180, lTop + 30, 150, 32, 'SEND TO JD-XI', SendClick);
  AddButton(338, lTop + 30, 130, 32, 'OPEN .SYX', OpenClick);
  AddButton(476, lTop + 30, 130, 32, 'SAVE .SYX', SaveClick);
  FStatusText := AddText(22, lTop + 72, 900, 16, '', 9);
  AddText(22, lTop + 92, 900, 16, 'Knobs are sent to the JD-Xi while you turn them. ' +
    'READ asks the JD-Xi for everything; SEND puts everything the editor knows in the JD-Xi.', 8);
end;

procedure TJdxiProgramPage.SessionChanged;
begin
  inherited SessionChanged;
  SetText(FStatusText, Session.Status);
end;

procedure TJdxiProgramPage.ReadClick(Sender: TObject);
begin
  Session.RequestAll;
end;

procedure TJdxiProgramPage.SendClick(Sender: TObject);
begin
  if AskYesNo('Send everything the editor knows to the JD-Xi? This replaces the current sound.') then
    Session.SendAll;
end;

procedure TJdxiProgramPage.OpenClick(Sender: TObject);
begin
  if AskOpenFile('Open JD-Xi data', 'syx', FFileName) then
    Session.LoadSyx(FFileName);
end;

procedure TJdxiProgramPage.SaveClick(Sender: TObject);
begin
  if FFileName = '' then
    FFileName := Session.Sound.NameOf(JDXI_BLK_PRG_COMMON) + '.syx';
  if AskSaveFile('Save JD-Xi data', 'syx', FFileName) then
    Session.SaveSyx(FFileName);
end;

procedure TJdxiMixerPage.Setup(ASession: TJdxiSession);
var
  lPart: Integer;
  lX: Single;
begin
  inherited Setup(ASession);
  for lPart := 0 to 3 do
  begin
    lX := JDXI_GAP + AddParamPanel(JDXI_GAP, JdxiRowTop(lPart), JDXI_PART_NAMES[lPart],
      JDXI_BLK_PRG_PART + lPart, [$01, $25, $00, $2D, $0D, $0E, $09, $0A, $2B, $2C, $1B, $0B],
      JDXI_STEPPER_NARROW, JDXI_KNOB_COMPACT) + JDXI_GAP;
    AddParamPanel(lX, JdxiRowTop(lPart), 'ZONE', JDXI_BLK_PRG_ZONE + lPart, [$03, $19],
      JDXI_STEPPER_NARROW, JDXI_KNOB_COMPACT);
  end;
end;

end.
