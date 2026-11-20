# SoundStudio

App iOS per esercitarsi con chitarra e pianoforte: carichi un brano (file audio o link diretto) e ottieni accordi semplificati sopra il testo, con riproduzione sincronizzata, rallentamento, trasposizione, capotasto, diagrammi, correzione manuale ed esportazione in ChordPro e PDF.

Il progetto ha tre parti, tutte con la grafica hardware MBStudio91 (telaio nero, serigrafia bianca, LED ambra per gli accordi, font Bebas Neue e Antonio):

- `ios/` — l'app SwiftUI, un solo codice per iPhone, iPad (iOS 17+) e Mac (macOS 14+)
- `server/` — il server di analisi in Python (Demucs, autochord, librosa, Whisper)
- `web/` — la versione nel browser: un solo file `index.html`. Senza server riconosce accordi, tempo e tonalità direttamente sul computer (il file non viene inviato a nessuno); con il server aggiunge separazione della voce e testo

## Compilazione automatica

A ogni aggiornamento GitHub compila l'app per Mac e per iPhone (simulatore), controlla il server e pubblica nella pagina **Releases** l'app per Mac (`SoundStudio-mac.zip`) e la versione web (`SoundStudio-web.html`).

L'analisi gira sul server perché separazione delle tracce e trascrizione sono troppo pesanti per il telefono.

## 1. Cosa ti serve

- Un Mac con l'ultima versione di Xcode richiesta da Apple per le nuove pubblicazioni
- L'iscrizione all'Apple Developer Program (a pagamento, annuale)
- Un server Linux con Docker, almeno 4 vCPU e 8–16 GB di RAM, e un dominio che punti al server
- Una pagina web pubblica con l'informativa privacy (puoi partire da `PRIVACY.md`)

## 2. Avviare il server

```bash
cd server
cp .env.example .env        # imposta DOMAIN e una APP_KEY lunga e casuale
docker compose up -d --build
curl -H "X-App-Key: LA_TUA_CHIAVE" https://api.tuodominio.it/health
```

Caddy ottiene il certificato HTTPS in automatico (obbligatorio: iOS blocca le connessioni non cifrate). Per la modalità accordi avanzati: `docker compose build --build-arg WITH_ADVANCED=1`.

L'audio caricato e le tracce separate vengono cancellati dopo 24 ore (`JOB_TTL_HOURS`). Su sola CPU un brano di 4 minuti richiede qualche minuto; con una GPU i tempi si riducono molto.

## 3. Configurare e compilare l'app

1. Apri `ios/SoundStudio/App/AppConfig.swift` e imposta `serverURL`, `appKey` (uguale a `APP_KEY` del server) e `privacyPolicyURL`.
2. In `ios/project.yml` imposta `DEVELOPMENT_TEAM` (il tuo Team ID) e, se vuoi, cambia `PRODUCT_BUNDLE_IDENTIFIER`.
3. Genera il progetto Xcode:
   ```bash
   brew install xcodegen
   cd ios && xcodegen generate
   open SoundStudio.xcodeproj
   ```
   Il progetto contiene due target che condividono lo stesso codice: `SoundStudio` (iPhone e iPad) e `SoundStudioMac` (Mac).
4. Prova su simulatore, su un iPhone reale e sul Mac (scegli "My Mac" come destinazione) con brani italiani e inglesi, uno strumentale e un file non valido.

### Differenze sul Mac

- Finestra con la libreria a sinistra e lo spartito a destra (la stessa disposizione compare anche su iPad).
- Scorciatoie: barra spaziatrice per riproduci/pausa, ⌘N per un nuovo brano, ⌘Z per annullare una correzione; clic destro su un brano per rinominarlo o eliminarlo.
- L'esportazione apre il pannello "Salva" invece del foglio di condivisione.
- L'app gira in sandbox con tre permessi: connessione in uscita, accesso ai file scelti dall'utente, salvataggio dei file esportati (`SoundStudioMac.entitlements`).

