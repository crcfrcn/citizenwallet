<!-- readme-language-menu:start -->
<div align="right">
<details>
<summary><img src="../../language.svg" width="18" height="18" alt="Idioma"> <strong>Português</strong></summary>

<p>
<a href="../../../../README.md" lang="zh-CN" hreflang="zh-CN">简体中文</a><br>
<a href="../zh-TW/README.md" lang="zh-TW" hreflang="zh-TW">繁體中文</a><br>
<a href="../en/README.md" lang="en" hreflang="en">English</a><br>
<a href="../es/README.md" lang="es" hreflang="es">Español</a><br>
<a href="../fr/README.md" lang="fr" hreflang="fr">Français</a><br>
<a href="../de/README.md" lang="de" hreflang="de">Deutsch</a><br>
<a href="../it/README.md" lang="it" hreflang="it">Italiano</a><br>
<a href="../pt/README.md" lang="pt" hreflang="pt">Português ✓</a><br>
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

<p align="center"><img src="../../../../icons/citizen-logo.png" width="96" alt="Logotipo CitizenWallet"></p>

# Carteira Citizen · CitizenWallet

**É sua própria carteira e você mesmo toma a decisão. Leia claramente o que deseja assinar primeiro e depois confirme pessoalmente.**

CitizenWallet é um produto de gerenciamento de contas offline e assinatura de código QR para iOS e Android. Ele salva contas em dispositivos independentes, analisa solicitações de CitizenApp, nós ou outros produtos suportados e retorna resultados assinados respondendo a códigos QR.

