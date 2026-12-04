<!-- readme-language-menu:start -->
<div align="right">
<details>
<summary><img src="../../language.svg" width="18" height="18" alt="Lingua"> <strong>Italiano</strong></summary>

<p>
<a href="../../../../README.md" lang="zh-CN" hreflang="zh-CN">简体中文</a><br>
<a href="../zh-TW/README.md" lang="zh-TW" hreflang="zh-TW">繁體中文</a><br>
<a href="../en/README.md" lang="en" hreflang="en">English</a><br>
<a href="../es/README.md" lang="es" hreflang="es">Español</a><br>
<a href="../fr/README.md" lang="fr" hreflang="fr">Français</a><br>
<a href="../de/README.md" lang="de" hreflang="de">Deutsch</a><br>
<a href="../it/README.md" lang="it" hreflang="it">Italiano ✓</a><br>
<a href="../pt/README.md" lang="pt" hreflang="pt">Português</a><br>
<a href="../ru/README.md" lang="ru" hreflang="ru">Русский</a><br>
<a href="../ar/README.md" lang="ar" hreflang="ar">العربية</a><br>
<a href="../hi/README.md" lang="hi" hreflang="hi">हिन्दी</a><br>
<a href="../ja/README.md" lang="ja" hreflang="ja">日本語</a><br>
<a href="../ko/README.md" lang="ko" hreflang="ko">한국어</a><br>
<a href="../id/README.md" lang="id" hreflang="id">Bahasa Indonesia</a><br>
<a href="../vi/README.md" lang="vi" hreflang="vi">Tiếng Việt</a><br>
<a href="../th/README.md" lang="th" hreflang="th">ไทย</a><br>
<a href="../tr/README.md" lang="tr" hreflang="tr">Türkçe</a><br>
</p>
</details>
</div>
<!-- readme-language-menu:end -->

<p align="center"><img src="../../../../icons/citizen-logo.png" width="96" alt="Logo CitizenWallet"></p>

# Portafoglio Citizen · CitizenWallet

**È il tuo portafoglio e prendi tu la decisione. Prima leggi chiaramente cosa vuoi firmare e poi confermalo di persona.**

CitizenWallet è un prodotto per la gestione degli account offline e la firma del codice QR per iOS e Android. Salva gli account su dispositivi indipendenti, esamina le richieste da CitizenApp, nodi o altri prodotti supportati e restituisce risultati firmati rispondendo ai codici QR.

