# JD-Xi: SysEx in het kort

Samenvatting van `JD-Xi_MIDI_Imple_e01_W.pdf` (MIDI Implementation versie 1.00, 1 mei 2015), voor zover
de editor het gebruikt.

## Berichten

| Wat | Bytes |
|---|---|
| Identity Request | `F0 7E 7F 06 01 F7` |
| Identity Reply | `F0 7E dev 06 02 41 0E 03 00 00 00 03 00 00 F7` (family `0E 03`) |
| RQ1 (opvragen) | `F0 41 dev 00 00 00 0E 11 aa bb cc dd ss tt uu vv sum F7` |
| DT1 (zetten / antwoord) | `F0 41 dev 00 00 00 0E 12 aa bb cc dd data... sum F7` |

- Model-ID `00 00 00 0E`, adressen en groottes van vier bytes, elk 7 bits.
- Device ID 10H..1FH of 7FH; de standaard is 10H ("17" in de handleiding).
- Checksum: `128 - (som van adres en data (of grootte) mod 128)`, met 128 als 0.
- Voorbeeld (blz. 16): reverb send van effect 1 op 100 is `F0 41 10 00 00 00 0E 12 18 00 02 03 64 7F F7`.
- Een RQ1 moet het beginadres en de grootte van een blok hebben zoals in de tabel; anders antwoordt de
  JD-Xi niet. Data van meer dan 256 bytes stuurt de JD-Xi in pakketten met 20 ms ertussen.
- Waarden met `#` in de tabel staan in nibbles: 4 bits per byte, hoogste eerst (1258 = `00 04 0E 0A`).

## Blokken (Temporary = wat nu klinkt)

| Adres | Blok | Grootte |
|---|---|---|
| `02 00 00 00` | System Common | `2B` |
| `02 00 03 00` | System Controller | `11` |
| `18 00 00 00` | Program Common (naam, level, tempo, vocal effect) | `1F` |
| `18 00 01 00` | Program Vocal Effect (vocoder, auto pitch) | `18` |
| `18 00 02 00` / `04 00` | Program Effect 1 / 2 | `01 11` |
| `18 00 06 00` / `08 00` | Program Delay / Reverb | `64` / `63` |
| `18 00 20 00` .. `23 00` | Program Part (digital 1, digital 2, analog, drums) | `4C` |
| `18 00 30 00` .. `33 00` | Program Zone (zelfde volgorde) | `23` |
| `18 00 40 00` | Program Controller (arpeggio) | `0C` |
| `19 01 00 00` / `19 21 00 00` | Digital synth 1 / 2: Common | `40` |
| `19 01 20 00` .. `22 00` | Digital synth 1: Partial 1..3 (digital 2: `19 21 ..`) | `3D` |
| `19 01 50 00` | Digital synth 1: Modify (digital 2: `19 21 50 00`) | `25` |
| `19 42 00 00` | Analog synth | `40` |
| `19 70 00 00` | Drum kit Common | `12` |
| `19 70 2E 00` .. `76 00` | Drum kit Partial, toets 36..72 (stap `02 00`) | `01 43` |

De editor vraagt bij het verbinden alle 66 blokken op (een RQ1 per blok, 25 ms ertussen).

## Wat de MIDI Implementation niet zegt

- De namen van de effecttypen. Effect 1 heeft type 0..4, effect 2 type 0 en 5..8. De editor noemt ze in
  de volgorde van de handleiding: THRU, DISTORTION, FUZZ, COMPRESSOR, BIT CRUSHER en OFF, FLANGER,
  PHASER, RING MOD, SLICER. Niet nagemeten.
- Wat de effectparameters (32 voor effect 1/2, 24 voor delay en reverb, elk -20000..+20000) per type
  betekenen. De editor toont ze als PARAM 1, PARAM 2, ...
- De naam van Vocal Effect `00 0F` (0..127): niet in de editor.
- De betekenis van Tone Category (`00 36` in SN Common) en de nummers van de PCM-golven.
