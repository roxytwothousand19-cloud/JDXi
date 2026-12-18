# JDXi

Lees eerst `..\RolandShared\CLAUDE.md`: die geldt ook voor dit project (stijl, prefixen, gedeelde code, git).

## Dit project
- Doel: editor voor de Roland JD-Xi (synthesizer met twee digital synths, een analoge synth, drums, effecten, vocoder en arpeggio).
- Omgeving: Lazarus / Free Pascal, met compiler-directives voor Delphi FMX (`{$MODE Delphi}`, `{$IFDEF FPC}`).
- Stijl: de default style met het VSR-880-kleurenschema (`VsrColorScheme` uit `RolandShared\style\uTheme`), op verzoek van de eigenaar ("volgens VSR thema").
- Documentatie: `docs\midi-sysex.md` (samenvatting van de SysEx, lees die eerst), `docs\JD-Xi_MIDI_Imple_e01_W.pdf` (MIDI Implementation, parameterkaart op blz. 8-14) en `docs\JD-Xi_eng07_W.pdf` (handleiding). De pdf's zijn van Roland en staan niet in git.
- Opzet: splits functionaliteit zoveel mogelijk in losse units; wat een andere editor kan gebruiken hoort in `RolandShared`.
- Units van dit project: prefix `uJdxi...`.
- Repository: https://github.com/roxytwothousand19-cloud/JDXi (branch `main`). Pushen alleen als de eigenaar erom vraagt.
- Bouwen: zie README.md.

## Afwijkingen van RolandShared
- Kleurenschema: dat van de VSR-880, niet dat van het eigen apparaat.
