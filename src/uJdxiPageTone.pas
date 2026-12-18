unit uJdxiPageTone;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{ De pagina's van de synth-tonen: DIGITAL 1 en 2 (SuperNATURAL synth, drie partials) en ANALOG.

  Een digital-pagina heeft bovenaan de gemeenschappelijke instellingen en de keuze van partial en
  weergave; daaronder TONE (oscillator, filter, amp) of MOD (LFO, modulatie-LFO, modify en de
  partial-schakelaars) van de gekozen partial. Alles past zo op één scherm zonder te schuiven. }

interface

uses
{$IFDEF FPC}
  Classes, SysUtils,
{$ELSE}
  System.Classes, System.SysUtils,
{$ENDIF}
  uStylePage, uToolButton, uJdxiSysEx, uJdxiSession, uJdxiPage;

type
  TJdxiDigitalPage = class(TJdxiPage)
  private
    FPart: Integer;
    FViews: array[0..1] of TJdxiPage;
    FPartialButtons: array[0..2] of TToolButton;
    FViewButtons: array[0..1] of TToolButton;
    FView: Integer;
    procedure PartialClick(Sender: TObject);
    procedure ViewClick(Sender: TObject);
  public
    { Weergave 0 = TONE, 1 = MOD. }
    procedure ShowView(AView: Integer);
    { APart: 0 = digital synth 1, 1 = digital synth 2. Voor Setup zetten. }
    property Part: Integer read FPart write FPart;
    procedure Setup(ASession: TJdxiSession); override;
    procedure SetSelection(AValue: Integer); override;
  end;

  TJdxiAnalogPage = class(TJdxiPage)
  public
    procedure Setup(ASession: TJdxiSession); override;
  end;

implementation

procedure TJdxiDigitalPage.Setup(ASession: TJdxiSession);
var
  lCommon, lPartial, lModify, lI: Integer;
  lX, lTop: Single;
begin
  inherited Setup(ASession);
  lCommon := JdxiDigitalBlock(FPart);
  lPartial := lCommon + JDXI_DIG_PARTIAL;
  lModify := lCommon + JDXI_DIG_MODIFY;

  lX := JDXI_GAP + AddParamPanel(JDXI_GAP, JdxiRowTop(0), 'COMMON', lCommon,
    [$14, $12, $31, $32, $2E, $3C, $0C, $13, $15, $16, $17]) + JDXI_GAP;
  AddPanel(lX, JdxiRowTop(0), JDXI_PAGE_WIDTH - JDXI_GAP - lX, JDXI_PANEL_HEIGHT, 'PARTIAL / VIEW');
  for lI := 0 to 2 do
  begin
    FPartialButtons[lI] := AddButton(lX + 14 + lI * 76, JdxiRowTop(0) + 30, 70, 32,
      IntToStr(lI + 1), PartialClick);
    FPartialButtons[lI].Tag := lI;
  end;
  FViewButtons[0] := AddButton(lX + 14, JdxiRowTop(0) + 72, 108, 32, 'TONE', ViewClick);
  FViewButtons[1] := AddButton(lX + 128, JdxiRowTop(0) + 72, 98, 32, 'MOD', ViewClick);
  FViewButtons[0].Tag := 0;
  FViewButtons[1].Tag := 1;

  lTop := JdxiRowTop(1);
  for lI := 0 to 1 do
  begin
    FViews[lI] := AddSubPage(lTop, JDXI_PAGE_HEIGHT - lTop);
    FViews[lI].Visible := False;
  end;

  // TONE: oscillator, filter en amp van de gekozen partial
  FViews[0].Following := True;
  FViews[0].AddParamPanel(JDXI_GAP, 0, 'OSCILLATOR', lPartial,
    [$00, $01, $34, $03, $04, $06, $05, $2A, $3A, $35, $07, $08, $09]);
  FViews[0].AddParamPanel(JDXI_GAP, JDXI_ROW_PITCH, 'FILTER', lPartial,
    [$0A, $0B, $0C, $0F, $0D, $0E, $14, $10, $11, $12, $13, $39]);
  lX := JDXI_GAP + FViews[0].AddParamPanel(JDXI_GAP, 2 * JDXI_ROW_PITCH, 'AMP', lPartial,
    [$15, $16, $3C, $17, $18, $19, $1A, $1B]) + JDXI_GAP;
  FViews[0].AddParamPanel(lX, 2 * JDXI_ROW_PITCH, 'AFTERTOUCH', lPartial, [$30, $31]);
  FViews[0].Following := False;

  // MOD: LFO's van de gekozen partial, en wat voor de hele toon geldt
  FViews[1].Following := True;
  FViews[1].AddParamPanel(JDXI_GAP, 0, 'LFO', lPartial,
    [$1C, $1E, $1F, $21, $1D, $20, $22, $23, $24, $25]);
  lX := JDXI_GAP + FViews[1].AddParamPanel(JDXI_GAP, JDXI_ROW_PITCH, 'MODULATION LFO', lPartial,
    [$26, $28, $29, $27, $3B, $2C, $2D, $2E, $2F]) + JDXI_GAP;
  FViews[1].Following := False;
  FViews[1].AddParamPanel(lX, JDXI_ROW_PITCH, 'CHARACTER', lCommon, [$34, $35]);
  lX := JDXI_GAP + FViews[1].AddParamPanel(JDXI_GAP, 2 * JDXI_ROW_PITCH, 'MODIFY', lModify,
    [$04, $05, $06, $01, $02, $03]) + JDXI_GAP;
  FViews[1].AddParamPanel(lX, 2 * JDXI_ROW_PITCH, 'PARTIAL SWITCHES', lCommon,
    [$19, $1B, $1D, $1A, $1C, $1E, $1F], JDXI_STEPPER_NARROW);

  ShowView(0);
  SetSelection(0);
