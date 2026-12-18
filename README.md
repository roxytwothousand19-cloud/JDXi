# JDXi

Editor voor de Roland JD-Xi. Lazarus / Free Pascal, voorbereid op Delphi FMX, in de default style met
het kleurenschema van de VSR-880. De gedeelde code staat in `..\RolandShared`.

## Schermen

| Pagina | Wat |
|---|---|
| DIGITAL 1, DIGITAL 2 | De twee SuperNATURAL synths. Bovenaan COMMON (mono, portamento, unison, level, octave, bend) en de keuze van partial (1, 2, 3) en weergave. TONE: oscillator, filter, amp en aftertouch van de gekozen partial. MOD: LFO en modulatie-LFO van de partial, analog feel en wave shape, modify (envelope loop, interval sens) en de partial-schakelaars en ring |
| ANALOG | Oscillator, pitch envelope, filter, amp, voice (portamento, legato, octave, bend), LFO en LFO mod control |
| DRUMS | Het drumstel: KEY kiest de toets (36..72, met de naam van de partial), KIT LEVEL, en per toets MAIN (toonhoogte en pan, uitgang en sends, TVF, pitch envelope, TVA), WAVES (de vier lagen van de Wave Mix Table) of ENVELOPES (pitch, TVF en TVA) |
| EFFECTS | Effect 1, effect 2, delay en reverb: type, level, sends, uitgang en de eerste effectparameters |
| PROGRAM | Naam, vocal effect, level en tempo, arpeggio, vocal effect mix, auto pitch, vocoder; READ FROM JD-XI, SEND TO JD-XI, OPEN .SYX, SAVE .SYX |
| MIXER | De vier delen (digital 1, digital 2, analog, drums): switch, mute, kanaal, uitgang, mono/poly, legato, level, pan, sends, octave, coarse, en per zone arpeggio en octave |
| MIDI | De gekozen poort, device-ID, MIDI CHECK (opent het MIDI-paneel), NEXT PORT, READ ALL, systeeminstellingen (System Common en System Controller) en het logboek |

**MIDI-paneel (MIDI SETUP).** Werkt zoals het MIDI-tabblad van de VSR-recorder (`uRolandWatch` en
`TRolandMidiView` uit RolandShared): het zweeft midden boven de pagina's en opent bij het opstarten
vanzelf als de JD-Xi nog niet te bedienen is. Regels: MIDI port, MIDI OUT (TX), MIDI IN (RX), JD-Xi
answers (Identity) en JD-Xi answers SysEx (Data Request met het device-ID). Een klik op de poortregel
probeert de volgende poort die een ingang en een uitgang met dezelfde naam heeft; een klik op een andere
regel start een verse test. Zolang het paneel open is vraagt de editor elke 1,5-3 s of de JD-Xi er nog is.
Zonder bewaarde poort kiest de editor bij het opstarten de eerste poort met `JD-Xi` in de naam.

Alles gaat over wat de JD-Xi nu laat klinken (de "Temporary" adressen). Bij het verbinden vraagt de
editor alle 66 blokken op (systeem, programma, de vier tonen, het drumstel); dat duurt ongeveer twee
seconden. Een knop wordt meteen verstuurd als DT1 met het adres van die parameter (bij snel draaien
alleen de laatste waarde). SEND TO JD-XI stuurt alle blokken die de editor kent: gelezen, uit een
bestand of door de gebruiker veranderd. Een `.syx` bevat dezelfde blokken als DT1-berichten, dus ook
een `.syx` van een ander programma met JD-Xi-DT1's is te openen.

De instellingen (poorten, device-ID) staan in `JDXi.ini` naast het programma.

`JDXi -snap <voorvoegsel> [data.syx]` schrijft elke pagina, de andere weergaven van DIGITAL en DRUMS en
het MIDI-paneel als PNG (alleen Lazarus), om het uiterlijk te controleren.

## Bouwen
- Lazarus: `lazbuild JDXi.lpi`, uitvoer `bin\JDXi.exe` (Linux: `bin/JDXi`). Nodig: `..\RolandShared`
  en BGRABitmap in `..\..\lazarus-packages\bgrabitmap`. `rtmidi.dll` komt uit
  `RolandShared\rtmidi\rtmidi-dll\Win32`.

