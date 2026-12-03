import Foundation

/// Tutorial guidato dell'app: passi mostrati in sovraimpressione (riquadro illuminato sulla funzione + fumetto).
/// Equivalente di Tutorial.kt: stessi passi, stesso ordine, stessi identificativi.
///
/// REGOLA DI PROGETTO: a ogni modifica o aggiunta di una funzione dell'app va aggiornato questo elenco
/// (e Tutorial.kt, le stringhe tutorial.* e docs/TUTORIAL.md), poi va aumentato `TutorialGuide.version`.
///
/// Schede principali. I Piani non sono piu' una scheda: sono una voce delle Impostazioni (TutorialTarget.infoPlans).
/// `info` e' la scheda Impostazioni (ex Area personale); `profile` la scheda Profilo.
public enum TutorialTab: String, CaseIterable, Sendable { case workout, exercises, nutrition, profile, info }

/// Disegno mostrato nel fumetto dei passi senza un elemento da indicare.
public enum TutorialArt: String, Sendable { case welcome, strap, session, done }

/// Un passo. `tab` = scheda da aprire prima del passo (nil = resta dov'e');
/// `target` = identificativo dell'elemento da illuminare (nil = solo fumetto al centro con `art`).
/// I testi sono le chiavi "tutorial.<id>.title" e "tutorial.<id>.body".
public struct TutorialStep: Hashable, Sendable {
    public let id: String
    public let tab: TutorialTab?
    public let target: String?
    public let art: TutorialArt?

    public init(_ id: String, tab: TutorialTab? = nil, target: String? = nil, art: TutorialArt? = nil) {
        self.id = id; self.tab = tab; self.target = target; self.art = art
    }

    public var titleKey: String { "tutorial.\(id).title" }
    /// "Elenchi e schede": senza caricamento schede (file o foto) si usa il testo che parla solo dell'inserimento a mano.
    public var bodyKey: String {
        id == "exercisesLinks" && !AppFeatures.planImportEnabled ? "tutorial.exercisesLinks.bodyManual" : "tutorial.\(id).body"
    }
}

/// Identificativi degli elementi illuminabili (stessi nomi su Android).
public enum TutorialTarget {
    public static let tabWorkout = "tab.workout"
    public static let tabExercises = "tab.exercises"
    public static let tabNutrition = "tab.nutrition"
    public static let tabInfo = "tab.info"
    /// Scheda Profilo: titolo, muscoli allenati, grafici dell'andamento.
    public static let tabProfile = "tab.profile"
    public static let profileMuscles = "profile.muscles"
    public static let profileCharts = "profile.charts"
    /// Pulsante «Storico allenamenti», in fondo alla scheda Profilo (prima era in Allenamento).
    public static let profileHistory = "profile.history"
    public static let workoutList = "workout.list"
    public static let workoutAdd = "workout.add"
    public static let workoutPresets = "workout.presets"
    public static let workoutFree = "workout.free"
    public static let exercisesLinks = "exercises.links"
    public static let exercisesEquipment = "exercises.equipment"
    public static let nutritionProfile = "nutrition.profile"
    public static let infoPlans = "info.plans"
    public static let infoTutorial = "info.tutorial"
    public static let infoAppearance = "info.appearance"
    public static let infoSuggest = "info.suggest"
    /// Voce "Voce e musica" delle Impostazioni (avvisi, voce, musica).
    public static let infoAudio = "info.audio"
    /// Voce "Promemoria" delle Impostazioni (giorni e orari degli allenamenti, 30 novembre 2026).
    public static let infoReminders = "info.reminders"
}