[Inizia](#start) · [Scansiona il codice QR per firmare](#signing) · [Rivedere il confine](#review) · [Sviluppo e costruzione](#build) · [Navigazione del codice sorgente](#source)

![Illustrazione dell'esperienza del prodotto per la gestione, revisione e conferma offline del wallet](../../../../icons/story.gif)

## Divisione del lavoro per prodotto

![I prodotti in rete generano richieste, offline CitizenWallet revisionano le firme e i prodotti collegati continuano a inviare e interrogare](overview.svg)

| Prodotti | Cose responsabili |
|---|---|
| CitizenApp, nodo o banco di lavoro | Avvia attività, prepara richieste rivedibili, trasmetti transazioni e leggi i risultati on-chain |
| CitizenWallet | Crea e ripristina account, rivedi offline, autorizza la firma, presenta il codice di risposta |
| CitizenChain Tempo di esecuzione | Verifica le firme, le qualifiche aziendali e le regole on-chain per determinare i risultati effettivi dell'esecuzione |

Non è necessario che il dispositivo portafoglio sia connesso a Internet. L'autorizzazione alla firma è per richieste specifiche e il completamento della firma e l'efficacia della transazione finale vengono confermati separatamente.

<a id="start"></a>

## Inizia

### Ottieni il software

Controlla i dati di consegna e verifica della piattaforma corrispondente sulla pagina di rilascio ufficiale [Pagina ufficiale di rilascio](https://github.com/crcfrcn/citizenwallet/releases), oppure utilizza i canali del negozio che sono stati aperti sul sito ufficiale. Per l'installazione viene utilizzato l'APK di Android, per la distribuzione in negozio viene utilizzato AAB; iOS viene installato tramite lo store applicabile o il canale di test autorizzato e l'IPA richiede la corrispondenza delle qualifiche di firma e distribuzione.

### Prepara il tuo conto

1. Crea un nuovo portafoglio o importalo con la tua frase mnemonica e le informazioni di recupero necessarie.
2. Segui le istruzioni per completare la conferma del backup e conserva la frase mnemonica e i dati di ripristino corrispondenti.
3. Gestisci i conti derivati nello stesso portafoglio, visualizza il tipo di conto e l'indirizzo; il nome del portafoglio e il nome dell'account possono contenere fino a 10 caratteri.
4. Presentare il codice QR dell'account o l'indirizzo pubblico al prodotto connesso. La chiave privata e la frase mnemonica rimangono sul tuo dispositivo di firma e sul backup.

Diversi metodi di firma derivano gli account in base alle proprie regole; le regole di fase utilizzate nelle transazioni native sono determinate dalla catena target. Gli aggiornamenti software o i cambiamenti di fase non convertiranno automaticamente gli account né migreranno i saldi.

<a id="signing"></a>

## Completa una scansione e firma

![Il processo di preparazione degli account, sicurezza dei backup, scansione delle richieste, revisione degli elementi e presentazione dei codici di risposta](workflow.svg)

1. Seleziona il conto aziendale e quello di firma nel prodotto online e genera un codice di richiesta di firma.
2. Utilizzare CitizenWallet per scansionare la richiesta per verificare il conto corrente e l'effettivo significato aziendale.
3. Controlla i campi rilevanti come beneficiario, importo, identità della catena, istituzione, CID o oggetto di governance.
4. Confermare la firma tramite autorizzazione del dispositivo e presentare il codice QR di risposta alla firma; le richieste non approvate potranno essere annullate.
5. Il prodotto collegato in rete esegue la scansione del codice di risposta e continua a inviare, mentre il risultato dell'esecuzione finale viene visualizzato sul prodotto originale.

Richieste quali scadute, irriconoscibili, conflitti di analisi, incoerenze dell'account, hash di creazione o coda di firma non validi e versioni di transazione non supportate verranno rifiutate. I dati sensibili verranno visualizzati solo quando le condizioni di protezione del dispositivo saranno soddisfatte; screenshot, registrazioni dello schermo o errori di protezione influenzeranno il corrispondente processo di visualizzazione e autorizzazione.

<a id="review"></a>

## Quali attività possono essere revisionate?

| Categoria | Già connesso alla scena |
|---|---|
| Identità e autorizzazione | Login, conferma della cittadinanza, prima associazione, modifiche vincolanti supportate e accesso al lavoro |
| Operazioni sui fondi | Trasferimenti ordinari, multifirme personali, fondi istituzionali, trasferimenti cross-chain e trasferimenti di asset esterni all'interno di questa catena |
| Scambio con portafoglio | Per lo scambio diretto di pagamento fisso o deposito fisso, il conto ricevente deve essere lo stesso conto di firma |
| governo pubblico | Proposte registrate, voti, legislazione, aggiornamenti e chiavi di verifica, ecc. |
| Altre autorizzazioni | Decrittazione della liquidazione, conferma delle informazioni di ricarica e autorizzazione al rilascio e alla distribuzione registrata |

Il trasferimento cross-chain sposta le risorse emesse originariamente e il beneficiario può essere diverso; lo scambio nello stesso portafoglio scambia una valuta detenuta dalla persona con un'altra e l'output viene restituito allo stesso conto della firma. Il portafoglio esamina il contenuto controllato nella richiesta e non crea attività cross-chain per i prodotti collegati in rete.

**firmabile verde indica che la richiesta di registrazione è stata completamente analizzata e che l'account e altre verifiche offline sono state superate. Il saldo**, il pool di fondi, il prezzo di mercato, il tasso effettivo, la registrazione on-chain, la finalità e l'arrivo devono ancora essere verificati dal lato della rete. Quando i dati sono insufficienti, verranno visualizzati l'hash di creazione, il numero dell'asset e l'unità originale e la valuta e l'accuratezza non verranno dedotte in base al numero.

<a id="build"></a>

## Sviluppare, costruire e fornire

L'interfaccia utilizza Flutter/Dart e il core della firma è fornito dall'implementazione Rust e dal cablaggio del protocollo condiviso di questo warehouse `signing/`. Viene mantenuto e pubblicato indipendentemente dall'app Internet.

La costruzione del codice sorgente richiede lo stesso livello `citizenchain/`, utilizzato per la condivisione del linguaggio, del protocollo del codice QR, dell'autenticazione della firma e di regole uniche della catena completa. Per le dipendenze e le versioni, vedere [pubspec.yaml](../../../../pubspec.yaml), [Firma la dichiarazione principale](../../../../signing/Cargo.toml) e [Dichiarazione dello strumento](../../../../scripts/config.mjs).

Gli attuali strumenti di dichiarazione includono Node.js `25.2.1`, Rust `1.97.1` e Flutter `3.47.2`; Le build native per dispositivi mobili richiedono anche i corrispondenti Android SDK/NDK, Xcode e CocoaPods. La versione specifica e le fasi di consegna ufficiali sono soggette al flusso di lavoro [Flusso di lavoro](../../../../.github/workflows/).

```sh
node scripts/build.mjs compile android
node scripts/build.mjs compile ios
```

Scegli una piattaforma alla volta. L'attuale voce nativa legge la directory dello strumento nativo dichiarato, verifica la versione ufficiale CC58 corretta, assembla la specifica della catena completa e la libreria di firme Rust e la costruisce in un progetto indipendente. Emette `TATA_COMPILE` per firma, installazione e produzione e ripulisce l'attuale ciclo di sito temporaneo dopo il completamento; il chiamante deve completare la produzione del prodotto prima che il sito venga rilasciato. La compilazione nativa iOS utilizza app non firmate e la distribuzione ufficiale utilizza flussi di lavoro esistenti.

Quando crei un prodotto, dovresti verificare che il nucleo della firma, le regole della catena, il protocollo del codice QR e l'interfaccia del portafoglio siano consegnati nello stesso modo. La revisione offline, la restituzione e l'accettazione delle apparecchiature dell'intera catena di isolamento terminale-portafoglio della rete vengono condotte separatamente.

<a id="source"></a>

## Navigazione del codice sorgente

| percorso | Responsabilità |
|---|---|
| [`lib/`](../../../../lib/) | Pagina, interazione con l'account, revisione della scansione del codice QR, protezione del dispositivo e organizzazione del processo |
| [`signing/`](../../../../signing/) | Questo prodotto firma Rust e core di derivazione dell'account |
| [`android/`](../../../../android/)、[`ios/`](../../../../ios/) | Input della piattaforma mobile e funzionalità del dispositivo |
| [`test/`](../../../../test/) | Portafoglio, revisione, protezione del dispositivo e restituzione dei contratti di creazione |
| [`scripts/`](../../../../scripts/) | Dichiarazione dello strumento, controllo delle dipendenze fisse e assemblaggio ingegneristico indipendente |
| [`icons/`](../../../../icons/) | Questa icona del portafoglio e istruzioni sull'esperienza del prodotto |

## Documentazione e licenza

[Funzionalità dettagliate e istruzioni per la revisione](../../../../CitizenWallet.md) · [CitizenApp in rete](https://github.com/crcfrcn/citizenapp) · [CitizenChain](https://github.com/crcfrcn/citizenchain) · [CitizenSDK](https://github.com/crcfrcn/citizensdk)

Il proprio codice indipendente adotta [MIT](../../../../LICENSE), mentre il codice e le dipendenze di terze parti mantengono le rispettive licenze.

---

Questa traduzione è un traduttore automatico; i comandi, i percorsi e i nomi delle interfacce rimangono gli stessi e il significato tecnico è soggetto al testo originale in cinese semplificato. [简体中文](../../../../README.md)