end;

procedure TJdxiDigitalPage.SetSelection(AValue: Integer);
var
  lI: Integer;
begin
  inherited SetSelection(AValue);
  for lI := 0 to 2 do
    FPartialButtons[lI].Selected := lI = AValue;
end;

procedure TJdxiDigitalPage.ShowView(AView: Integer);
var
  lI: Integer;
begin
  FView := AView;
  for lI := 0 to 1 do
  begin
    FViews[lI].Visible := lI = AView;
    FViewButtons[lI].Selected := lI = AView;
  end;
  FViews[AView].SessionChanged;
end;

procedure TJdxiDigitalPage.PartialClick(Sender: TObject);
begin
  SetSelection(TToolButton(Sender).Tag);
end;

procedure TJdxiDigitalPage.ViewClick(Sender: TObject);
begin
  ShowView(TToolButton(Sender).Tag);
end;

procedure TJdxiAnalogPage.Setup(ASession: TJdxiSession);
var
  lX: Single;
begin
  inherited Setup(ASession);
  lX := JDXI_GAP + AddParamPanel(JDXI_GAP, JdxiRowTop(0), 'OSCILLATOR', JDXI_BLK_ANALOG,
    [$16, $1F, $17, $18, $19, $1A]) + JDXI_GAP;
  AddParamPanel(lX, JdxiRowTop(0), 'PITCH ENVELOPE', JDXI_BLK_ANALOG, [$1B, $1C, $1D, $1E]);
  AddParamPanel(JDXI_GAP, JdxiRowTop(1), 'FILTER', JDXI_BLK_ANALOG,
    [$20, $21, $23, $22, $24, $29, $25, $26, $27, $28]);
  lX := JDXI_GAP + AddParamPanel(JDXI_GAP, JdxiRowTop(2), 'AMP', JDXI_BLK_ANALOG,
    [$2A, $2B, $2C, $2D, $2E, $2F, $30]) + JDXI_GAP;
  AddParamPanel(lX, JdxiRowTop(2), 'VOICE', JDXI_BLK_ANALOG, [$31, $33, $34, $32, $35, $36]);
  lX := JDXI_GAP + AddParamPanel(JDXI_GAP, JdxiRowTop(3), 'LFO', JDXI_BLK_ANALOG,
    [$0D, $10, $11, $15, $0E, $0F, $12, $13, $14], JDXI_STEPPER_NARROW) + JDXI_GAP;
  AddParamPanel(lX, JdxiRowTop(3), 'LFO MOD CONTROL', JDXI_BLK_ANALOG, [$38, $39, $3A, $3B],
    JDXI_STEPPER_WIDE, JDXI_KNOB_COMPACT);
end;

end.
