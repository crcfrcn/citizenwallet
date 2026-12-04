<!-- readme-language-menu:start -->
<div align="right">
<details>
<summary><img src="../../language.svg" width="18" height="18" alt="Sprache"> <strong>Deutsch</strong></summary>

<p>
<a href="../../../../README.md" lang="zh-CN" hreflang="zh-CN">简体中文</a><br>
<a href="../zh-TW/README.md" lang="zh-TW" hreflang="zh-TW">繁體中文</a><br>
<a href="../en/README.md" lang="en" hreflang="en">English</a><br>
<a href="../es/README.md" lang="es" hreflang="es">Español</a><br>
<a href="../fr/README.md" lang="fr" hreflang="fr">Français</a><br>
<a href="../de/README.md" lang="de" hreflang="de">Deutsch ✓</a><br>
<a href="../it/README.md" lang="it" hreflang="it">Italiano</a><br>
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

<p align="center"><img src="../../../../icons/citizen-logo.png" width="96" alt="CitizenWallet-Logo"></p>

# CitizenWallet

**Es ist Ihr eigenes Portemonnaie und Sie treffen die Entscheidung selbst. Lesen Sie zunächst genau durch, was Sie unterschreiben möchten, und bestätigen Sie es dann persönlich.**

CitizenWallet ist ein Offline-Kontoverwaltungs- und QR-Code-Signaturprodukt für iOS und Android. Es speichert Konten auf unabhängigen Geräten, prüft Anfragen von CitizenApp, Knoten oder anderen unterstützten Produkten und gibt signierte Ergebnisse zurück, indem es auf QR-Codes antwortet.

