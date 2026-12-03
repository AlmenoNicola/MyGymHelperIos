# Tutorial dell'app (MyGymHelper)

Tutorial guidato con **indicazioni in sovraimpressione**: l'app si oscura, la funzione del passo resta illuminata con
un bordo arancio pulsante e una mano che la indica, e un fumetto spiega cosa fa (Avanti / Indietro / Salta).
Il fumetto ha un'altezza massima (62% dello spazio utile se c'è un elemento illuminato, altrimenti tutto): se il testo è
lungo scorre dentro il fumetto, con una sfumatura in basso, e la riga di Salta e i pulsanti Indietro/Avanti restano sempre visibili.
Testi brevi: indicativamente non oltre 350 caratteri per passo.
I passi senza una funzione da indicare (benvenuto, telefono sul corpo, sessione, fine) mostrano un disegno animato.

- **Primo avvio**: parte da solo dopo disclaimer e consenso, una volta sola (`tutorial.seenVersion` = 0).
  Completato o saltato, si salva `TutorialGuide.VERSION`. Dopo "Elimina tutti i dati" ricompare (come disclaimer e consenso).
- **Impostazioni** (fino al 4 novembre 2026 "Area personale"): riga "Tutorial dell'app" (in alto, sotto account, Piani e Aspetto) per rivederlo quando si vuole.
- Il tasto Indietro di Android torna al passo precedente (al primo passo chiude il tutorial).

## Dove sta il codice

| Cosa | Android | iOS |
| --- | --- | --- |
| Elenco dei passi (uguale sulle due piattaforme, con test) | `android/core/.../core/Tutorial.kt` + `TutorialTests.kt` | `Core/Sources/MyGymHelperCore/Tutorial.swift` + `TutorialTests.swift` |
| Sovraimpressione, fumetto, disegni | `android/app/.../ui/Tutorial.kt` (`TutorialOverlay`, `TutorialState`) | `App/TutorialOverlay.swift` (`TutorialOverlay`, `TutorialController`) |
| Segnare un elemento da illuminare | `Modifier.tutorialTarget(TutorialTarget.X)` | `.tutorialTarget(TutorialTarget.x)` (+ `.tutorialScrollFollow()` sulla ScrollView della schermata) |
| Avvio automatico | `AppRoot` in `ui/Navigation.kt` | `ContentView.swift` |
| Testi (it/en) | chiavi `tutorial.*` in `App/Localizable.xcstrings` → `python3 tools/xcstrings_to_android.py` | stesse chiavi |

Differenza voluta: sui passi delle schede Android illumina la voce nella barra in basso; su iOS (barra di sistema,
non misurabile) illumina il titolo della schermata della scheda. Se un elemento non è sullo schermo (es. profilo
Nutrizione senza consenso, o una scheda iOS lasciata in una sotto-schermata) il fumetto compare al centro, senza riquadro.

## Passi attuali (versione 18)

I passi 14 e 15 (Nutrizione) restano nell'elenco completo (`allSteps`) ma **non vengono mostrati** finché la scheda
Nutrizione è disattivata (`AppFeatures.NUTRITION_ENABLED` / `AppFeatures.nutritionEnabled` = false): l'utente vede 25 passi
(il passo 13, attrezzi in casa, si nasconde solo con `AppFlags.HOME_EQUIPMENT` / `AppFlags.homeEquipment` = false).