## Tests
Vanuit `tests\`:

```
mkdir ..\.build
fpc -Fu..\src -Fu..\..\RolandShared -Fu..\..\RolandShared\rtmidi\rtmidi-dll -FE..\.build -FU..\.build TestJdxi.pas
..\.build\TestJdxi.exe
```

Op Linux daarbij `-Fl../../RolandShared/rtmidi/rtmidi-lib/x86_64-linux`.

De test controleert de SysEx met de voorbeelden uit de MIDI Implementation (DT1 en checksum, nibbles,
Identity Reply), de adressen en groottes van alle blokken, de parametertabel (alles past in zijn blok,
geen overlap, bereiken, lijsten), het model en de sessie (knoppen versturen, alles opvragen met
wachttijd, `.syx` bewaren en openen, alles terugsturen) met een nagebootste verbinding.

## Opbouw

| Unit | Wat |
|---|---|
| `uJdxiSysEx` | Model-ID, de blokken van de parameterkaart (adres, grootte), nibbles, RQ1/DT1 voor de JD-Xi, Identity Reply. Zie `docs\midi-sysex.md` |
| `uJdxiParams` | De parameters per soort blok: offset, grootte, opschrift, bereik, waardenamen |
| `uJdxiSound` | Alle blokken als model (`SetFromDevice`, `SetFromUser`) |
| `uJdxiSettings` | Poorten en device-ID in het ini-bestand |
| `uJdxiSession` | Verbinding, wachtrij, opvragen, versturen, `.syx` |
| `uJdxiPage` | Basis van de pagina's: maakt knoppen en steppers uit de parametertabel; besturingen die meeschuiven met de gekozen partial of toets; subpagina's voor de weergaven |
| `uJdxiPageTone` | DIGITAL 1, DIGITAL 2, ANALOG |
| `uJdxiPageDrum` | DRUMS |
| `uJdxiPageProgram` | EFFECTS, PROGRAM, MIXER |
| `uJdxiPageMidi` | MIDI, en de regels van het MIDI-paneel (`JdxiMidiChecks`) |
| `uJdxiFrame` | Kop, display, tabbladen, pagina's en het MIDI-paneel (los van het venster, in te bouwen in de VSR-880-software) |
| `uJdxiMain` | Het venster |

## Bekende beperkingen
- Het MIDI-paneel kiest een poort die als ingang en als uitgang dezelfde naam heeft (zoals de USB-poort
  van de JD-Xi). Aparte in- en uitgangen met verschillende namen zijn niet meer te kiezen.
- Nog niet getest met een echte JD-Xi.
- De namen van de effecttypen zijn aangenomen (volgorde uit de handleiding), en de effectparameters
  heten PARAM 1, 2, ...: de MIDI Implementation zegt niet wat ze per type betekenen. Op EFFECTS staan
  parameter 1-10 van effect 1 en 2, 1-14 van de delay en 1-15 van de reverb; de rest (tot 32 of 24) is
  er niet.
- Niet op het scherm (wel in de tabel, dus wel in `.syx` en SEND): de toonkeuze per deel (bank en
  program), velocity range, scale tune, de receive-schakelaars en een deel van de part-offsets (cutoff,
  resonance, envelope, vibrato, fine, velocity sens), de tone category en de wave group ID van de drums.
- WAVE L/R (drums) en PCM WAVE (digital) zijn nummers; de lijst met golfnamen staat niet in de MIDI
  Implementation.
- Waarden van de keyfollow-knoppen staan in stappen van 10 (de tabel: -100..+100 in 21 stappen), het
  tempo in hele BPM (de JD-Xi kent 5.00..300.00), master tune in tienden van een cent.
- Opschriften die op een brede letter eindigen (WAVE, OCTAVE, CUTOFF) worden op Linux iets afgesneden;
  dat zit in de tekenroutine van `RolandShared\style`.
- De MIDI Implementation heeft geen adressen voor de opgeslagen programma's: een klank bewaren in de
  JD-Xi (WRITE) doe je op het apparaat zelf, of als `.syx` met SAVE .SYX.
