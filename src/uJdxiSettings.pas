unit uJdxiSettings;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{ De instellingen van de editor (MIDI-poorten en device-ID), bewaard in een ini-bestand. Geen UI. }

interface

uses
{$IFDEF FPC}
  SysUtils, IniFiles,
{$ELSE}
  System.SysUtils, System.IniFiles,
{$ENDIF}
  uJdxiSysEx;

type
  TJdxiSettings = record
    InPort: string;
    OutPort: string;
    DeviceId: Integer;        // 10H..1FH of 7FH; 10H (17) is de standaard van de JD-Xi
  end;

{ De standaardinstellingen: geen poorten, device-ID 10H. }
function JdxiDefaultSettings: TJdxiSettings;
{ True als AId een device-ID is dat de JD-Xi kent (10H..1FH, 7FH). }
function JdxiValidDeviceId(AId: Integer): Boolean;
{ Leest de instellingen; ontbrekende of onleesbare waarden worden de standaardwaarden. }
function LoadJdxiSettings(const AFileName: string): TJdxiSettings;
{ Schrijft de instellingen (een bestaand bestand wordt bijgewerkt). }
procedure SaveJdxiSettings(const AFileName: string; const ASettings: TJdxiSettings);

implementation

const
  cSection = 'JD-Xi';

function JdxiDefaultSettings: TJdxiSettings;
begin
  Result.InPort := '';
  Result.OutPort := '';
  Result.DeviceId := JDXI_DEVICE_DEFAULT;
end;

function JdxiValidDeviceId(AId: Integer): Boolean;
begin
  Result := ((AId >= $10) and (AId <= $1F)) or (AId = $7F);
end;

function LoadJdxiSettings(const AFileName: string): TJdxiSettings;
var
  lIni: TIniFile;
begin
  Result := JdxiDefaultSettings;
  if not FileExists(AFileName) then
    Exit;
  lIni := TIniFile.Create(AFileName);
  try
    Result.InPort := lIni.ReadString(cSection, 'InPort', '');
    Result.OutPort := lIni.ReadString(cSection, 'OutPort', '');
    Result.DeviceId := lIni.ReadInteger(cSection, 'DeviceId', JDXI_DEVICE_DEFAULT);
    if not JdxiValidDeviceId(Result.DeviceId) then
      Result.DeviceId := JDXI_DEVICE_DEFAULT;
  finally
    lIni.Free;
  end;
end;

procedure SaveJdxiSettings(const AFileName: string; const ASettings: TJdxiSettings);
var
  lIni: TIniFile;
begin
  lIni := TIniFile.Create(AFileName);
  try
    lIni.WriteString(cSection, 'InPort', ASettings.InPort);
    lIni.WriteString(cSection, 'OutPort', ASettings.OutPort);
    lIni.WriteInteger(cSection, 'DeviceId', ASettings.DeviceId);
  finally
    lIni.Free;
  end;
end;

end.
