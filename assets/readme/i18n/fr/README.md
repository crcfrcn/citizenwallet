<!-- readme-language-menu:start -->
<div align="right">
<details>
<summary><img src="../../language.svg" width="18" height="18" alt="Langue"> <strong>Français</strong></summary>

<p>
<a href="../../../../README.md" lang="zh-CN" hreflang="zh-CN">简体中文</a><br>
<a href="../zh-TW/README.md" lang="zh-TW" hreflang="zh-TW">繁體中文</a><br>
<a href="../en/README.md" lang="en" hreflang="en">English</a><br>
<a href="../es/README.md" lang="es" hreflang="es">Español</a><br>
<a href="../fr/README.md" lang="fr" hreflang="fr">Français ✓</a><br>
<a href="../de/README.md" lang="de" hreflang="de">Deutsch</a><br>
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

<p align="center"><img src="../../../../icons/citizen-logo.png" width="96" alt="Logo CitizenWallet"></p>

# Portefeuille citoyen · CitizenWallet

**C'est votre propre portefeuille et vous prenez la décision vous-même. Lisez d’abord clairement ce que vous souhaitez signer, puis confirmez-le en personne.**

CitizenWallet est un produit de gestion de compte hors ligne et de signature de code QR pour iOS et Android. Il enregistre les comptes sur des appareils indépendants, examine les demandes de CitizenApp, des nœuds ou d'autres produits pris en charge et renvoie les résultats signés en répondant aux codes QR.