public enum TutorialGuide {
    /// Versione del tutorial: aumentarla a ogni aggiornamento dei passi. Viene salvata quando l'utente lo
    /// completa o lo salta; il tutorial parte da solo solo se non e' mai stato visto (valore salvato 0).
    public static let version = 37  // 2: "Aggiungi esercizio" e "Schede pronte"; 3: scelta del tema grafico;
                                    // 4: passi della Nutrizione nascosti mentre la scheda e' disattivata;
                                    // 5: i Piani passano dalla barra delle schede all'Area personale;
                                    // 6: "Suggerisci una funzione" (ultima voce dell'Area personale);
                                    // 7: serie diverse (ripetizioni e peso di ogni serie, dalla matita dell'esercizio);
                                    // 8: attrezzi in casa e filtro "Solo i miei attrezzi" (piano Pro);
                                    // 9: revisione della scheda ogni due settimane (piano Pro);
                                    // 10: attrezzi in casa nascosti; filtro "Corpo libero" nei testi di Esercizi e Aggiungi esercizio
                                    // 11: "Fai esercizio alternativo" dalla schermata di avvio dell'esercizio
                                    // 12: difficoltà evidenziata e "Scegli la tua scheda di esercizi" nel passo "presets"
                                    // 13: avviso a voce prima dell'ultima serie con il prossimo esercizio, nel passo "session"
                                    // 14: attrezzi in casa di nuovo visibili (passo "homeEquipment" dopo "exercisesLinks")
                                    // 15: avvisi spostati in Area personale > Voce e musica (passo "cues" dopo "replay", stesso ordine della schermata)
                                    // 16: "Crea la tua scheda" (scheda su misura da altezza, peso, sesso e obiettivo) nel passo "presets"
                                    // 17: nuova scheda Profilo (dati, avatar, muscoli, grafici); 'Area personale' diventa 'Impostazioni'
                                    // 18: calorie bruciate (stima) negli esercizi fatti, nel riepilogo e totale in fondo all'elenco
                                    // 19: "Cerca" in Elenchi (nome dell'elenco o esercizio) e zona Glutei, nel passo "exercisesLinks"
                                    // 20: schede da 2 allenamenti a settimana ("Crea la tua scheda" e "Full body in 2 allenamenti") nel passo "presets"
                                    // 21: tutti gli elenchi in cima a Esercizi (chiusi) e distretti muscolari coinvolti, nel passo "exercisesTab"
                                    // 22: tutte le schede in fondo ad Allenamento (tue "Fatta da te", create "Creata dall'app", pronte), nel passo "presets"
                                    // 23: "Crea la tua scheda" da 1 a 7 allenamenti a settimana (con 7 uno è di stretching), nel passo "presets"
                                    // 24: Allenamento riorganizzato: «Seleziona scheda», «Aggiungi esercizio» dentro l'elenco, riquadro «Le tue schede» sotto l'elenco; «history» e «planReview» passano alla scheda Profilo
                                    // 25: "Consigliati per te" spostato da Esercizi ad Aggiungi esercizio (riquadro chiuso, tocco = aggiungi)
                                    // 26: Allenamento: "Le mie schede" sotto Esercizi caricati, "Crea la tua scheda" sotto Reset, "Schede pronte" a parte; consigliati nascosti
                                    // 27: esercizio alternativo: scelta + parametri, poi "Solo per questa sessione" o "Sostituisci nell'elenco" (passo "alternative")
                                    // 28: elenchi dell'utente in cima a Esercizi rinominati "Le mie schede" (passo "exercisesTab")
                                    // 29: "Attrezzi in casa" diventa "Attrezzi a disposizione", dentro i filtri sotto la figura; filtro "Solo attrezzi disponibili" con gli attrezzi segnati in evidenza (passo "homeEquipment")
                                    // 30: asse del movimento (su/giù o sinistra/destra) nel passo "session"; tolto Apple Salute/Health Connect da "infoTab"
                                    // 31: Esercizi: tolta la sezione "Le mie schede", "Cerca esercizio" sotto la figura (passo "exercisesTab")
                                    // 32: avanti/indietro nel passo session, Esercizio successivo acceso di default, Consiglio per oggi con peso di partenza, alternativo anche in modifica, scheda a mano dal catalogo, anello pilates
                                    // 33: testi più corti, fumetto scorrevole con i pulsanti sempre visibili; nel passo "strap" l'avviso di tenere l'app aperta
                                    // 34: passo "presets": card "Crea una scheda" con "Su misura" e "Da lista di esercizi"
                                    // 35: esercizi a tempo, "Ferma musica" e ripresa dopo un'interruzione nel passo "session"; catalogo e
                                    //     "Cambia esercizio" nell'editor delle schede, "Modifica esercizi" delle schede su misura (passo "presets")
                                    // 36: "Correggi serie" in pausa (Pro) nel passo "session"; zone, "Cerca esercizio o muscolo" e pillole
                                    //     "Attrezzo" (Pro) nel passo "exercisesTab"
                                    // 37: nuovo passo "reminders" (Impostazioni > Promemoria) dopo "cues"

