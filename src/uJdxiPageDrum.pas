unit uJdxiPageDrum;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{ De pagina DRUMS: het drumstel (kit) met per toets (36..72) een partial. Bovenaan de keuze van de
  toets en de weergave, daaronder MAIN (toonhoogte, uitgang, filter, versterker), WAVES (de vier
  lagen van de Wave Mix Table) of ENVELOPES (de drie envelopes) van de gekozen toets. }

interface

uses
{$IFDEF FPC}
  Classes, SysUtils, uGfxLcl,
{$ELSE}
  System.Classes, System.SysUtils, System.UITypes, FMX.Types,
{$ENDIF}
  uStylePage, uStyleStepper, uToolButton, uJdxiSysEx, uJdxiParams, uJdxiSession, uJdxiPage;

type
  TJdxiDrumPage = class(TJdxiPage)
  private
    FKey: TStyleStepper;
    FKitName: Integer;
    FViews: array[0..2] of TJdxiPage;
    FViewButtons: array[0..2] of TToolButton;
    FShownNames: string;
    procedure KeyChange(Sender: TObject);
    procedure ViewClick(Sender: TObject);
    procedure UpdateKeyNames;
    procedure BuildMain(APage: TJdxiPage);
    procedure BuildWaves(APage: TJdxiPage);
    procedure BuildEnvelopes(APage: TJdxiPage);
  public
    { Weergave 0 = MAIN, 1 = WAVES, 2 = ENVELOPES. }
    procedure ShowView(AView: Integer);
    procedure Setup(ASession: TJdxiSession); override;
    procedure SessionChanged; override;
    procedure SetSelection(AValue: Integer); override;
  end;

implementation

const
  cViewNames: array[0..2] of string = ('MAIN', 'WAVES', 'ENVELOPES');

{ Offset van een drum-parameter na 01 00 ("01 15" = O1($15)). }
function O1(ALow: Integer): Integer;
begin
  Result := 128 + ALow;
end;

procedure TJdxiDrumPage.Setup(ASession: TJdxiSession);
var
  lI: Integer;
  lTop: Single;
begin
  inherited Setup(ASession);
  AddPanel(JDXI_GAP, JdxiRowTop(0), 440, JDXI_PANEL_HEIGHT, 'KIT');
  FKey := AddStepper(22, JdxiRowTop(0) + 28, 330, 24, 'KEY', 40, KeyChange);
  FKitName := AddText(22, JdxiRowTop(0) + 58, 330, 18, '', 9, TTextAlign.Leading, True);
  AddParamKnob(368, JdxiRowTop(0) + 24, JDXI_BLK_DRUM_COMMON, $0C);
  for lI := 0 to 2 do
  begin
    FViewButtons[lI] := AddButton(22 + lI * 112, JdxiRowTop(0) + 82, 106, 30, cViewNames[lI], ViewClick);
    FViewButtons[lI].Tag := lI;
  end;
  Following := True;
  AddParamPanel(456, JdxiRowTop(0), 'PARTIAL', JDXI_BLK_DRUM_PARTIAL,
    [$0C, $0D, $15, $0E, $10, $12, $1C]);
  Following := False;

  lTop := JdxiRowTop(1);
  for lI := 0 to 2 do
  begin
    FViews[lI] := AddSubPage(lTop, JDXI_PAGE_HEIGHT - lTop);
    FViews[lI].Visible := False;
    FViews[lI].Following := True;
  end;
  BuildMain(FViews[0]);
  BuildWaves(FViews[1]);
  BuildEnvelopes(FViews[2]);

  UpdateKeyNames;
  ShowView(0);
  SetSelection(0);
end;

procedure TJdxiDrumPage.BuildMain(APage: TJdxiPage);
var
  lX: Single;
begin
  lX := JDXI_GAP + APage.AddParamPanel(JDXI_GAP, 0, 'PITCH AND PAN', JDXI_BLK_DRUM_PARTIAL,
    [$0F, $11, O1($41), $13, $14, O1($42)]) + JDXI_GAP;
  APage.AddParamPanel(lX, 0, 'OUTPUT', JDXI_BLK_DRUM_PARTIAL, [$1B, $1D, $1E, $16, $19, $1A]);
  APage.AddParamPanel(JDXI_GAP, JDXI_ROW_PITCH, 'TVF', JDXI_BLK_DRUM_PARTIAL,
    [O1($22), O1($24), O1($29), O1($23), O1($26), O1($25), O1($27), O1($28), O1($2A)]);
  lX := JDXI_GAP + APage.AddParamPanel(JDXI_GAP, 2 * JDXI_ROW_PITCH, 'PITCH ENVELOPE',
    JDXI_BLK_DRUM_PARTIAL, [O1($15), O1($16), O1($17), O1($18)]) + JDXI_GAP;
  lX := lX + APage.AddParamPanel(lX, 2 * JDXI_ROW_PITCH, 'TVA', JDXI_BLK_DRUM_PARTIAL,
    [O1($36), O1($37), O1($38), O1($39)]) + JDXI_GAP;
  APage.AddParamPanel(lX, 2 * JDXI_ROW_PITCH, 'WAVE MIX', JDXI_BLK_DRUM_PARTIAL, [$20]);