[Commencez](#start) · [Scannez le code QR pour signer](#signing) · [Examiner la frontière](#review) · [Développement et construction](#build) · Source [Navigation dans le code source](#source)

![Illustration de l’expérience produit pour la gestion, l’évaluation et la confirmation du portefeuille hors ligne](../../../../icons/story.gif)

## Division du travail par produit

Demande de génération de produit connecté ![Les produits en réseau génèrent des requêtes, les signatures CitizenWallet hors ligne examinent, et les produits connectés continuent de soumettre et de solliciter](overview.svg)

| Produits | Des choses responsables |
|---|---|
| CitizenApp, nœud ou atelier | Lancez des affaires, préparez des demandes révisables, diffusez des transactions et lisez les résultats en chaîne |
| CitizenWallet | Créez et restaurez des comptes, examinez hors ligne, autorisez la signature, présentez le code de réponse |
| Durée d'exécution CitizenChain | Vérifiez les signatures, les qualifications commerciales et les règles en chaîne pour déterminer les résultats d'exécution réels |

L'appareil portefeuille n'a pas besoin d'être connecté à Internet. L'autorisation de signature est destinée aux demandes spécifiques, et l'achèvement de la signature et l'entrée en vigueur de la transaction finale sont confirmés séparément.

<a id="start"></a>

## Commencez

### Obtenir un logiciel

Vérifiez les données de livraison et de vérification de la plate-forme correspondante sur la page de sortie officielle de [Page officielle de la sortie](https://github.com/crcfrcn/citizenwallet/releases), ou utilisez les canaux de magasin qui ont été ouverts sur le site officiel. L'APK d'Android est utilisé pour l'installation, AAB est utilisé pour la distribution en magasin ; iOS est installé via le magasin applicable ou un canal de test autorisé, et IPA nécessite des qualifications de signature et de distribution correspondantes.

### Préparez votre propre compte

1. Créez un nouveau portefeuille ou importez-le avec votre propre phrase mnémonique et les informations de récupération nécessaires.
2. Suivez les invites pour terminer la confirmation de la sauvegarde et conservez la phrase mnémonique et les données de récupération correspondantes.
3. Gérez les comptes dérivés dans le même portefeuille, affichez le type et l'adresse du compte ; le nom du portefeuille et le nom du compte peuvent comporter jusqu'à 10 caractères.
4. Présentez le code QR du compte ou l'adresse publique au produit connecté. La clé privée et la phrase mnémonique restent sur votre propre périphérique de signature et dans votre sauvegarde.

Différentes méthodes de signature dérivent les comptes selon leurs propres règles ; les règles d'étape utilisées dans les transactions natives sont déterminées par la chaîne cible. Les mises à jour logicielles ou les changements d'étape ne convertiront pas automatiquement les comptes ni ne migreront les soldes.

<a id="signing"></a>

## Effectuez une analyse et signez

![Le processus de préparation des comptes, de sécurisation des sauvegardes, d’analyse des requêtes, d’examen des éléments et de présentation des codes de réponse](workflow.svg)

1. Sélectionnez le compte professionnel et le compte de signature dans le produit en ligne et générez un code de demande de signature.
2. Utilisez CitizenWallet pour analyser la demande afin de vérifier le compte courant et la signification commerciale réelle.
3. Vérifiez les champs pertinents tels que le bénéficiaire, le montant, l'identité de la chaîne, l'institution, CID ou l'objet de gouvernance.
4. Confirmez la signature via l'autorisation de l'appareil et présentez le code QR de réponse à la signature ; les demandes non approuvées peuvent être annulées.
5. Le produit en réseau analyse le code de réponse et continue la soumission, et le résultat final de l'exécution est affiché sur le produit d'origine.

Les demandes telles que des conflits d'analyse expirés, méconnaissables, des incohérences de compte, un hachage de création ou une queue de signature non valide et des versions de transaction non prises en charge seront rejetées. Les données sensibles ne seront affichées que lorsque les conditions de protection de l'appareil sont remplies ; les captures d'écran, les enregistrements d'écran ou l'échec de la protection affecteront le processus d'affichage et d'autorisation correspondant.

<a id="review"></a>

## Quelles entreprises peuvent être examinées ?

| Catégorie | Déjà connecté à la scène |
|---|---|
| Identité et autorisation | Connexion, confirmation de citoyenneté, première liaison, modifications de liaison prises en charge et accès aux emplois |
| Opérations du fonds | Transferts ordinaires, multi-signatures personnelles, fonds institutionnels, transferts cross-chain et transferts d'actifs externes au sein de cette chaîne |
| Échanger avec un portefeuille | Pour l'échange direct d'un paiement fixe ou d'un dépôt fixe, le compte destinataire doit être le même compte de signature |
| gouvernance publique | Propositions enregistrées, votes, législation, mises à niveau et clés de vérification, etc. |
| Autres autorisations | Décryptage de liquidation, confirmation des informations de recharge et autorisation de libération et de déploiement enregistrée |

Le transfert inter-chaînes déplace les actifs initialement émis et le bénéficiaire peut être différent ; l'échange dans le même portefeuille échange une devise détenue par la personne contre une autre, et le résultat est renvoyé sur le même compte de signature. Le portefeuille examine le contenu vérifié dans la demande et ne crée pas de tâches inter-chaînes pour les produits en réseau.

La signature verte **indique que la demande d'enregistrement a été entièrement analysée et que le compte et les autres vérifications hors ligne ont réussi. Le solde**, le pool de fonds, le prix du marché, le taux réel, l'enregistrement en chaîne, la finalité et l'arrivée doivent encore être vérifiés du côté du réseau. Lorsque les données sont insuffisantes, le hachage de création, le numéro d'actif et l'unité d'origine seront affichés, et la devise et la précision ne seront pas déduites sur la base du nombre.

<a id="build"></a>

## Développer, construire et livrer

L'interface utilise Flutter/Dart, et le noyau de signature est fourni par l'implémentation Rust et le câblage de protocole partagé de cet entrepôt `signing/`. Il est maintenu et publié indépendamment de l'application Internet.

La construction du code source nécessite le même niveau `citizenchain/`, qui est utilisé pour le langage de partage, le protocole de code QR, l'authentification de signature et les règles de chaîne complètes uniques. Pour les dépendances et les versions, consultez [pubspec.yaml](../../../../pubspec.yaml), [Signez l’instruction principale](../../../../signing/Cargo.toml) et [Déclaration de l’outil](../../../../scripts/config.mjs).

Les outils de déclaration actuels incluent Node.js `25.2.1`, Rust `1.97.1` et Flutter `3.47.2` ; Les versions mobiles natives nécessitent également le SDK/NDK Android correspondant, Xcode et CocoaPods. La version spécifique et les étapes de livraison officielles sont soumises au flux de travail [Flux de travail](../../../../.github/workflows/).

```sh
node scripts/build.mjs compile android
node scripts/build.mjs compile ios
```

Choisissez une plateforme à la fois. L'entrée native actuelle lit le répertoire d'outils natifs déclaré, vérifie la version officielle corrigée de CC58, assemble la spécification de chaîne complète et la bibliothèque de signatures Rust, et la construit dans un projet indépendant. Il génère `TATA_COMPILE` pour la signature, l'installation et la production, et nettoie le cycle actuel du site temporaire une fois terminé ; l'appelant doit terminer la production du produit avant la sortie du site. La compilation native iOS utilise des applications non signées et la distribution officielle utilise les flux de travail existants.

Lors de la création d'un produit, vous devez vérifier que le noyau de signature, les règles de chaîne, le protocole de code QR et l'interface du portefeuille sont fournis de la même manière. L'examen hors ligne, le retour et l'acceptation de l'équipement de la chaîne complète d'isolation du terminal, du portefeuille et du réseau sont effectués séparément.

<a id="source"></a>

## Navigation dans le code source

| chemin | Responsabilités |
|---|---|
| [`lib/`](../../../../lib/) | Page, interaction avec le compte, examen de l'analyse du code QR, protection des appareils et organisation des processus |
| [`signing/`](../../../../signing/) | Ce produit Signature Rust et noyau de dérivation de compte |
| [`android/`](../../../../android/)、[`ios/`](../../../../ios/) | Capacités de saisie et de périphérique de la plateforme mobile |
| [`test/`](../../../../test/) | Portefeuille, examen, protection de l'appareil et retour des contrats de build |
| [`scripts/`](../../../../scripts/) | Déclaration d'outils, vérification des dépendances fixes et assemblage technique indépendant |
| [`icons/`](../../../../icons/) | Cette icône de portefeuille et les instructions relatives à l'expérience produit |

## Documentation et licence

[Fonctionnalités détaillées et instructions d’évaluation](../../../../CitizenWallet.md) · [CitizenApp en réseau](https://github.com/crcfrcn/citizenapp) · [CitizenChain](https://github.com/crcfrcn/citizenchain) · [CitizenSDK](https://github.com/crcfrcn/citizensdk)

Le code propre indépendant adopte [MIT](../../../../LICENSE), et le code tiers et les dépendances conservent leurs licences respectives.

---

Cette traduction est une traduction automatique ; les commandes, chemins et noms d'interface restent les mêmes et la signification technique est soumise au texte original en chinois simplifié. [简体中文](../../../../README.md)