## 4. Pubblicare sull'App Store

1. In App Store Connect crea l'app con il bundle ID `com.mbstudio91.soundstudio` e aggiungi entrambe le piattaforme, iOS e macOS. Con lo stesso bundle ID l'app è un unico prodotto: chi la scarica su iPhone la trova anche sul Mac (Universal Purchase).
2. In Xcode archivia e carica ciascun target: scegli lo schema `SoundStudio` (destinazione "Any iOS Device"), poi lo schema `SoundStudioMac` (destinazione "Any Mac"), e per ognuno Product → Archive → Distribute App → App Store Connect.
3. Nella sezione Prezzi e disponibilità disattiva "Rendi disponibile l'app per iPhone e iPad sui Mac con Apple Silicon", altrimenti sul Mac App Store comparirebbero due versioni.
4. Prova le build con TestFlight (disponibile anche per Mac).
5. Compila la scheda per ogni piattaforma: descrizione, parole chiave, categoria Musica, screenshot (iPhone 6,9", iPad 13" e Mac con proporzione 16:10, per esempio 2880×1800), URL dell'informativa privacy.
6. Privacy dell'app (questionario): dati raccolti "Dati audio", usati per "Funzionalità dell'app", non collegati all'identità, non usati per il tracciamento. Il file `PrivacyInfo.xcprivacy` incluso dichiara le stesse cose.
7. Note per la revisione: spiega che l'app analizza file audio forniti dall'utente e allega un link diretto a un file mp3 di prova senza diritti (per esempio un brano tuo), così il revisore può testare senza cercarne uno. Il server deve restare acceso durante la revisione.
8. Crittografia: l'app usa solo HTTPS, per questo `ITSAppUsesNonExemptEncryption` è impostato a `false`.

### Perché niente link a YouTube, Spotify e simili

La linea guida 5.2.3 di Apple vieta alle app di scaricare o convertire contenuti da servizi di terze parti come YouTube, SoundCloud o Apple Music senza autorizzazione esplicita. Per questo l'app accetta solo link diretti a file audio (mp3, wav, flac, m4a) e rifiuta le pagine web.

## 5. Stato del codice e cosa verificare

- Il server è stato provato con i passaggi pesanti simulati: endpoint, coda, rianalisi, errori e conversione delle etichette degli accordi funzionano. La pipeline reale (Demucs, autochord, Whisper) va provata sul tuo server con l'immagine Docker.
- Il codice Swift non è stato compilato in questo ambiente: alla prima apertura in Xcode compila entrambi i target e correggi eventuali avvisi o piccoli errori segnalati.
- Le versioni delle librerie in `requirements.txt` sono bloccate per compatibilità (numpy < 2, torch 2.3, TensorFlow 2.15, Python 3.10). Se cambi versioni, riprova l'intera pipeline.
- La modalità avanzata usa `lv-chordia`: verifica il formato del risultato con un brano di prova, la funzione `_advanced_raw` in `server/app/pipeline.py` gestisce i formati più probabili.

## Struttura

```
ios/
  project.yml                 progetto XcodeGen (target iOS e macOS)
  SoundStudio/
    App/                      avvio app, configurazione, adattatori iOS/macOS
    Model/                    dati, allineamento accordi-testo, teoria accordi, diteggiature
    Services/                 client API, libreria locale, player, esportazione
    Views/                    libreria, nuovo brano, spartito, diagrammi
    Assets.xcassets           icona e colore d'accento
    PrivacyInfo.xcprivacy     manifesto privacy richiesto da Apple
server/
  app/main.py                 API FastAPI e coda dei lavori
  app/pipeline.py             analisi audio
  Dockerfile, docker-compose.yml, Caddyfile, .env.example
```

## Crediti grafici

Font Bebas Neue (© Dharma Type) e Antonio (© Vernon Adams), SIL Open Font License 1.1 (`ios/SoundStudio/Fonts/OFL-*.txt`). Logo e icona © MBStudio91.
