unit uJdxiFrame;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{ Het hele scherm van de editor: kop met titel, display en tabbladen, de pagina's en het MIDI-paneel.
  Los van het venster, zodat een ander programma (de VSR-880-software) het kan inbouwen. De host
  roept Tick aan (elke 10-20 ms).

  Het MIDI-paneel werkt zoals dat van de VSR-recorder: het zweeft midden boven de pagina's, opent
  bij het opstarten vanzelf als de JD-Xi nog niet te bedienen is, en een klik op een regel lost het
  op (poortregel: volgende poort; de andere: een verse test). }

interface

uses
{$IFDEF FPC}
  Classes, SysUtils, uGfxLcl,
{$ELSE}
  System.Classes, System.SysUtils, System.UITypes, FMX.Types,
{$ENDIF}
  uTheme, uStylePage, uRolandMidiView, uRolandMidiCheck, uStyleLcd, uToolButton, uStylePlatform, uJdxiSysEx, uJdxiSession,
  uJdxiPage, uJdxiPageTone, uJdxiPageDrum, uJdxiPageProgram, uJdxiPageMidi;

const
  JDXI_PAGE_COUNT = 8;
  JDXI_HEADER_HEIGHT = 62;
  JDXI_WIDTH = JDXI_PAGE_WIDTH;
  JDXI_HEIGHT = JDXI_PAGE_HEIGHT + JDXI_HEADER_HEIGHT;

type
  TJdxiFrame = class(TStylePage)
  private
    FSession: TJdxiSession;
    FLcd: TStyleLcd;
    FPages: array[0..JDXI_PAGE_COUNT - 1] of TJdxiPage;
    FTabs: array[0..JDXI_PAGE_COUNT - 1] of TToolButton;
    FMidi: TJdxiMidiPage;
    FChecks: TRolandMidiView;
    FStartMs: Int64;
    FChecksAutoShown: Boolean;
    FAutoShowChecks: Boolean;
    FRevision: Integer;
    FSoundRevision: Integer;
    FActive: Integer;
    procedure TabClick(Sender: TObject);
    procedure ChecksShow(Sender: TObject);
    procedure ChecksClose(Sender: TObject);
    procedure ChecksClick(Sender: TObject; AIndex: Integer);
    procedure UpdateChecks(ANow: Int64);
    procedure ShowStatus;
  public
    procedure Setup(ASession: TJdxiSession);
    procedure ShowPage(AIndex: Integer);
    procedure Tick;
    { Aantal schermen voor de snap-modus: de pagina's, de andere weergaven van DIGITAL en DRUMS en
      het MIDI-paneel. }
    function SnapCount: Integer;
    { Toont scherm AIndex (0 .. SnapCount - 1) voor de snap-modus. }
    procedure ShowSnap(AIndex: Integer);
    { Toont het MIDI-paneel. }
    procedure ShowChecks;
    { False: het MIDI-paneel niet vanzelf openen (bijvoorbeeld bij -snap). Standaard True. }
    property AutoShowChecks: Boolean read FAutoShowChecks write FAutoShowChecks;
  end;

implementation

const
  cTabNames: array[0..JDXI_PAGE_COUNT - 1] of string = ('DIGITAL 1', 'DIGITAL 2', 'ANALOG', 'DRUMS',
    'EFFECTS', 'PROGRAM', 'MIXER', 'MIDI');

procedure TJdxiFrame.Setup(ASession: TJdxiSession);
var
  lI: Integer;
  lDigital: TJdxiDigitalPage;
begin
  FSession := ASession;
  BackColor := clBackground;
  AddText(14, 10, 100, 24, 'JD-Xi', 15, TTextAlign.Leading, True);
  AddText(14, 36, 100, 18, 'editor', 9);
  FLcd := TStyleLcd.Create(Self);
  AddControl(FLcd, 104, 10, 258, 44);
  for lI := 0 to JDXI_PAGE_COUNT - 1 do
  begin
    FTabs[lI] := AddButton(372 + lI * 75, 16, 71, 32, cTabNames[lI], TabClick);
    FTabs[lI].Tag := lI;
  end;

  for lI := 0 to 1 do
  begin
    lDigital := TJdxiDigitalPage.Create(Self);
    lDigital.Part := lI;
    FPages[lI] := lDigital;
  end;
  FPages[2] := TJdxiAnalogPage.Create(Self);
  FPages[3] := TJdxiDrumPage.Create(Self);
  FPages[4] := TJdxiEffectsPage.Create(Self);
  FPages[5] := TJdxiProgramPage.Create(Self);
  FPages[6] := TJdxiMixerPage.Create(Self);
  FMidi := TJdxiMidiPage.Create(Self);
  FPages[7] := FMidi;
  FMidi.OnShowChecks := ChecksShow;
  for lI := 0 to JDXI_PAGE_COUNT - 1 do
  begin
    FPages[lI].Visible := False;
    AddControl(FPages[lI], 0, JDXI_HEADER_HEIGHT, JDXI_PAGE_WIDTH, JDXI_PAGE_HEIGHT);
    FPages[lI].Setup(FSession);
  end;

  // het MIDI-paneel, midden boven de pagina's (als laatste gemaakt, dus bovenop)
  FChecks := TRolandMidiView.Create(Self);
  FChecks.Parent := Self;
  FChecks.Title := 'MIDI SETUP';
  FChecks.OkText := 'ALL SETTINGS OK - YOU CAN CLOSE THIS SCREEN';
  FChecks.NotOkText := 'THE JD-XI CANNOT BE CONTROLLED YET';
  FChecks.OnCheckClick := ChecksClick;
  FChecks.OnClose := ChecksClose;
  FChecks.Visible := False;

  AutoShowChecks := True;
  FStartMs := NowMs;
  FRevision := -1;
  FSoundRevision := -1;
  FActive := -1;
  ShowPage(5);                               // PROGRAM; het MIDI-paneel komt erover als dat nodig is
  ShowStatus;