end;

procedure TJdxiDrumPage.BuildWaves(APage: TJdxiPage);
const
  cSteppers: array[0..6] of Integer = ($00, $0E, $0F, $10, $12, $16, $17);
  cKnobs: array[0..10] of Integer = ($06, $0A, $18, $15, $13, $14, $11, $19, $1A, $1B, $1C);
  cRowPitch = 89;
var
  lLayer, lI, lBase: Integer;
  lTop: Single;
begin
  APage.AddPanel(JDXI_GAP, 0, JDXI_PAGE_WIDTH - 2 * JDXI_GAP, 3 * JDXI_ROW_PITCH - JDXI_GAP,
    'WAVE MIX TABLE (WAVE L/R: number of the wave, 0 = OFF)');
  for lLayer := 0 to JDXI_WMT_LAYERS - 1 do
  begin
    lBase := JDXI_OFS_DRUM_WMT + lLayer * JDXI_WMT_STRIDE;
    lTop := 24 + lLayer * cRowPitch;
    APage.AddText(18, lTop + 34, 48, 18, 'WMT' + IntToStr(lLayer + 1), 10, TTextAlign.Leading, True);
    for lI := 0 to High(cSteppers) do
      APage.AddParamStepper(66 + (lI div 4) * 132, lTop + 2 + (lI mod 4) * 22, 128, 50,
        JDXI_BLK_DRUM_PARTIAL, lBase + cSteppers[lI], '', 20);
    for lI := 0 to High(cKnobs) do
      APage.AddParamKnob(330 + lI * JDXI_KNOB_COMPACT, lTop, JDXI_BLK_DRUM_PARTIAL,
        lBase + cKnobs[lI], True);
  end;
end;

procedure TJdxiDrumPage.BuildEnvelopes(APage: TJdxiPage);
begin
  APage.AddParamPanel(JDXI_GAP, 0, 'PITCH ENVELOPE', JDXI_BLK_DRUM_PARTIAL,
    [O1($19), O1($1A), O1($1B), O1($1C), O1($1D), O1($1E), O1($1F), O1($20), O1($21)]);
  APage.AddParamPanel(JDXI_GAP, JDXI_ROW_PITCH, 'TVF ENVELOPE', JDXI_BLK_DRUM_PARTIAL,
    [O1($2B), O1($2C), O1($2D), O1($2E), O1($2F), O1($30), O1($31), O1($32), O1($33), O1($34), O1($35)]);
  APage.AddParamPanel(JDXI_GAP, 2 * JDXI_ROW_PITCH, 'TVA ENVELOPE', JDXI_BLK_DRUM_PARTIAL,
    [O1($3A), O1($3B), O1($3C), O1($3D), O1($3E), O1($3F), O1($40)]);
end;

procedure TJdxiDrumPage.UpdateKeyNames;
var
  lI, lKey: Integer;
  lNames, lName: string;
  lLines: TStringList;
begin
  lLines := TStringList.Create;
  try
    for lI := 0 to JDXI_DRUM_KEYS - 1 do
    begin
      lKey := JDXI_DRUM_FIRST_KEY + lI;
      lName := Session.Sound.NameOf(JDXI_BLK_DRUM_PARTIAL + lI);
      lLines.Add(Format('%d  %s  %s', [lKey, JdxiNoteName(lKey), lName]));
    end;
    lNames := lLines.Text;
    if lNames = FShownNames then
      Exit;
    FShownNames := lNames;
    FKey.Items.Assign(lLines);
    FKey.SetIndexSilent(Selection);
  finally
    lLines.Free;
  end;
end;

procedure TJdxiDrumPage.SessionChanged;
begin
  inherited SessionChanged;
  UpdateKeyNames;
  SetText(FKitName, Session.Sound.NameOf(JDXI_BLK_DRUM_COMMON));
end;

procedure TJdxiDrumPage.SetSelection(AValue: Integer);
begin
  inherited SetSelection(AValue);
  FKey.SetIndexSilent(AValue);
end;

procedure TJdxiDrumPage.KeyChange(Sender: TObject);
begin
  SetSelection(FKey.ItemIndex);
end;

procedure TJdxiDrumPage.ShowView(AView: Integer);
var
  lI: Integer;
begin
  for lI := 0 to 2 do
  begin
    FViews[lI].Visible := lI = AView;
    FViewButtons[lI].Selected := lI = AView;
  end;
  FViews[AView].SessionChanged;
end;

procedure TJdxiDrumPage.ViewClick(Sender: TObject);
begin
  ShowView(TToolButton(Sender).Tag);
end;

end.
