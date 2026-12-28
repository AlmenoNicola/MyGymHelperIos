# Testi per App Store Connect (aggiornati il 28 dicembre 2026)

Descrivono solo le funzioni attive: niente nutrizione, importazione delle schede, Apple Salute, Spotify o Apple Watch.
Nessuna formulazione medica e nessun riferimento ad Android. Verifica che il nome "MyGymHelper" sia libero.

## Italiano
- **Nome**: MyGymHelper
- **Sottotitolo** (max 30): Conta ripetizioni e serie
- **Parole chiave** (max 100): palestra,allenamento,ripetizioni,serie,scheda,pesi,forza,recupero,esercizi,muscoli,timer
- **Testo promozionale** (max 170): Lega il telefono al braccio o alla gamba: MyGymHelper conta le ripetizioni e ti dice quando ripartire.
- **Descrizione**:

```text
MyGymHelper conta le ripetizioni con i sensori di movimento dell'iPhone. Fissa il telefono al braccio o alla gamba, avvia la serie e allenati: l'app conta, ti dice quando la serie è finita e quando ripartire, con voce, suono e vibrazione.

ALLENAMENTO
• Serie, ripetizioni, peso e pausa per ogni esercizio, con conto alla rovescia e riepilogo.
• Guida vocale che spiega l'esercizio e annuncia il successivo.
• Ti sei fermato prima? Segna le ripetizioni fatte davvero.
• Calibrazione per ogni posizione del telefono.

ESERCIZI E SCHEDE
• Catalogo con i muscoli coinvolti, ricerca e filtri.
• Mappa del corpo per scegliere i muscoli da allenare.
• Schede pronte e scheda su misura in base a obiettivo ed esperienza.

PROGRESSI E CONSIGLI
• Statistiche dei muscoli e grafici dell'andamento.
• Suggerimenti su carico, serie e pause in base ai tuoi allenamenti.

PRIVACY
• I dati su salute e allenamenti restano sul telefono.
• L'account (Apple o Google) è facoltativo: serve a collegare il tuo abbonamento.

PIANI
Free: conteggio delle ripetizioni e un esercizio per gruppo muscolare. Pro: catalogo completo, elenchi salvati, schede, consigli e statistiche.
Pro è un abbonamento mensile o annuale, con 7 giorni di prova gratuita alla prima iscrizione per chi ne ha diritto. Si rinnova automaticamente se non lo disdici almeno 24 ore prima della scadenza, dalle impostazioni del tuo account Apple.

IMPORTANTE
MyGymHelper fornisce indicazioni generali, non è un dispositivo medico e non sostituisce medico, personal trainer o nutrizionista. Le calorie sono stime. Consulta un medico prima di iniziare o cambiare allenamento e fermati se senti dolore.

Condizioni d'uso: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy: https://mygymhelper-site.github.io/privacy.html
```

## English
- **Name**: MyGymHelper
- **Subtitle**: Count your reps and sets
- **Keywords**: gym,workout,reps,sets,training,weights,strength,rest timer,exercises,muscles,plan,log
- **Promotional text**: Strap your phone to your arm or leg: MyGymHelper counts your reps and tells you when to go again.
- **Description**:

```text
MyGymHelper counts your reps with the iPhone motion sensors. Strap the phone to your arm or leg, start the set and train: the app counts, tells you when the set is done and when to go again, with voice, sound and haptics.

WORKOUT
• Sets, reps, weight and rest for every exercise, with a countdown and a summary.
• Voice guidance that explains the exercise and introduces the next one.
• Stopped early? Log the reps you actually did.
• Calibration for each phone position.

EXERCISES AND PLANS
• Catalogue showing the muscles worked, with search and filters.
• Body map to pick the muscles you want to train.
• Ready-made plans, and a custom plan based on your goal and experience.

PROGRESS AND COACHING
• Muscle statistics and progress charts.
• Load, set and rest suggestions based on your workouts.

PRIVACY
• Your health and workout data stays on your phone.
• The account (Apple or Google) is optional: it links your subscription to you.

PLANS
Free: rep counting and one exercise per muscle group. Pro: full catalogue, saved lists, plans, coaching and statistics.
Pro is a monthly or yearly subscription, with a 7-day free trial on your first subscription for eligible users. It renews automatically unless cancelled at least 24 hours before the end of the period, in your Apple Account settings.

IMPORTANT
MyGymHelper provides general guidance. It is not a medical device and does not replace a doctor, personal trainer or nutritionist. Calories are estimates. Consult a doctor before starting or changing your training, and stop if you feel pain.

Terms of use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy: https://mygymhelper-site.github.io/privacy.html
```

## Abbonamenti (nome visualizzato / descrizione)
| ID | IT | EN |
| --- | --- | --- |
| app.mygymhelper.full.monthly | Pro mensile – Tutta l'app, consigli adattivi e schede | Pro monthly – Full app, adaptive coaching and plans |
| app.mygymhelper.full.yearly | Pro annuale – Tutta l'app, consigli adattivi e schede | Pro yearly – Full app, adaptive coaching and plans |

Gruppo unico "MyGymHelper"; un solo livello (Pro = 1). Offerta introduttiva: prova gratuita 1 settimana.
Se in App Store Connect i prodotti Mid esistono già, toglili dalla vendita (Rimuovi dalla vendita); gli ID non si possono riutilizzare.

## Note per la revisione (App Review Information)
"Sign-in required" acceso, con e-mail e password dell'account di prova (solo in App Store Connect, mai nel repository).

```text
MyGymHelper counts gym repetitions with the iPhone motion sensors and guides the user through sets and rest with voice, sound and haptics.

SIGN-IN
1. On first launch, accept the disclaimer. The health-data consent is optional ("Not now" also works).
2. The account is optional: "Continue without an account" opens the Free plan.
3. To see all Pro features, tap "Sign in with e-mail and password" on the "Sign in or continue" screen and use the demo account provided above. It has full Pro access, granted by us at no charge. This form is for accounts created by us; users normally sign in with Apple or Google.

HOW TO TEST REP COUNTING (a physical iPhone is needed)
1. In the Workout tab, add an exercise, for example a biceps curl, and start it.
2. Hold the phone firmly or strap it to your arm, then do slow, regular curls. The first 3 seconds calibrate the movement.
3. If you stop early, you can enter the number of reps by hand.

SUBSCRIPTIONS
Settings > plans screen: Pro monthly and Pro yearly, both with a 7-day free trial. No account is needed to subscribe. The restore button is at the top left of that screen. Privacy policy and terms links are on the same screen.

ACCOUNT DELETION
Settings > Account > Delete account. Please do not delete the demo account.

HEALTH AND PRIVACY
The app is for general fitness only. It is not a medical device and makes no diagnosis. Workout and body data stay on the device. The app does not use HealthKit in this version. Plan suggestions may use Apple's on-device model where available; nothing is sent to external AI services.
```

## Etichette privacy (App Privacy) – proposta da verificare
- Dati raccolti e collegati all'utente, solo per funzionalità dell'app e solo con un account: indirizzo e-mail, nome
  (quello dato da Google), ID utente, cronologia acquisti (stato dell'abbonamento). Come `App/PrivacyInfo.xcprivacy`.
- Nessun tracciamento. Dati sulla salute: non raccolti (restano sul dispositivo).
