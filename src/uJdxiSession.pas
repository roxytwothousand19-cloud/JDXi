unit uJdxiSession;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{ De verbinding met de JD-Xi en alles wat ermee gebeurt: de blokken opvragen (RQ1), veranderde
  knoppen live versturen (DT1), alles terugsturen, .syx bewaren en openen. Geen UI en geen eigen
  klok: Poll krijgt de tijd (ms) van de aanroeper. }

interface

uses
{$IFDEF FPC}
  SysUtils, Classes,
{$ELSE}
  System.SysUtils, System.Classes,
{$ENDIF}
  uRolandChannel, uRolandConnection, uRolandWatch, uMidiMessages, uSysExFile, uJdxiSysEx, uJdxiSound,
  uJdxiSettings;

type
  TJdxiSession = class
  private
    FChannel: TRolandChannel;
    FWatch: TRolandWatch;
    FQueue: TRolandSendQueue;
    FSound: TJdxiSound;
    FStatus: string;
    FLog: TStringList;
    FRevision: Integer;
    FLogRevision: Integer;
    FNow: Int64;
    FRequested: array[0..JDXI_BLOCK_COUNT - 1] of Boolean;
    FReadTotal: Integer;
    FReadLeft: Integer;
    FLastAnswer: Int64;
    FAnswered: Boolean;
    FDataAnswered: Boolean;
    FIdentity: Boolean;
    function WatchOpen(Sender: TObject; const AInName, AOutName: string): Boolean;
    procedure ChannelMidi(Sender: TObject; AOutgoing: Boolean; const ABytes: TBytes);
    procedure SoundChange(Sender: TObject; AAddress: Integer; const AData: TBytes);
    procedure SetStatus(const AValue: string);
    procedure MarkAnswered;
    procedure HandleWrite(AAddress: Integer; const AData: TBytes);
  protected
    { Stuurt een bericht meteen naar het apparaat. Virtueel, zodat een test kan meelezen. }
    procedure Transmit(const AMsg: TBytes); virtual;
    function IsConnected: Boolean; virtual;
  public
    Settings: TJdxiSettings;
    constructor Create;
    destructor Destroy; override;
    { Opent de poorten uit Settings, stuurt een Identity Request en leest alles. False als de
      poorten niet open gaan; Status zegt waarom. }
    function Connect: Boolean;
    procedure Disconnect;
    { Verbindt bij het opstarten: de poorten uit Settings, of anders de eerste poort met 'JD-Xi' in de
      naam. Daarna kiest Watch (het MIDI-paneel) de poort; die komt dan ook in Settings. }
    procedure Start(ANowMs: Int64);
    function Connected: Boolean;
    { Verwerkt wat er binnenkomt, stuurt hooguit een wachtend bericht en bewaakt de wachttijd. }
    procedure Poll(ANowMs: Int64);
    { Verwerkt een binnengekomen bericht (ook door tests te gebruiken). }
    procedure Receive(const AMsg: TBytes);

    { Vraagt de Identity Request (F0 7E 7F 06 01 F7). }
    procedure RequestIdentity;
    { Vraagt ACount blokken vanaf AFirst op (een RQ1 per blok). }
    procedure RequestBlocks(AFirst, ACount: Integer);
    { Vraagt alle blokken op: systeem, programma, de vier tonen en het drumstel. }
    procedure RequestAll;
    { Stuurt alle bekende blokken naar de JD-Xi (DT1). Geeft het aantal blokken; 0 zonder
      verbinding of als er niets bekend is. }
    function SendAll: Integer;
    { Leest de DT1-berichten uit een .syx. Geeft het aantal gelezen bytes (0: niets voor de JD-Xi). }
    function LoadSyx(const AFileName: string): Integer;
    { Bewaart de bekende blokken (of alles als er niets bekend is) als DT1-berichten. }
    procedure SaveSyx(const AFileName: string);
    { Stopt het lezen en leegt de wachtrij. }
    procedure Cancel;
    { True zolang er nog opgevraagde blokken ontbreken. }
    function Reading: Boolean;
    procedure AddLog(const ALine: string);

    property Sound: TJdxiSound read FSound;
    property Channel: TRolandChannel read FChannel;
    { De bewaking van de verbinding voor het MIDI-paneel (poort, TX, RX, antwoord). }
    property Watch: TRolandWatch read FWatch;
    property Status: string read FStatus;
    property Log: TStringList read FLog;
    { True als de JD-Xi sinds het verbinden iets heeft teruggestuurd. }
    property Answered: Boolean read FAnswered;
    { True als de Identity Reply van een JD-Xi binnen is. }
    property Identified: Boolean read FIdentity;
    { True als de JD-Xi sinds het verbinden een DT1 heeft gestuurd (dus het device-ID klopt). }
    property DataAnswered: Boolean read FDataAnswered;
    property ReadLeft: Integer read FReadLeft;
    { Telt op als de status verandert; de UI vergelijkt en tekent dan opnieuw. }
    property Revision: Integer read FRevision;
    property LogRevision: Integer read FLogRevision;
  end;

implementation