| # | id | Scheda | Elemento illuminato | Contenuto |
| --- | --- | --- | --- | --- |
| 1 | welcome | – | disegno | Benvenuto, si può saltare e rivedere dalle Impostazioni |
| 2 | strap | – | disegno | Telefono legato a braccio/coscia/addome; in tasca meno preciso; tenere l'app aperta e lo schermo acceso durante le ripetizioni |
| 3 | workoutTab | Allenamento | scheda | A cosa serve la scheda |
| 4 | list | Allenamento | elenco attuale (Pro senza elenchi: "Crea la tua scheda") | Esercizi con parametri, avvio/modifica/elimina, verde, Reset, "Esercizio successivo", più elenchi con "Seleziona scheda" (Pro); senza elenchi, nel Pro, subito "Crea la tua scheda" |
| 5 | addExercise | Allenamento | Aggiungi esercizio (in fondo agli esercizi dell'elenco; il riquadro si apre da solo) | Schermata di scelta: mappa, zone, tipo, ricerca; aggiunta con i parametri |
| 6 | variedSets | Allenamento | elenco attuale | Serie diverse (Mid/Full): dalla matita righe con numero di serie, ripetizioni e peso (serie uguali in una riga sola); in allenamento si vedono e si sentono quelli della serie successiva; nelle schede caricate le righe con lo stesso esercizio nello stesso giorno diventano un esercizio solo |
| 7 | presets | Allenamento | riquadro "Schede pronte" (in fondo, chiuso) | Schede pronte ordinate per allenamenti a settimana, difficoltà in pastiglia colorata; "Crea la tua scheda" sotto l'elenco (Pro); schede create e scritte a mano in "Le mie schede" dentro l'elenco; base total body (tutti), altre schede (Pro); consigliata del mese nascosta |
| 8 | session | – | disegno | Pronto (posizione, Avvia, movimento contato su/giù o sinistra/destra), spiegazione saltabile, conteggio con pulsante per contare l'altro asse, pausa, "Mi sono fermato", "Ripetizioni completate", "Correggi serie" in pausa e nel riepilogo (Pro), riepilogo |
| 9 | alternative | – | disegno | "Fai esercizio alternativo" nella schermata Pronto: elenco esercizi con i filtri, già sugli stessi muscoli; scelto l'esercizio si impostano serie, ripetizioni, peso e pausa, poi "Solo per questa sessione" (l'esercizio diventa verde) oppure "Sostituisci nell'elenco" (definitiva) |
| 10 | free | Allenamento | Conteggio libero | Contare senza esercizio |
| 11 | exercisesTab | Esercizi | scheda | Catalogo (quasi 900 esercizi; le schede sono in Allenamento e in Elenchi), muscoli sulla figura, ricerca "Cerca esercizio o muscolo" subito sotto la figura (anche per muscolo o zona), pillole delle zone, filtro per tipo, "Corpo libero" e "Attrezzo" (Pro), foto, spiegazioni |
| 12 | exercisesLinks | Esercizi | Elenchi / Schede | Elenchi pronti (anche Glutei) e salvati, ricerca negli elenchi per nome o esercizio; scheda (Full) inserita a mano (`bodyManual`: caricamento da file e foto disattivato per ora). Con il caricamento attivo: import da foto con l'AI, dati mancanti da completare o confermare |
| 13 | homeEquipment | Esercizi | sezione Attrezzi a disposizione (nei filtri, sotto la figura) | (nascosto, funzione spenta) Full: segnare gli attrezzi di casa (vedere, aggiungere, togliere) e filtro "Solo i miei attrezzi" in Esercizi e Aggiungi esercizio; corpo libero sempre visibile |
| 14 | nutritionTab | Nutrizione | scheda | (nascosto, Nutrizione disattivata) Indicazioni generali, non sostituisce il nutrizionista |
| 15 | nutritionProfile | Nutrizione | profilo | (nascosto, Nutrizione disattivata) Dati, BMI, fabbisogno; Full: pasti e scheda del nutrizionista; serve consenso |
| 16 | profileTab | Profilo | scheda | Dati personali (età, sesso, altezza, peso) e avatar che cambia con i dati; servono anche per "Crea la tua scheda"; solo sul telefono |
| 17 | profileMuscles | Profilo | riquadro Muscoli allenati | Periodo (giorno, settimana, mese, anno, totale), figura davanti e dietro colorata in base all'uso con le percentuali; Free: solo oggi |
| 18 | profileCharts | Profilo | riquadro Andamento | Grafici di allenamenti, serie, kg sollevati, ripetizioni e peso corporeo nel periodo scelto (Pro) |
| 19 | history | Profilo | Storico allenamenti (in fondo al Profilo) | Solo sul telefono, solo con consenso |
| 20 | planReview | Profilo | Storico allenamenti (in fondo al Profilo) | Full: ogni due settimane, a fine allenamento, domanda "troppo leggero / giusto / troppo pesante"; controllo delle ripetizioni dello Storico, nuovi carichi in "Consiglio per oggi", Applica aggiorna scheda ed elenchi, si può tornare alla scheda precedente |
| 21 | infoTab | Impostazioni | scheda | Foto profilo (tocco sul cerchio), account, piani e abbonamenti, consenso, voce (collegamento Salute/Health Connect nascosto dal 9 novembre 2026), calibrazione, documenti, cancellazione |
| 22 | plans | Impostazioni | voce Piani e abbonamenti | Free/Mid/Full, ripristino, 7 giorni di prova, scadenza della licenza gratuita |
| 23 | appearance | Impostazioni | scheda Aspetto | Tema: neutro del telefono (predefinito), scuro oppure originale arancio e viola |
| 24 | replay | Impostazioni | riga Tutorial | Come rivederlo |
| 25 | cues | Impostazioni | voce Voce e musica | Avvisi (voce, suono, vibrazione) con prova, voce, velocità e musica: tutto in Voce e musica (prima gli avvisi erano in Allenamento) |
| 26 | reminders | Impostazioni | voce Promemoria | Giorni di allenamento con il loro orario e anticipo della notifica (30 minuti, 1 o 2 ore; mai prima delle 7:00) |
| 27 | suggest | Impostazioni | voce Suggerisci una funzione (ultima) | Idee o cosa manca: si apre l'app di posta con l'e-mail per mygymhelper@gmail.com |
| 28 | done | – | disegno | Fine, promemoria del disclaimer |