[Comece](#start) · [Escaneie o código QR para assinar](#signing) · [Revise o limite](#review) · [Desenvolvimento e construção](#build) · Navegação de código fonte [Navegação do código-fonte](#source)

![Ilustração da experiência do produto para gerenciamento, revisão e confirmação offline de carteiras](../../../../icons/story.gif)

## Divisão do trabalho por produto

Solicitação de geração de produto conectado ![Produtos conectados em rede geram solicitações, CitizenWallet offline revisam assinaturas, e produtos conectados continuam enviando e consultando](overview.svg)

| Produtos | Coisas responsáveis |
|---|---|
| CitizenApp, nó ou bancada | Inicie negócios, prepare solicitações revisáveis, transmita transações e leia os resultados na cadeia |
| CitizenWallet | Criar e restaurar contas, revisar offline, autorizar assinatura, apresentar código de resposta |
| Tempo de execução CitizenChain | Verifique assinaturas, qualificações comerciais e regras on-chain para determinar os resultados reais da execução |

O dispositivo de carteira não precisa estar conectado à Internet. A autorização de assinatura é para solicitações específicas, e a conclusão da assinatura e a eficácia da transação final são confirmadas separadamente.

<a id="start"></a>

## Comece

### Obtenha software

Verifique os dados de entrega e verificação da plataforma correspondente na página oficial de lançamento do [Página oficial de lançamento](https://github.com/crcfrcn/citizenwallet/releases), ou utilize os canais de loja que foram abertos no site oficial. O APK do Android é usado para instalação, o AAB é usado para distribuição na loja; O iOS é instalado por meio da loja aplicável ou do canal de teste autorizado, e o IPA exige qualificações correspondentes de assinatura e distribuição.

### Prepare sua própria conta

1. Crie uma nova carteira ou importe-a com sua própria frase mnemônica e as informações de recuperação necessárias.
2. Siga as instruções para concluir a confirmação do backup e mantenha a frase mnemônica e os dados de recuperação correspondentes.
3. Gerenciar contas de derivativos na mesma carteira, visualizar tipo e endereço de conta; o nome da carteira e o nome da conta podem ter até 10 caracteres.
4. Apresente o código QR da conta ou endereço público ao produto conectado. A chave privada e a frase mnemônica permanecem em seu próprio dispositivo de assinatura e backup.

Diferentes métodos de assinatura derivam contas de acordo com suas próprias regras; as regras de estágio usadas nas transações nativas são determinadas pela cadeia de destino. Atualizações de software ou mudanças de estágio não converterão contas nem migrarão saldos automaticamente.

<a id="signing"></a>

## Conclua uma digitalização e assine

![O processo de preparar contas, proteger backups, escanear solicitações, revisar itens e apresentar códigos de resposta](workflow.svg)

1. Selecione a conta comercial e de assinatura no produto online e gere um código de solicitação de assinatura.
2. Use CitizenWallet para digitalizar a solicitação para verificar a conta corrente e o significado real do negócio.
3. Verifique os campos relevantes como beneficiário, valor, identidade da cadeia, instituição, CID ou objeto de governança.
4. Confirmar a assinatura através da autorização do dispositivo e apresentar o código QR de resposta da assinatura; solicitações não aprovadas podem ser canceladas.
5. O produto em rede verifica o código de resposta e continua a enviar, e o resultado final da execução é visualizado no produto original.

Solicitações expiradas, irreconhecíveis, conflitos de análise, inconsistências de conta, hash de criação inválido ou cauda de assinatura e versões de transação não suportadas serão rejeitadas. Os dados sensíveis somente serão exibidos quando as condições de proteção do dispositivo forem atendidas; capturas de tela, gravações de tela ou falhas de proteção afetarão o processo de exibição e autorização correspondente.

<a id="review"></a>

## Quais negócios podem ser revisados?

| Categoria | Já conectado à cena |
|---|---|
| Identidade e Autorização | Login, confirmação de cidadania, primeira vinculação, alterações de vinculação suportadas e acesso a empregos |
| Operações de fundos | Transferências ordinárias, assinaturas múltiplas pessoais, fundos institucionais, transferências entre cadeias e transferências de ativos externos dentro desta cadeia |
| Trocar com carteira | Para troca direta de pagamento fixo ou depósito fixo, a conta receptora deve ser a mesma conta de assinatura |
| governança pública | Propostas registradas, votações, legislação, atualizações e chaves de verificação, etc. |
| Outras autorizações | Descriptografia de liquidação, confirmação de informações de recarga e liberação registrada e autorização de implantação |

A transferência entre cadeias movimenta os ativos emitidos originais e o beneficiário pode ser diferente; a troca na mesma carteira troca uma moeda em poder da pessoa por outra, e a saída é devolvida para a mesma conta de assinatura. A carteira analisa o conteúdo verificado na solicitação e não cria tarefas entre cadeias para produtos em rede.

**com sinal verde indica que a solicitação de registro foi totalmente analisada e que a conta e outras verificações off-line foram aprovadas. O saldo**, pool de fundos, preço de mercado, taxa real, registro na rede, finalidade e chegada ainda precisam ser verificados pelo lado da rede. Quando os dados forem insuficientes, o hash de criação, o número do ativo e a unidade original serão exibidos, e a moeda e a precisão não serão inferidas com base no número.

<a id="build"></a>

## Desenvolver, construir e entregar

A interface usa Flutter/Dart, e o núcleo de assinatura é fornecido pela implementação Rust e fiação de protocolo compartilhado deste armazém `signing/`. É mantido e publicado independentemente do aplicativo de Internet.

A construção do código-fonte requer o mesmo nível `citizenchain/`, que é usado para compartilhamento de linguagem, protocolo de código QR, autenticação de assinatura e regras de cadeia completas exclusivas. Para dependências e versões, consulte [pubspec.yaml](../../../../pubspec.yaml), instrução principal de assinatura [Assine a declaração principal](../../../../signing/Cargo.toml) e instrução de ferramenta [Declaração da ferramenta](../../../../scripts/config.mjs).

As ferramentas de declaração atuais incluem Node.js `25.2.1`, Rust `1.97.1` e Flutter `3.47.2`; compilações nativas móveis também exigem o Android SDK/NDK, Xcode e CocoaPods correspondentes. A versão específica e as etapas oficiais de entrega estão sujeitas ao fluxo de trabalho [Fluxo de trabalho](../../../../.github/workflows/).

```sh
node scripts/build.mjs compile android
node scripts/build.mjs compile ios
```

Escolha uma plataforma de cada vez. A entrada nativa atual lê o diretório de ferramentas nativas declaradas, verifica a versão oficial CC58 corrigida, monta a especificação completa da cadeia e a biblioteca de assinaturas Rust e as constrói em um projeto independente. Ele gera `TATA_COMPILE` para assinatura, instalação e produção e limpa a rodada atual do local temporário após a conclusão; o chamador precisa concluir a produção do produto antes que o site seja lançado. A compilação nativa do iOS usa aplicativos não assinados e a distribuição oficial usa fluxos de trabalho existentes.

Ao construir um produto, você deve verificar se o núcleo da assinatura, as regras da cadeia, o protocolo do código QR e a interface da carteira são entregues da mesma maneira. A revisão e devolução off-line e a aceitação do equipamento de toda a cadeia de isolamento de terminal-carteira da rede são realizadas separadamente.

<a id="source"></a>

## Navegação do código-fonte

| caminho | Responsabilidades |
|---|---|
| [`lib/`](../../../../lib/) | Página, interação com conta, revisão de leitura de código QR, proteção de dispositivos e organização de processos |
| [`signing/`](../../../../signing/) | Este produto Rust assinatura e núcleo de derivação de conta |
| [`android/`](../../../../android/)、[`ios/`](../../../../ios/) | Capacidades de entrada e dispositivo da plataforma móvel |
| [`test/`](../../../../test/) | Carteira, revisão, proteção de dispositivos e retorno de contratos de construção |
| [`scripts/`](../../../../scripts/) | Declaração de ferramentas, verificação de dependência fixa e montagem de engenharia independente |
| [`icons/`](../../../../icons/) | Este ícone de carteira e instruções de experiência do produto |

## Documentação e Licença

[Recursos detalhados e instruções de revisão](../../../../CitizenWallet.md) · [CitizenApp em rede](https://github.com/crcfrcn/citizenapp) · [CitizenChain](https://github.com/crcfrcn/citizenchain) · [CitizenSDK](https://github.com/crcfrcn/citizensdk)

O código próprio independente adota [MIT](../../../../LICENSE), e o código e as dependências de terceiros mantêm suas respectivas licenças.

---

Esta tradução é uma tradução automática; os comandos, caminhos e nomes de interface permanecem os mesmos e o significado técnico está sujeito ao texto original em chinês simplificado. [简体中文](../../../../README.md)