const
  cIntervalMs = 25;        // de JD-Xi stuurt zelf pakketten met 20 ms ertussen
  cTimeoutMs = 3000;
  cMaxLog = 500;

constructor TJdxiSession.Create;
begin
  inherited Create;
  Settings := JdxiDefaultSettings;
  // alle berichten gaan via Transmit (SendNow) en komen binnen via OnMidi
  FChannel := TRolandChannel.Create(JdxiProfile, JDXI_DEVICE_DEFAULT, cIntervalMs, 'JD-Xi');
  FChannel.OnMidi := ChannelMidi;
  FWatch := TRolandWatch.Create(FChannel);
  FWatch.OnOpen := WatchOpen;
  FQueue := TRolandSendQueue.Create(cIntervalMs);
  FSound := TJdxiSound.Create;
  FSound.OnUserChange := SoundChange;
  FLog := TStringList.Create;
  FStatus := 'Not connected';
end;

destructor TJdxiSession.Destroy;
begin
  FChannel.OnMidi := nil;
  FWatch.Free;
  FChannel.Free;
  FLog.Free;
  FSound.Free;
  FQueue.Free;
  inherited Destroy;
end;

procedure TJdxiSession.SetStatus(const AValue: string);
begin
  FStatus := AValue;
  Inc(FRevision);
end;

procedure TJdxiSession.Transmit(const AMsg: TBytes);
begin
  FChannel.SendNow(AMsg);
end;

function TJdxiSession.IsConnected: Boolean;
begin
  Result := FChannel.Connected;
end;

function TJdxiSession.Connected: Boolean;
begin
  Result := IsConnected;
end;

function TJdxiSession.WatchOpen(Sender: TObject; const AInName, AOutName: string): Boolean;
begin
  Settings.InPort := AInName;
  Settings.OutPort := AOutName;
  Result := Connect;
end;

procedure TJdxiSession.Start(ANowMs: Int64);
begin
  FWatch.SetPorts(Settings.InPort, Settings.OutPort);
  if FWatch.PreferPort('JD-Xi') then
    FWatch.Connect(ANowMs);
end;

function TJdxiSession.Connect: Boolean;
begin
  Cancel;
  FAnswered := False;
  FDataAnswered := False;
  FIdentity := False;
  Result := (Settings.InPort <> '') and (Settings.OutPort <> '') and
    FChannel.Open(Settings.InPort, Settings.OutPort);
  if Result then
  begin
    SetStatus('Connected');
    RequestIdentity;
    RequestAll;
  end
  else if FChannel.LastError <> '' then
    SetStatus(FChannel.LastError)
  else
    SetStatus('Choose a MIDI input and output first');
end;

procedure TJdxiSession.Disconnect;
begin
  Cancel;
  FChannel.Close;
  FAnswered := False;
  FDataAnswered := False;
  FIdentity := False;
  SetStatus('Not connected');
end;

procedure TJdxiSession.Cancel;
var
  lI: Integer;
begin
  FQueue.Clear;
  for lI := 0 to JDXI_BLOCK_COUNT - 1 do
    FRequested[lI] := False;
  FReadLeft := 0;
  FReadTotal := 0;
  Inc(FRevision);
end;

function TJdxiSession.Reading: Boolean;
begin
  Result := FReadLeft > 0;
end;

procedure TJdxiSession.AddLog(const ALine: string);
begin
  FLog.Add(ALine);
  while FLog.Count > cMaxLog do
    FLog.Delete(0);
  Inc(FLogRevision);
end;

procedure TJdxiSession.ChannelMidi(Sender: TObject; AOutgoing: Boolean; const ABytes: TBytes);
begin
  RolandLogMidi(FLog, AOutgoing, ABytes, cMaxLog);
  Inc(FLogRevision);
  if not AOutgoing then
    Receive(ABytes);
end;

procedure TJdxiSession.SoundChange(Sender: TObject; AAddress: Integer; const AData: TBytes);
begin
  // het adres als sleutel: een nieuwere waarde vervangt een die nog wacht
  FQueue.Enqueue(BuildJdxiWrite(Settings.DeviceId, AAddress, AData), AAddress);
end;

procedure TJdxiSession.MarkAnswered;
begin
  FLastAnswer := FNow;
  if not FAnswered then
  begin
    FAnswered := True;
    Inc(FRevision);
  end;
end;

procedure TJdxiSession.Poll(ANowMs: Int64);
var
  lMsg: TBytes;
begin
  FNow := ANowMs;
  FChannel.Poll(ANowMs);
  if IsConnected and FQueue.TryDequeue(ANowMs, lMsg) then
  begin
    Transmit(lMsg);
    if FReadLeft > 0 then
      FLastAnswer := FNow;            // de wachttijd telt vanaf het laatste verzoek
  end;
  if (FReadLeft > 0) and (FQueue.Count = 0) and (FNow - FLastAnswer > cTimeoutMs) then
  begin
    SetStatus(Format('No answer from the JD-Xi (%d of %d blocks missing)', [FReadLeft, FReadTotal]));
    Cancel;
  end;
end;