[Fangen Sie an](#start) · [Scannen Sie den QR-Code zum Unterschreiben](#signing) · [Die Grenze überprüfen](#review) · [Entwicklung und Bau](#build) · [Quellcode-Navigation](#source)

![Produkterlebnis-Illustration für Offline-Wallet-Management, Überprüfung und Bestätigung](../../../../icons/story.gif)

## Produkt Arbeitsteilung

![Netzwerkgebundene Produkte generieren Anfragen, Signaturen werden offline CitizenWallet überprüft, und verbundene Produkte senden und abfragen weiterhin](overview.svg) und fragt diese ab

| Produkte | Verantwortungsvolle Dinge |
|---|---|
| CitizenApp, Knoten oder Workbench | Starten Sie Geschäfte, bereiten Sie überprüfbare Anfragen vor, übertragen Sie Transaktionen und lesen Sie Ergebnisse in der Kette |
| CitizenWallet | Konten erstellen und wiederherstellen, offline überprüfen, Signatur autorisieren, Antwortcode präsentieren |
| CitizenChain Laufzeit | Überprüfen Sie Signaturen, Geschäftsqualifikationen und On-Chain-Regeln, um die tatsächlichen Ausführungsergebnisse zu ermitteln |

Das Wallet-Gerät muss nicht mit dem Internet verbunden sein. Die Signaturautorisierung gilt für bestimmte Anfragen und der Abschluss der Signatur sowie die Wirksamkeit der endgültigen Transaktion werden separat bestätigt.

<a id="start"></a>

## Fangen Sie an

### Holen Sie sich Software

Überprüfen Sie die Liefer- und Verifizierungsdaten der entsprechenden Plattform auf der offiziellen Release-Seite [Offizielle Veröffentlichungsseite](https://github.com/crcfrcn/citizenwallet/releases) oder nutzen Sie die Store-Kanäle, die auf der offiziellen Website geöffnet wurden. Für die Installation wird das APK von Android verwendet, für die Verteilung im Store wird AAB verwendet. iOS wird über den entsprechenden Store oder einen autorisierten Testkanal installiert und IPA erfordert entsprechende Signatur- und Vertriebsqualifikationen.

### Bereiten Sie Ihr eigenes Konto vor

1. Erstellen Sie eine neue Brieftasche oder importieren Sie sie mit Ihrer eigenen mnemonischen Phrase und den erforderlichen Wiederherstellungsinformationen.
2. Befolgen Sie die Anweisungen, um die Sicherungsbestätigung abzuschließen, und bewahren Sie die mnemonische Phrase und die entsprechenden Wiederherstellungsdaten auf.
3. Verwalten Sie Derivatekonten im selben Wallet, sehen Sie sich Kontotyp und Adresse an; Der Wallet-Name und der Kontoname können bis zu 10 Zeichen lang sein.
4. Präsentieren Sie den QR-Code des Kontos oder die öffentliche Adresse dem verbundenen Produkt. Der private Schlüssel und die mnemonische Phrase verbleiben auf Ihrem eigenen Signaturgerät und Backup.

Verschiedene Signaturmethoden leiten Konten nach ihren eigenen Regeln ab; Die in nativen Transaktionen verwendeten Phasenregeln werden durch die Zielkette bestimmt. Durch Softwareupdates oder Phasenänderungen werden Konten nicht automatisch konvertiert oder Salden migriert.

<a id="signing"></a>

## Führen Sie einen Scan durch und unterschreiben Sie

![Der Prozess der Vorbereitung von Konten, der Sicherung von Backups, dem Scannen von Anfragen, der Überprüfung von Elementen und der Vorlage von Antwortcodes](workflow.svg)

1. Wählen Sie im Online-Produkt das Geschäfts- und Signaturkonto aus und generieren Sie einen Signaturanforderungscode.
2. Verwenden Sie CitizenWallet, um die Anfrage zu scannen, um das aktuelle Konto und die tatsächliche Geschäftsbedeutung zu überprüfen.
3. Überprüfen Sie relevante Felder wie Zahlungsempfänger, Betrag, Kettenidentität, Institution, CID oder Governance-Objekt.
4. Bestätigen Sie die Signatur durch Geräteautorisierung und legen Sie den QR-Code der Signaturantwort vor; Nicht genehmigte Anträge können storniert werden.
5. Das vernetzte Produkt scannt den Antwortcode zurück und sendet weiter. Das endgültige Ausführungsergebnis wird auf dem Originalprodukt angezeigt.

Anfragen wie abgelaufene, nicht erkennbare, Parsing-Konflikte, Kontoinkonsistenzen, ungültiger Erstellungs-Hash oder Signatur-Tail und nicht unterstützte Transaktionsversionen werden abgelehnt. Sensible Daten werden nur angezeigt, wenn die Geräteschutzbedingungen erfüllt sind; Screenshots, Bildschirmaufzeichnungen oder Schutzfehler wirken sich auf den entsprechenden Anzeige- und Autorisierungsprozess aus.

<a id="review"></a>

## Welche Unternehmen können bewertet werden?

| Kategorie | Bereits mit der Szene verbunden |
|---|---|
| Identität und Autorisierung | Anmeldung, Bestätigung der Staatsbürgerschaft, erste Bindung, unterstützte Bindungsänderungen und Jobzugang |
| Fondsoperationen | Gewöhnliche Überweisungen, persönliche Mehrfachsignaturen, institutionelle Gelder, kettenübergreifende Übertragungen und externe Vermögensübertragungen innerhalb dieser Kette |
| Tausch mit Wallet | Für den direkten Austausch von Festzahlungen oder Festgeldern muss das empfangende Konto dasselbe Signaturkonto sein |
| öffentliche Verwaltung | Registrierte Vorschläge, Abstimmungen, Gesetze, Upgrades und Verifizierungsschlüssel usw. |
| Sonstige Berechtigungen | Liquidationsentschlüsselung, Bestätigung der Aufladeinformationen und registrierte Freigabe- und Bereitstellungsautorisierung |

Bei der kettenübergreifenden Übertragung werden die ursprünglich ausgegebenen Vermögenswerte verschoben, und der Zahlungsempfänger kann unterschiedlich sein; Beim Umtausch in derselben Wallet wird eine von der Person gehaltene Währung gegen eine andere getauscht, und die Ausgabe wird an dasselbe Signaturkonto zurückgegeben. Das Wallet überprüft den in der Anfrage geprüften Inhalt und erstellt keine kettenübergreifenden Aufgaben für vernetzte Produkte.

Das grüne Signierzeichen **zeigt an, dass die Registrierungsanfrage vollständig analysiert wurde und die Konto- und andere Offline-Überprüfung bestanden wurden.**-Saldo, Fondspool, Marktpreis, tatsächlicher Kurs, On-Chain-Registrierung, Endgültigkeit und Ankunft müssen noch von der Netzwerkseite überprüft werden. Wenn die Daten nicht ausreichen, werden der Erstellungs-Hash, die Asset-Nummer und die Originaleinheit angezeigt und die Währung und Genauigkeit werden nicht anhand der Nummer abgeleitet.

<a id="build"></a>

## Entwickeln, bauen und liefern

Die Schnittstelle verwendet Flutter/Dart, und der Signaturkern wird durch die Rust-Implementierung und die gemeinsame Protokollverkabelung dieses Lagers `signing/` bereitgestellt. Die Pflege und Veröffentlichung erfolgt unabhängig von der Internet-App.

Für die Erstellung des Quellcodes ist die gleiche Ebene `citizenchain/` erforderlich, die für die gemeinsame Nutzung von Sprache, QR-Code-Protokoll, Signaturauthentifizierung und eindeutigen Regeln für die vollständige Kette verwendet wird. Informationen zu Abhängigkeiten und Versionen finden Sie unter [pubspec.yaml](../../../../pubspec.yaml), [Unterschreiben Sie die Kernaussage](../../../../signing/Cargo.toml) und [Tool-Deklaration](../../../../scripts/config.mjs).

Zu den aktuellen Deklarationstools gehören Node.js `25.2.1`, Rust `1.97.1` und Flutter `3.47.2`; Mobile native Builds erfordern außerdem das entsprechende Android SDK/NDK, Xcode und CocoaPods. Die spezifische Version und die offiziellen Bereitstellungsschritte unterliegen dem [Arbeitsablauf](../../../../.github/workflows/).

```sh
node scripts/build.mjs compile android
node scripts/build.mjs compile ios
```

Wählen Sie jeweils eine Plattform aus. Der aktuelle native Eintrag liest das deklarierte native Tool-Verzeichnis, überprüft die feste offizielle CC58-Version, stellt die vollständige Kettenspezifikation und die Rust-Signaturbibliothek zusammen und erstellt sie in einem unabhängigen Projekt. Es gibt `TATA_COMPILE` für Signatur, Installation und Produktion aus und bereinigt die aktuelle Runde der temporären Site nach Abschluss; Der Anrufer muss die Produktproduktion abschließen, bevor die Website freigegeben wird. Die native iOS-Kompilierung verwendet nicht signierte Apps und die offizielle Verteilung verwendet vorhandene Workflows.

Beim Erstellen eines Produkts sollten Sie sicherstellen, dass der Signaturkern, die Kettenregeln, das QR-Code-Protokoll und die Wallet-Schnittstelle auf die gleiche Weise bereitgestellt werden. Die Offline-Überprüfung und -Rückgabe sowie die Geräteabnahme der gesamten Netzwerk-Terminal-Wallet-Isolationskette werden separat durchgeführt.

<a id="source"></a>

## Quellcode-Navigation

| Pfad | Verantwortlichkeiten |
|---|---|
| [`lib/`](../../../../lib/) | Seite, Kontointeraktion, Überprüfung des QR-Code-Scans, Geräteschutz und Prozessorganisation |
| [`signing/`](../../../../signing/) | Dieses Produkt ist ein Rust-Signatur- und Kontoableitungskern |
| [`android/`](../../../../android/)、[`ios/`](../../../../ios/) | Eingabe- und Gerätefunktionen für mobile Plattformen |
| [`test/`](../../../../test/) | Wallet-, Review-, Geräteschutz- und Build-Vertragsrückgabe |
| [`scripts/`](../../../../scripts/) | Tool-Deklaration, feste Abhängigkeitsprüfung und unabhängige Engineering-Assembly |
| [`icons/`](../../../../icons/) | Dieses Brieftaschensymbol und Anweisungen zum Produkterlebnis |

## Dokumentation und Lizenz

[Detaillierte Funktionen und Überprüfungsanweisungen](../../../../CitizenWallet.md) · [Vernetzte CitizenApp](https://github.com/crcfrcn/citizenapp) · [CitizenChain](https://github.com/crcfrcn/citizenchain) · [CitizenSDK](https://github.com/crcfrcn/citizensdk)

Unabhängiger eigener Code übernimmt [MIT](../../../../LICENSE), und Code und Abhängigkeiten von Drittanbietern behalten ihre jeweiligen Lizenzen.

---

Bei dieser Übersetzung handelt es sich um eine maschinelle Übersetzung; Die Befehle, Pfade und Schnittstellennamen bleiben gleich und die technische Bedeutung unterliegt dem ursprünglichen Text in vereinfachtem Chinesisch. [简体中文](../../../../README.md)