end;

procedure TJdxiFrame.ShowPage(AIndex: Integer);
var
  lI: Integer;
begin
  FActive := AIndex;
  for lI := 0 to JDXI_PAGE_COUNT - 1 do
  begin
    FPages[lI].Visible := lI = AIndex;
    FTabs[lI].Selected := lI = AIndex;
  end;
  FPages[AIndex].SessionChanged;
end;

function TJdxiFrame.SnapCount: Integer;
begin
  Result := 12;
end;

procedure TJdxiFrame.ShowSnap(AIndex: Integer);
begin
  FChecks.Visible := False;
  case AIndex of
    0, 1:
      begin
        ShowPage(0);
        TJdxiDigitalPage(FPages[0]).ShowView(AIndex);
      end;
    2: ShowPage(1);
    3: ShowPage(2);
    4, 5, 6:
      begin
        ShowPage(3);
        TJdxiDrumPage(FPages[3]).ShowView(AIndex - 4);
      end;
    11:
      begin
        ShowPage(5);
        ShowChecks;
      end;
  else
    ShowPage(AIndex - 3);
  end;
end;

procedure TJdxiFrame.TabClick(Sender: TObject);
begin
  ShowPage(TToolButton(Sender).Tag);
end;

procedure TJdxiFrame.ShowChecks;
const
  cWidth = 370;                              // de breedte van het VSR-tabblad
var
  lHeight: Single;
begin
  UpdateChecks(NowMs);
  lHeight := 66 + 62 * Length(FChecks.Checks); // kop, regels en eindmelding (zie uRolandMidiView)
  PlaceControl(FChecks, (JDXI_WIDTH - cWidth) / 2, JDXI_HEADER_HEIGHT + (JDXI_PAGE_HEIGHT - lHeight) / 2,
    cWidth, lHeight);
  FChecks.Visible := True;
  FChecks.BringToFront;
  FSession.Watch.AskSoon(NowMs);             // meteen een verse controle
end;

procedure TJdxiFrame.ChecksShow(Sender: TObject);
begin
  ShowChecks;
end;

procedure TJdxiFrame.ChecksClose(Sender: TObject);
begin
  FChecks.Visible := False;
end;

{ Poortregel: de volgende poort; Data Request: het programmablok lezen; de andere: een verse test. }
procedure TJdxiFrame.ChecksClick(Sender: TObject; AIndex: Integer);
begin
  if AIndex = 0 then
    FSession.Watch.CyclePort(NowMs)
  else if (AIndex = JDXI_CHECK_DATA) and FSession.Connected then
    FSession.RequestBlocks(JDXI_BLK_PRG_COMMON, 1)
  else
    FSession.Watch.RunTest(NowMs);
  UpdateChecks(NowMs);
end;

procedure TJdxiFrame.UpdateChecks(ANow: Int64);
begin
  FChecks.SetChecks(JdxiMidiChecks(FSession, ANow));
end;

procedure TJdxiFrame.ShowStatus;
var
  lLine, lName: string;
begin
  if FSession.Connected and FSession.Identified then
    lLine := 'CONNECTED'
  else if FSession.Connected then
    lLine := 'PORTS OPEN'
  else
    lLine := 'NOT CONNECTED';
  case FActive of
    0, 1: lName := FSession.Sound.NameOf(JdxiDigitalBlock(FActive));
    2: lName := FSession.Sound.NameOf(JDXI_BLK_ANALOG);
    3: lName := FSession.Sound.NameOf(JDXI_BLK_DRUM_COMMON);
  else
    lName := FSession.Sound.NameOf(JDXI_BLK_PRG_COMMON);
  end;
  FLcd.SetLines(lLine + '  ' + lName, FSession.Status);
end;

procedure TJdxiFrame.Tick;
var
  lNow: Int64;
begin
  lNow := NowMs;
  FSession.Poll(lNow);
  // de verbinding alleen bewaken zolang het paneel open is, of in de eerste seconden
  FSession.Watch.Tick(lNow, FChecks.Visible or (AutoShowChecks and not FChecksAutoShown));
  if FChecks.Visible then
    UpdateChecks(lNow);
  if AutoShowChecks and not FChecksAutoShown and (lNow - FStartMs >= 1500) then
  begin
    FChecksAutoShown := True;
    UpdateChecks(lNow);
    if not MidiChecksAllOk(FChecks.Checks) then
      ShowChecks;
  end;
  FMidi.Tick;
  if (FRevision <> FSession.Revision) or (FSoundRevision <> FSession.Sound.Revision) then
  begin
    FRevision := FSession.Revision;
    FSoundRevision := FSession.Sound.Revision;
    FPages[FActive].SessionChanged;
  end;
  ShowStatus;
end;

end.