procedure TJdxiSession.Receive(const AMsg: TBytes);
var
  lAddress: Integer;
  lData: TBytes;
begin
  if JdxiIsIdentity(AMsg) then
  begin
    // het MIDI-paneel vraagt regelmatig opnieuw: alleen de eerste keer melden
    if not FIdentity and (FReadLeft = 0) then
      SetStatus('JD-Xi found');
    FIdentity := True;
    MarkAnswered;
    Exit;
  end;
  if ParseJdxiWrite(AMsg, lAddress, lData) then
  begin
    FDataAnswered := True;
    MarkAnswered;
    HandleWrite(lAddress, lData);
  end;
end;

procedure TJdxiSession.HandleWrite(AAddress: Integer; const AData: TBytes);
var
  lBlock: Integer;
begin
  FSound.SetFromDevice(AAddress, AData);
  lBlock := JdxiFindBlock(AAddress);
  if (lBlock >= 0) and FRequested[lBlock] then
  begin
    FRequested[lBlock] := False;
    Dec(FReadLeft);
    if FReadLeft = 0 then
      SetStatus('Read ' + FSound.NameOf(JDXI_BLK_PRG_COMMON) + ' from the JD-Xi')
    else
      SetStatus(Format('Reading %d of %d', [FReadTotal - FReadLeft, FReadTotal]));
  end;
end;

procedure TJdxiSession.RequestIdentity;
var
  lMsg: TBytes;
begin
  lMsg := nil;
  SetLength(lMsg, 6);
  lMsg[0] := $F0;
  lMsg[1] := $7E;
  lMsg[2] := $7F;
  lMsg[3] := $06;
  lMsg[4] := $01;
  lMsg[5] := $F7;
  FQueue.Enqueue(lMsg);
end;

procedure TJdxiSession.RequestBlocks(AFirst, ACount: Integer);
var
  lI: Integer;
begin
  if not IsConnected then
  begin
    SetStatus('Not connected');
    Exit;
  end;
  for lI := AFirst to AFirst + ACount - 1 do
  begin
    FQueue.Enqueue(BuildJdxiBlockRequest(Settings.DeviceId, lI));
    if not FRequested[lI] then
    begin
      FRequested[lI] := True;
      Inc(FReadLeft);
      Inc(FReadTotal);
    end;
  end;
  FLastAnswer := FNow;
  SetStatus(Format('Reading %d of %d', [FReadTotal - FReadLeft, FReadTotal]));
end;

procedure TJdxiSession.RequestAll;
begin
  RequestBlocks(0, JDXI_BLOCK_COUNT);
end;

function TJdxiSession.SendAll: Integer;
var
  lB, lI: Integer;
  lMessages: TMidiMessages;
begin
  Result := 0;
  if not IsConnected then
  begin
    SetStatus('Not connected');
    Exit;
  end;
  Cancel;
  for lB := 0 to JDXI_BLOCK_COUNT - 1 do
    if FSound.Known[lB] then
    begin
      lMessages := BuildJdxiBlockWrite(Settings.DeviceId, lB, FSound.BlockData(lB));
      for lI := 0 to High(lMessages) do
        FQueue.Enqueue(lMessages[lI]);
      Inc(Result);
    end;
  if Result = 0 then
    SetStatus('Nothing to send: read from the JD-Xi or open a .syx first')
  else
    SetStatus(Format('Sending %d blocks to the JD-Xi', [Result]));
end;

function TJdxiSession.LoadSyx(const AFileName: string): Integer;
var
  lMessages: TMidiMessages;
  lAddress, lI: Integer;
  lData: TBytes;
begin
  Result := 0;
  lMessages := LoadSysExFile(AFileName);
  for lI := 0 to High(lMessages) do
    if ParseJdxiWrite(lMessages[lI], lAddress, lData) then
      Inc(Result, FSound.SetFromDevice(lAddress, lData));
  if Result = 0 then
    SetStatus('No JD-Xi data in ' + ExtractFileName(AFileName))
  else
    SetStatus('Loaded ' + ExtractFileName(AFileName) + ' - SEND puts it in the JD-Xi');
end;

procedure TJdxiSession.SaveSyx(const AFileName: string);
var
  lAll, lMessages: TMidiMessages;
  lB, lI, lCount: Integer;
  lAny: Boolean;
begin
  lAny := False;
  for lB := 0 to JDXI_BLOCK_COUNT - 1 do
    lAny := lAny or FSound.Known[lB];
  lAll := nil;
  lCount := 0;
  for lB := 0 to JDXI_BLOCK_COUNT - 1 do
    if FSound.Known[lB] or not lAny then
    begin
      lMessages := BuildJdxiBlockWrite(Settings.DeviceId, lB, FSound.BlockData(lB));
      for lI := 0 to High(lMessages) do
      begin
        SetLength(lAll, Length(lAll) + 1);
        lAll[High(lAll)] := lMessages[lI];
      end;
      Inc(lCount);
    end;
  SaveSysExFile(AFileName, lAll);
  SetStatus(Format('Saved %d blocks in %s', [lCount, ExtractFileName(AFileName)]));
end;

end.
