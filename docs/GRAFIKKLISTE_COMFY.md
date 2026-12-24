# Grafikkliste: det som skal lages i ComfyUI senere

Arbeidsliste for eieren, skrevet 24. desember 2026. Ingenting på listen er startet uten at det står.
Rekkefølgen er etter hvor mye av bildet det gjelder. Tallene er talt opp i nivåfilene (`scenes/levels/`), ikke anslått.

**Fremgangsmåte:** flater lages med FLUX 3 Image Klein og Tatami, gjenstander med FLUX-bilde og deretter Pixal3D/TRELLIS.2.
Alltid full kvalitet. Hvert bilde og hver modell ses over før den tas inn: ingen feilstavet tekst, ingen logoer, ingen sømmer.
Lisensene står i `docs/LICENSING.md`. Nye modeller må sjekkes der før noe de lager, legges i det åpne kodelageret.

## 1. Flater som gir mest igjen

| Prioritet | Hva | Hvorfor | Hvor |
|---|---|---|---|
| 1 | **Lakkert stål, 3–4 varianter** (grå, grønn, gul, rød; slitt på kantene) | Samme betonggulvtekstur, `concrete_floor_painted`, brukes som lakk på over 1300 flater. Det er den vanligste flaten i spillet | Begge nivåene: maskiner, skap, rør, dører |
| 2 | **Mørkt stål med spor av bruk** | Rundt 340 flater er helt ensfargede mørkegrå (`flat_141617`, `flat_17181a`, `flat_1c1d1f`, `flat_212224`, `flat_0d0e0f` og lignende) og ser ut som plast på nært hold | Kjelleren: rammer, stativer, rekkverk |
| 3 | **Børstet stål og aluminium** | Rundt 65 ensfargede lyse metallflater (`flat_999c9e`, `flat_8c8f91`) | Kjelleren: håndtak, beslag, rør |
| 4 | **Himlingsplater med fuktskjolder** (`ceiling_tile_stained`) | Himlingen bruker en isoportekstur i dag | Kontor, messe, soverom, galleri, radiorom |
| 5 | **Pakket snø** (`snow_packed`) | Snøen er den største flaten ute | Gårdsplass og tak |
| 6 | **Slitte varselstriper** | 38 flater har rene striper uten slitasje | Kjelleren |
| 7 | **Betongbarrierer** med avskallede kanter | 89 flater deler én tekstur | Kjelleren |
| 8 | **Is på vindusruter** (rim i hjørnene, med gjennomsiktighet) | 21 ruter er klart glass midt i vinterstormen | Galleri, messe, soverom |

## 2. Store gjenstander

Ferdig og satt ut: vedovn, skinnsofa, lenestol, arbeidsbenk.

| Gjenstand | Status | Plass |
|---|---|---|
| Søyleboremaskin | Bilde valgt (nr. 1), 3D gjenstår | Turbinhallen, ved arbeidsbenken |
| Luftkompressor | Bilde valgt (nr. 2), 3D gjenstår | Pumperommet |
| Dieselaggregat | Bilde valgt (nr. 1), 3D gjenstår | Lasterommet eller turbinhallen |
| Snøscooter | Bilde valgt (nr. 1), 3D gjenstår | Gårdsplassen, ved snøkatten |
| Piano | Bilde valgt (nr. 2), 3D gjenstår. Åtte forsøk stoppet på varmegrensen | Messa |
| Køyeseng med stålramme | Ikke startet | Soverommet |
| Komfyr | Ikke startet | Messa |
| Isborerigg | Ikke startet | Galleriet eller gårdsplassen |

## 3. Små gjenstander

| Gjenstand | Status |
|---|---|
| Truger, vekkerklokke, sinkbøtte | Første 3D-forsøk ble forkastet. Bilde nr. 1 av hver er ikke prøvd |
| Snøskuffe | I spillet, men har små hull i bladet. Lages på nytt hvis det synes |
| Knust brunt glass på gulvet (dekal) | Trengs der en kastet flaske knuser. I dag forsvinner skårene |
| Brun flaske med slitt etikett | Flasken som kan kastes, er bygget av enkle former |
| Kopper, tallerkener, hermetikk, spillkort | Ikke startet. Gjør bordene mindre tomme |
| Værkikkert og kartrull | Ikke startet. Galleriet |

## 4. Smittede og robot

| Hva | Hvorfor |
|---|---|
| **To–tre nye ansikter** | Alle smittede deler to ansikter |
| **Skitne klær** (`infected_cloth`) | Skiller i dag bare på farge |
| **Parkas på dem ute** | De på taket og gårdsplassen går i samme klær som dem inne |
| **Frost i skjegg og hår** (dekal eller maske) | Passer kulden i overflatenivået |
| **Sot og kulehull på roboten** (dekaler) | Gir skadde roboter et slitt preg |

## 5. Våpen og hender

| Hva | Hvorfor |
|---|---|
| Knivblad med slitt egg, og gummigrep | Står igjen fra nattplanen |
| Lakk og skum inne i våpenskapene | Står igjen fra nattplanen |
| Frost og snø på hanskene ute (maske) | Hendene er alltid i bildet |

## 6. Bilder og papir

| Hva | Hvor |
|---|---|
| Kalender | Messa. Beskrivelsen er klar |
| Servicehåndbok | Ved snøkatten. Beskrivelsen er klar |
| Håndskrevne lapper fra de siste som var friske | Kjelleren og soverommet. Teksten må eieren godkjenne, siden den er en del av historien |
| Personlige bilder ved hver køye | Soverommet. Oppdiktede personer, sett bakfra eller på avstand |

## 7. Den nye etasjen, sykestuen

| Hva | Hvorfor |
|---|---|
| Feltseng med tynn madrass | Sengene er bygget av enkle former |
| Laken på stativ, med folder og flekker | Skjermene mellom sengene er helt plane |
| Infusjonsstativ, bekken, medisinflasker, termometer | Sykestuen mangler småting |
| Sikring av porselen | Den spilleren henter, er bygget av sylindre |
| Vattert teppe spikret til vegg | Teppene i gangen er plane plater |
| To–tre bilder eller oppslag | Etasjen har ingen bilder ennå. Ingen motiv skal henge to steder |

## 8. Kan ikke avgjøres før spillet er prøvd

Disse krever at noen ser på spillet mens det går, og skal ikke gjettes:

- størrelsen på mønstrene i de nye flatene
- om rommene blir for mørke eller for lyse med de nye flatene
- bildefrekvensen med alle de nye gjenstandene
- om vedovnen skal ha glør og lys