    /// Tutti i passi, compresi quelli delle funzioni disattivate.
    public static let allSteps: [TutorialStep] = [
        TutorialStep("welcome", art: .welcome),
        TutorialStep("strap", art: .strap),
        TutorialStep("workoutTab", tab: .workout, target: TutorialTarget.tabWorkout),
        TutorialStep("list", tab: .workout, target: TutorialTarget.workoutList),
        TutorialStep("addExercise", tab: .workout, target: TutorialTarget.workoutAdd),
        TutorialStep("variedSets", tab: .workout, target: TutorialTarget.workoutList),
        TutorialStep("presets", tab: .workout, target: TutorialTarget.workoutPresets),
        TutorialStep("session", art: .session),
        TutorialStep("alternative", art: .session),
        TutorialStep("free", tab: .workout, target: TutorialTarget.workoutFree),
        TutorialStep("exercisesTab", tab: .exercises, target: TutorialTarget.tabExercises),
        TutorialStep("exercisesLinks", tab: .exercises, target: TutorialTarget.exercisesLinks),
        TutorialStep("homeEquipment", tab: .exercises, target: TutorialTarget.exercisesEquipment),
        TutorialStep("nutritionTab", tab: .nutrition, target: TutorialTarget.tabNutrition),
        TutorialStep("nutritionProfile", tab: .nutrition, target: TutorialTarget.nutritionProfile),
        TutorialStep("profileTab", tab: .profile, target: TutorialTarget.tabProfile),
        TutorialStep("profileMuscles", tab: .profile, target: TutorialTarget.profileMuscles),
        TutorialStep("profileCharts", tab: .profile, target: TutorialTarget.profileCharts),
        TutorialStep("history", tab: .profile, target: TutorialTarget.profileHistory),
        TutorialStep("planReview", tab: .profile, target: TutorialTarget.profileHistory),
        TutorialStep("infoTab", tab: .info, target: TutorialTarget.tabInfo),
        TutorialStep("plans", tab: .info, target: TutorialTarget.infoPlans),
        TutorialStep("appearance", tab: .info, target: TutorialTarget.infoAppearance),
        TutorialStep("replay", tab: .info, target: TutorialTarget.infoTutorial),
        TutorialStep("cues", tab: .info, target: TutorialTarget.infoAudio),
        TutorialStep("reminders", tab: .info, target: TutorialTarget.infoReminders),
        TutorialStep("suggest", tab: .info, target: TutorialTarget.infoSuggest),
        TutorialStep("done", art: .done)
    ]

    /// Schede principali visibili (la Nutrizione solo se attiva: AppFeatures.nutritionEnabled).
    public static var visibleTabs: [TutorialTab] {
        TutorialTab.allCases.filter { $0 != .nutrition || AppFeatures.nutritionEnabled }
    }

    /// Passi mostrati: si saltano quelli delle schede e delle funzioni disattivate (attrezzi in casa: AppFlags.homeEquipment).
    public static let steps: [TutorialStep] = allSteps.filter {
        ($0.tab.map(visibleTabs.contains) ?? true) && ($0.id != "homeEquipment" || AppFlags.homeEquipment)
    }

    /// Il tutorial parte da solo al primo avvio (dopo disclaimer e consenso) se non e' mai stato completato o saltato.
    public static func shouldAutoStart(seenVersion: Int) -> Bool { seenVersion <= 0 }

    /// Indice del passo successivo (nil = fine).
    public static func next(_ index: Int) -> Int? { index + 1 < steps.count ? index + 1 : nil }

    /// Indice del passo precedente (nil = siamo al primo).
    public static func previous(_ index: Int) -> Int? { index > 0 ? index - 1 : nil }
}