## REGOLA: aggiornare il tutorial a ogni modifica dell'app

A ogni modifica o aggiunta di una funzione (Android e iOS), nella stessa consegna:

1. Valutare se cambia cosa vede o fa l'utente. Se sì, aggiornare il testo del passo interessato o aggiungere un passo.
2. Passo nuovo: aggiungerlo **nello stesso punto** in `Tutorial.kt` e `Tutorial.swift`; se indica un elemento, creare
   la costante in `TutorialTarget` (stesso valore sulle due piattaforme) e applicare `tutorialTarget(...)` all'elemento
   in entrambe le app (su iOS, se la schermata scorre, anche `.tutorialScrollFollow()` sulla ScrollView).
3. Testi `tutorial.<id>.title` / `tutorial.<id>.body` in italiano e inglese in `App/Localizable.xcstrings`, poi
   `python3 tools/xcstrings_to_android.py` (gli strings.xml non si toccano a mano).
4. Aggiornare i test (numero di passi) in `TutorialTests.kt` e `TutorialTests.swift` e la tabella qui sopra.
5. Aumentare `TutorialGuide.VERSION` / `TutorialGuide.version`. Oggi serve solo come registro: il tutorial riparte da
   solo **solo** al primo avvio (se si volesse riproporlo dopo un aggiornamento importante, è una scelta di prodotto
   da confermare con l'utente: basterebbe cambiare `shouldAutoStart`).

## Aggiornamenti
- 30 novembre 2026 (versione 37): nuovo passo "reminders" (Impostazioni > Promemoria) subito dopo "cues": giorni e orari di allenamento, notifica 30 minuti, 1 o 2 ore prima, mai prima delle 7:00. Android fatto; iOS fatto il 3 dicembre 2026 (versione 37 anche su iOS).
- 30 novembre 2026 (versione 36): passo "session": con il Pro, in pausa "Correggi serie N" (e "Correggi l'ultima serie" nel riepilogo) per indicare ripetizioni e peso davvero fatti; il peso passa alle serie che restano e all'elenco. Passo "exercisesTab": zone del corpo (pillole), "Cerca esercizio o muscolo", pillole "Attrezzo" (Pro). Solo testi: nessun passo nuovo. Android fatto; iOS fatto il 3 dicembre 2026 (versione 37 anche su iOS).
- 9 novembre 2026 (versione 31): passo "exercisesTab": tolta da Esercizi la sezione "Le mie schede"; "Cerca esercizio" spostato subito sotto la figura dell'omino. Solo testo: nessun passo nuovo. Android fatto; iOS da portare.
- 9 novembre 2026 (versione 30): passo "session": l'app conta il movimento su/giù o sinistra/destra in base all'esercizio (si cambia nella modifica dell'esercizio) e durante la serie c'è il pulsante per contare l'altro asse; passo "infoTab": tolto il collegamento con Apple Salute / Health Connect (nascosto). Solo testi: nessun passo nuovo. Android fatto; iOS da portare.
- 9 novembre 2026 (versione 28): passo "exercisesTab": gli elenchi dell'utente in cima a Esercizi si chiamano "Le mie schede" (tolti il titolo "Elenchi" e la scritta "I miei elenchi"). Solo testo: nessun passo nuovo. Android fatto; iOS da portare.
- 6 novembre 2026 (versione 22): passo "presets": tutte le schede sono in fondo alla pagina Allenamento (al posto della card "Schede pronte"), con le etichette "Fatta da te" e "Creata dall'app". Solo testo: nessun passo nuovo. Android fatto; iOS da portare.
- 6 novembre 2026 (versione 21): passo "exercisesTab": in cima a Esercizi tutti gli elenchi (pronti e tuoi), chiusi; aprendoli si vedono gli esercizi e i "Distretti muscolari coinvolti" (dell'elenco e di ogni esercizio, anche in Allenamento > Esercizi caricati). Solo testo: nessun passo nuovo. Android fatto; iOS da portare.
- 6 novembre 2026 (versione 18): nei passi "list" e "session" si spiega la stima delle calorie bruciate (sugli esercizi fatti, nel riepilogo e totale con avviso in fondo all'elenco). Solo testi: nessun passo nuovo. Android fatto; iOS da portare.
- 4 novembre 2026 (versione 17): nuova scheda **Profilo** tra Esercizi e Impostazioni con i passi "profileTab",
  "profileMuscles" e "profileCharts" (prima di "infoTab"); "Area personale" rinominata **Impostazioni** (titoli e testi
  dei passi welcome, infoTab e suggest). Su iOS da portare (docs/COMANDI_IOS_PROFILO.md).
- 26 ottobre 2026: passo "Elenco" (`tutorial.list.body`) con i passi del peso (0,5 kg fino a 4, 1 kg fino a 10, poi 5 kg);
  poi aggiunto che il peso si può anche scrivere a mano;
  27 ottobre: passo "Il tuo profilo" (`tutorial.nutritionProfile.body`) con le calorie per i tre obiettivi e quello consigliato;
  27 ottobre: passo "Esercizi" (`tutorial.exercisesTab.body`): la scheda dell'esercizio mostra i muscoli coinvolti sul corpo;
  poi passo "Elenco": le righe mostrano i muscoli coinvolti in miniatura;
  27 ottobre: passo "Avvisi" (`tutorial.cues.body`): accesso a Spotify e scelta/ricerca della playlist in Voce e musica;
  solo Android: al passo di benvenuto si aggiunge `android.tutorial.systemBack` (tolto il pulsante Indietro dell'app).
- 28 ottobre 2026: passo "Esercizi" (`tutorial.exercisesTab.body`): catalogo di quasi 900 esercizi, filtro per tipo
  (forza, pliometria, stretching, cardio) e foto dell'esercizio. Stesso testo su Android e iOS.
- 28 ottobre 2026 (versione 2): tolti i passi "picker" e "search" (la scelta degli esercizi è ora in una schermata a
  parte); nuovi passi "addExercise" (pulsante Aggiungi esercizio, `workout.add`) e "presets" (Schede pronte,
  `workout.presets`). `TutorialGuide.VERSION`/`version` = 2 su Android e iOS.
- 28 ottobre 2026: passo "Elenchi e schede" (`tutorial.exercisesLinks.body`): le schede caricate si leggono con l'AI del
  telefono se c'è (Apple Intelligence o Gemini Nano), senza far uscire il testo. Stesso testo su Android e iOS.
- 28 ottobre 2026: passo "Avvisi" (`tutorial.cues.body`): tolta la parte su Spotify (integrazione spenta per ora,
  `AppFlags`). Stesso testo su Android e iOS.
- 30 ottobre 2026 (versione 3): nuovo passo "appearance" (scheda Aspetto nell'Area personale, `info.appearance`) per la
  scelta del tema grafico. Testi `tutorial.appearance.*`. Il fumetto e il velo del tutorial seguono il tema (fumetto
  chiaro sul tema neutro con il telefono in modalità chiara). `TutorialGuide.VERSION`/`version` = 3 su Android e iOS.
- 30 ottobre 2026: passo "Area personale" (`tutorial.infoTab.body`): si dice che toccando il cerchio in alto si mette la
  foto profilo (solo sul telefono). Stesso testo su Android e iOS; nessun passo nuovo, versione invariata (3).
- 30 ottobre 2026 (versione 4): scheda Nutrizione disattivata (sarà una nuova opzione più avanti). I passi
  "nutritionTab" e "nutritionProfile" restano in `allSteps` ma `steps` li salta (filtro su `visibleTabs`); testi
  `tutorial.nutrition*` lasciati nelle stringhe. Test: 19 passi in tutto, 17 mostrati. `TutorialGuide.VERSION`/`version` = 4
  su Android e iOS. Per riattivare: `AppFeatures` = true, i passi tornano da soli.
- 30 ottobre 2026: passo "Elenchi e schede" (`tutorial.exercisesLinks.body`): l'AI del telefono riconosce esercizi,
  serie, ripetizioni e pesi; i dati che non trova sono in arancione e si completano o si conferma l'importazione.
  Stesso testo su Android e iOS; nessun passo nuovo, versione invariata (4).
- 31 ottobre 2026 (versione 5): i Piani non sono più una scheda della barra ma una voce dell'Area personale
  ("Piani e abbonamenti", `info.plans`, con il piano attuale; sempre la seconda voce: dopo l'account se c'è, altrimenti
  dopo "Aspetto"). Il passo "plansTab" diventa "plans": si apre l'Area
  personale e si illumina la voce; ora viene subito dopo "infoTab". Tolti `TutorialTab.PLANS`/`.plans` e
  `TutorialTarget.TAB_PLANS`/`tabPlans`; testi `tutorial.plansTab.*` sostituiti da `tutorial.plans.*`, aggiornato
  `tutorial.infoTab.body`. Sempre 19 passi in tutto, 17 mostrati. `TutorialGuide.VERSION`/`version` = 5 su Android e iOS.
- 31 ottobre 2026 (versione 6): nuovo passo "suggest" (`info.suggest`, voce "Suggerisci una funzione", l'ultima
  dell'Area personale), tra "replay" e "done". Testi `tutorial.suggest.*`. 20 passi in tutto, 18 mostrati.
  `TutorialGuide.VERSION`/`version` = 6 su Android e iOS.
- 31 ottobre 2026 (versione 7): serie diverse sullo stesso esercizio (ripetizioni e peso di ogni serie, piani Mid e Full).
  Nuovo passo "variedSets" subito dopo "addExercise", sull'elenco attuale (`workout.list`: le serie si impostano dalla
  matita di un esercizio). Testi `tutorial.variedSets.*`; il passo "Elenco" (`tutorial.list.body`) dice che con le serie
  diverse si vedono ripetizioni e peso di ogni serie. Test: 21 passi in tutto, 19 mostrati.
  `TutorialGuide.VERSION`/`version` = 7 su Android e iOS.
- 2 novembre 2026: passo "Serie diverse" (`tutorial.variedSets.body`): ogni riga ha anche il numero di serie, così le
  serie uguali si scrivono una volta sola. Stesso testo su Android e iOS; nessun passo nuovo, versione invariata (7).
- 2 novembre 2026 (versione 8): attrezzi in casa (solo piano Full). Nuovo passo "homeEquipment" subito dopo
  "exercisesLinks", sul riquadro "Attrezzi in casa" della scheda Esercizi (`exercises.equipment`). Testi
  `tutorial.homeEquipment.*`. Stessi passi su Android e iOS.
- 2 novembre 2026: versione 9, passo "planReview" (revisione della scheda ogni due settimane, piano Full) dopo "history".
- 2 novembre 2026: passo "session" (`tutorial.session.body`) con il pulsante "Ripetizioni completate".
- 2 novembre 2026 (versione 10): attrezzi in casa nascosti per ora (`AppFlags.HOME_EQUIPMENT` = false): il passo
  "homeEquipment" non si mostra. Nuovo filtro "Corpo libero" citato nei passi "exercisesTab" e "addExercise"
  (`tutorial.exercisesTab.body`, `tutorial.addExercise.body`). Stessi passi su Android e iOS.
- 2 novembre 2026 (versione 11): "Fai esercizio alternativo". Nuovo passo "alternative" subito dopo "session", con il
  disegno della sessione (testi `tutorial.alternative.*`). Test: 24 passi in tutto, 21 mostrati. Stessi passi su Android e iOS.
- 2 novembre 2026 (versione 12): Schede pronte con la difficoltà evidenziata. Aggiornato solo il testo del passo "presets"
  (`tutorial.presets.body`): cita "scegli la tua scheda di esercizi" e la pastiglia colorata della difficoltà. Stessi passi su Android e iOS.
- 2 novembre 2026: passo "alternative" (`tutorial.alternative.body`) con "Sostituisci nell'elenco" (alternativa definitiva).
  Stesso testo su Android e iOS; nessun passo nuovo, versione invariata (11).
- 3 novembre 2026: passo "Elenchi e schede" (`tutorial.exercisesLinks.body`): la scheda si carica "da una foto" (prima
  "da foto, PDF, Word o Excel"), perché l'importazione da file è disattivata (`AppFeatures`). Stesso testo su Android e
  iOS; nessun passo nuovo, versione invariata. Quando si riattivano i file, rimettere "da foto, PDF, Word o Excel"
  (in inglese "from a photo, PDF, Word or Excel").
- 3 novembre 2026 (versione 13): avviso a voce nella pausa prima dell'ultima serie. Aggiornato il testo del passo
  "session" (`tutorial.session.body`): la voce avvisa dell'ultima serie e presenta il prossimo esercizio (nome, muscoli,
  attrezzo, dove mettere il telefono). Nessun passo nuovo; stessi testi su Android e iOS.
- 3 novembre 2026 (versione 14): attrezzi in casa di nuovo visibili (`AppFlags.HOME_EQUIPMENT` = true): torna il passo
  "homeEquipment" dopo "exercisesLinks". Stessi passi su Android e iOS.
- 3 novembre 2026: caricamento schede spento anche da foto: il passo "Elenchi e schede" usa `tutorial.exercisesLinks.bodyManual`
  (scheda inserita a mano) finché `AppFeatures.planImportEnabled` è falso; `tutorial.exercisesLinks.body` resta per la riattivazione.
  Stessi passi su Android e iOS, versione del tutorial invariata.
- 3 novembre 2026: licenze gratuite manuali. Aggiornato il testo del passo "plans" (`tutorial.plans.body`): se c'è una
  licenza gratuita, nei Piani si vede fino a quando vale. Stesso testo su Android e iOS; nessun passo nuovo, versione invariata.
- 4 novembre 2026: passo "exercisesTab" (`tutorial.exercisesTab.body`): cita il filtro testuale "Cerca esercizio", ora
  primo dei filtri. Nessun passo nuovo.
- 4 novembre 2026 (versione 15): gli avvisi (voce, suono, vibrazione, prova) passano dalla scheda Allenamento alla
  schermata "Voce e musica" dell'Area personale. Il passo "cues" ora è nell'Area personale, subito dopo "replay" (stesso ordine della
  schermata), e illumina la voce "Voce e musica" (`TutorialTarget.INFO_AUDIO` / `infoAudio`; tolto `WORKOUT_CUES` / `workoutCues`).
  Testi `tutorial.cues.title` ("Voce e musica") e `tutorial.cues.body` aggiornati. Android fatto; iOS da fare sul Mac.
- 4 novembre 2026: tolto il piano Mid, il Full si chiama "Pro" (abbonamento Pro). Aggiornati i testi dei passi che
  citavano Mid o Full (`list`, `variedSets`, `presets`, `planReview`, `exercisesTab`, `exercisesLinks`, `homeEquipment`,
  `nutritionProfile`, `plans`). Nessun passo nuovo, versione invariata (15). Android fatto; iOS da fare sul Mac.
- 4 novembre 2026 (versione 16): "Crea la tua scheda". Aggiornato solo il testo del passo "presets" (`tutorial.presets.body`):
  cita la scheda su misura da altezza, peso, sesso, età, obiettivo, esperienza, allenamenti a settimana e luogo (Pro), le
  schede multiple rinominabili e il rosso per Esperto. Android: testo in `android/tools/android_strings.json` (sovrascrive
  quello del catalogo iOS). `TutorialGuide.VERSION` = 16 su Android; su iOS da portare (vedi HANDOFF).
- 6 novembre 2026 (versione 19): "Cerca" in Elenchi e nuova zona Glutei. Aggiornati i testi del passo "exercisesLinks"
  (`tutorial.exercisesLinks.body` e `bodyManual`). Nessun passo nuovo. `TutorialGuide.VERSION` = 19 su Android; iOS da portare.
- 6 novembre 2026 (versione 20): schede da 2 allenamenti a settimana. Aggiornato solo il testo del passo "presets"
  (`tutorial.presets.body`, Android in `android/tools/android_strings.json`): "allenamenti a settimana (2, 3 o 4)" e la nuova
  scheda pronta "Full body in 2 allenamenti". Nessun passo nuovo. `TutorialGuide.VERSION` = 20 su Android; iOS da portare.
- 6 novembre 2026 (versione 23): "Crea la tua scheda" da 1 a 7 allenamenti a settimana. Aggiornato solo il testo del passo
  "presets" (`tutorial.presets.body`, Android in `android/tools/android_strings.json`): "allenamenti a settimana (da 1 a 7;
  con 7 uno è di stretching)". Nessun passo nuovo. `TutorialGuide.VERSION` = 23 su Android; iOS da portare
  (`docs/PROMPT_MAC_2026-11-06_scheda_1-7_allenamenti.md`).
- 6 novembre 2026 (versione 24): pagina Allenamento riorganizzata. Senza elenchi, nel Pro, subito "Crea la tua scheda" al
  posto della card vuota; "Cambia elenco" diventa "Seleziona scheda"; "Aggiungi esercizio" dentro l'elenco (in fondo agli
  esercizi, o subito se l'elenco è vuoto: al passo "addExercise" il riquadro degli esercizi si apre da solo); tutte le schede
  in un riquadro chiuso "Le tue schede" sotto l'elenco; "Storico allenamenti" spostato in fondo al Profilo. Passi "history" e
  "planReview" spostati dopo "profileCharts" (scheda Profilo, `TutorialTarget.PROFILE_HISTORY` = "profile.history", tolto
  `WORKOUT_HISTORY`). Testi aggiornati: `tutorial.list.body`, `tutorial.addExercise.body`, `tutorial.presets.title/body`,
  `tutorial.history.body`. `TutorialGuide.VERSION` = 24 su Android; iOS da portare (`script per ios/2026110605.md`).
- 9 novembre 2026 (versione 25): "Consigliati per te" tolto dalla scheda Esercizi e spostato in Allenamento > Aggiungi
  esercizio (riquadro chiuso sotto i filtri, solo Pro; tocco = aggiunta all'elenco). Testi aggiornati:
  `tutorial.exercisesTab.body` (tolta la frase sui consigliati) e `tutorial.addExercise.body`. iOS da portare
  (`docs/PROMPT_MAC_2026-11-09_consigliati_in_allenamento.md`).
- 9 novembre 2026 (versione 26): pagina Allenamento. "Le mie schede" (schede create e scritte a mano) dentro l'elenco, sotto
  "Esercizi caricati"; "Crea la tua scheda" sotto Reset, fuori dall'elenco; "Schede pronte" in un riquadro a parte (target del
  passo "presets"), ordinate per allenamenti a settimana; nascosti per il momento "Consigliata per te" (scheda del mese) e
  "Consigliati per te" in Aggiungi esercizio. Testi aggiornati: `tutorial.list.body`, `tutorial.addExercise.body`,
  `tutorial.presets.title/body`. iOS da portare (`docs/PROMPT_MAC_2026-11-09_schede_allenamento.md`).
- 9 novembre 2026 (versione 27): esercizio alternativo unificato con la modifica dei parametri. Toccando l'alternativa si
  apre la modifica (serie, ripetizioni, peso, pausa, consigli), precompilata dall'esercizio originale; in fondo "Solo per
  questa sessione" (nuova chiave `alternative.useOnce`) e, per un esercizio dell'elenco, "Sostituisci nell'elenco" (con
  conferma), tolto dalla schermata Pronto. Aggiornato il testo `tutorial.alternative.body`. Nota `alternative.note` non
  ancora aggiornata (la sistema l'utente). iOS da portare (`docs/PROMPT_MAC_2026-11-09_alternativo_e_modifica.md`).
- 9 novembre 2026 (versione 29 su Android): "Attrezzi in casa" diventa "Attrezzi a disposizione" e passa dentro il
  riquadro dei filtri, sotto la figura e le pillole dei muscoli scelti (Esercizi, Aggiungi esercizio, Esercizio
  alternativo); il filtro "Solo i miei attrezzi" diventa "Solo attrezzi disponibili" e, acceso, mette in evidenza gli
  attrezzi segnati. Il passo "homeEquipment" punta ancora a `exercises.equipment`, ora sulla sezione nei filtri.
  Aggiornati `tutorial.homeEquipment.title/body`. iOS da portare (`docs/PROMPT_MAC_2026-11-09_attrezzi_a_disposizione.md`).
- 9 novembre 2026 (versione 32 su Android): solo testi. Passo "session": anche avanti/indietro; passo "alternative": disponibile anche
  nella matita dell'esercizio; passo "list": "Esercizio successivo" acceso di default nei nuovi elenchi e "Consiglio per oggi" con peso
  di partenza; passo "homeEquipment": anello pilates; passo "exercisesLinks": la scheda a mano propone gli esercizi dell'elenco.
  iOS da portare (`docs/PROMPT_MAC_2026-11-09_pesi_anello_avanti_indietro.md`).
- 18 novembre 2026 (versione 33 su Android): fumetto con altezza massima e testo scorrevole (Avanti non finisce più fuori
  dallo schermo); accorciati i testi lunghi (`list`, `presets`, `session`, `addExercise`, `variedSets`, `alternative`,
  `exercisesTab`, `exercisesLinks` e `bodyManual`, `homeEquipment`, `planReview`); passo "strap" con l'avviso di tenere l'app
  aperta e lo schermo acceso durante le ripetizioni (lo stesso avviso, `workout.keepAppOpen`, è nella schermata Pronto).
  Testi aggiornati con `Claude outputs/tutorial_testi_brevi/tutorial_testi_brevi.py`.
  iOS da portare (`docs/PROMPT_MAC_2026-11-18_tutorial_testi_brevi.md`).
- 18 novembre 2026 (versione 34 su Android): passo "presets" riscritto per la card "Crea una scheda" con "Su misura"
  e "Da lista di esercizi" (esercizi scelti dal catalogo). iOS da portare
  (`docs/PROMPT_MAC_2026-11-18_crea_scheda_da_lista.md`).
- 19 novembre 2026 (versione 35 su Android): solo testi, stessi passi. Passo "session": esercizi a tempo (plank) con il
  timer, "Ferma musica" e ripresa dell'esercizio interrotto da Allenamento; passo "presets": gli esercizi della scheda si
  scelgono dal catalogo e si cambiano quando si vuole, anche nelle schede su misura ("Modifica esercizi").
  Il testo di `tutorial.presets.body` è aggiornato sia in `App/Localizable.xcstrings` sia in `android/tools/android_strings.json`.
  iOS da portare (`docs/PROMPT_MAC_2026-11-19_segnalazioni_tester.md`).
