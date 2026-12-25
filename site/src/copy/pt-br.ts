// The page in Brazilian Portuguese. The app itself speaks English and Ukrainian, so its own words stay English here.
import { en } from './en';
import type { Copy } from './types';

export const ptBr: Copy = {
  meta: {
    title: 'Vortex — App grátis e de código aberto para o notch do Mac',
    description:
      'Timer, histórico da área de transferência, prateleira de arquivos, tarefas e texto da tela (OCR) e chaves do Claude Code no notch do MacBook. Grátis e de código aberto.',
    imageAlt: `Uma galáxia de pontos brancos com dois olhos no centro, sob o notch de um MacBook; abaixo, lê-se “Vortex” e “${en.hero.tagline}”`,
  },
  skip: 'Pular para o conteúdo',
  menu: {
    ...en.menu,
    home: 'Início do Vortex',
    nav: [
      { ...en.menu.nav[0], label: 'Recursos' },
      { ...en.menu.nav[1], label: 'Privacidade' },
      { ...en.menu.nav[2], label: 'Código aberto' },
      { ...en.menu.nav[3], label: 'FAQ' },
    ],
    navLabel: 'Seções',
    download: 'Baixar',
    language: 'Idioma',
  },
  notch: {
    open: 'Abrir a demo do Vortex',
    close: 'Fechar a demo do Vortex',
    window: 'Demo do Vortex',
    hint: 'Aponte para o notch',
    hintTouch: 'Toque no notch',
  },
  hero: {
    ...en.hero,
    about: 'App grátis e de código\u00a0aberto para o notch do\u00a0Mac · macOS\u00a014+ · Apple\u00a0silicon',
    tagline: 'O notch do seu MacBook, trabalhando por você.',
    lead: 'Um timer, um histórico da área de transferência, uma prateleira para arquivos, tarefas e texto a partir da tela e chaves que o Claude Code usa sem vê-las. Adicione só o que você precisa e organize a Home do seu jeito. Tudo ao alcance do ponteiro.',
    download: 'Baixar para Mac',
    star: 'Dar estrela no GitHub',
    note: (version: string) => `Versão ${version} · Grátis · Licença GPLv3`,
    pause: 'Pausar a animação',
    play: 'Reproduzir a animação',
  },
  timer: {
    ...en.timer,
    title: (clock: string, paused: boolean) => `${clock}${paused ? ' · Pausado' : ''} · Vortex`,
    titleUp: 'Tempo esgotado · Vortex',
    left: (minutes: number) => (minutes === 1 ? 'Falta 1\u00a0minuto' : `Faltam ${minutes}\u00a0minutos`),
  },
  demo: { ...en.demo, note: 'Subir a build antes da daily' },
  chapter: {
    pause: 'Pausar a demonstração',
    play: 'Reproduzir a demonstração',
  },
  open: {
    title: 'Aponte para o notch.',
    titleQuiet: 'O Vortex se abre.',
    body: 'A janela surge do notch quando o ponteiro chega lá: o timer em cima, a área de transferência e seus arquivos logo abaixo. Afaste o ponteiro, e ela se recolhe.',
  },
  features: {
    title: 'Só o que você precisa.',
    titleQuiet: 'Mude quando quiser.',
    text: 'Você escolhe seus recursos na configuração e, depois, adiciona ou remove qualquer um. **O que você não adicionou não roda**, e o Vortex não pede nenhuma permissão para isso.',
    more: 'Veja como funciona',
    agents: {
      ...en.features.agents,
      title: 'Responda ao Claude Code direto do notch.',
      body: 'Quando o Claude faz uma pergunta ou precisa da sua permissão, um cartão sai do notch. Clique em uma resposta, e o Claude volta ao trabalho.',
    },
    ukraine: {
      label: 'Para a Ucrânia',
      title: 'Alertas aéreos e cortes de energia.',
      body: 'Veja onde há um alerta agora, se ele inclui o seu município e quando a energia será cortada e voltará, segundo a programação. O Vortex não substitui as sirenes nem o app oficial.',
    },
    timer: {
      ...en.features.timer,
      title: 'Um timer de foco no seu notch.',
      body: 'Ajuste os minutos, clique em “Start”, e a contagem regressiva fica no notch enquanto você trabalha. Quando o tempo acaba, o Vortex toca um som e faz o notch piscar até você apontar para ele.',
    },
    shelf: {
      ...en.features.shelf,
      title: 'Uma prateleira para arquivos.',
      body: 'Solte arquivos no notch e arraste-os depois: para um navegador, um chat ou uma página de upload. Aponte o Vortex para a sua pasta de builds, e cada novo .ipa, .apk ou .aab aparece sozinho na prateleira.',
    },
    clipboard: {
      ...en.features.clipboard,
      title: 'Histórico da área de transferência, ao alcance do ponteiro.',
      body: 'Textos, links, imagens e arquivos, por um mês ou pelo tempo que quiser. Clique em um item para copiá-lo de novo, ou busque, até pelas palavras de uma captura de tela. O que os gerenciadores de senhas marcam como secreto nunca vai para o disco.',
    },
    screentext: {
      ...en.features.screentext,
      title: 'Copie o texto que não dá para selecionar.',
      body: 'Um print no chat, um quadro de vídeo, um erro: clique em “Copy Text”, desenhe um retângulo em volta, e o texto já está na área de transferência. Um código QR dá o link ou o texto dele. A leitura é feita no próprio Mac, com o Apple Vision.',
    },
    tasks: {
      ...en.features.tasks,
      title: 'Transforme qualquer coisa na tela em uma tarefa.',
      body: 'Pressione o seu atalho, selecione o que importa e pressione Return. O Vortex salva a imagem com o app, o título da janela e o endereço da página, e a busca encontra a tarefa por qualquer palavra da imagem.',
    },
    keys: {
      ...en.features.keys,
      title: 'Chaves que o Claude Code pode usar, mas nunca vê.',
      body: 'URLs de banco de dados, tokens de API e senhas ficam nas Chaves do macOS. O Claude Code escreve {{name}} onde vai o valor; o Vortex executa o comando e tira o valor da saída. Na primeira vez que uma sessão usa uma chave, você a autoriza no notch.',
    },
    keyboard: {
      ...en.features.keyboard,
      title: 'Bloqueie o teclado para limpá-lo.',
      body: 'Um botão bloqueia as letras, o Esc, as teclas de função, o brilho e o som. O mouse e o trackpad continuam funcionando, então um clique traz o teclado de volta. Só o Touch ID e o Caps Lock continuam ativos: o macOS não permite que nenhum app os bloqueie.',
    },
    home: {
      ...en.features.home,
      title: 'Organize a Home do seu jeito.',
      body: 'A Home é uma grade de widgets, e cabe mais um ao lado do notch. Arraste um widget, e os outros abrem espaço. Escolha o tamanho dele, adicione o que você usa e remova o resto.',
    },
    films: {
      open: 'O ponteiro chega ao notch de um MacBook, e o Vortex se abre logo abaixo: um timer em cima, a área de transferência e a prateleira embaixo.',
      agents: 'A pergunta do Claude sai do notch em um cartão com três respostas, e um clique escolhe uma. Depois o Claude pede para executar um comando, e um clique em “Allow” autoriza.',
      ukraine: 'Um mapa da Ucrânia mostra os raions sob alerta aéreo; depois, uma programação mostra os cortes de energia hora a hora.',
      timer: 'O ponteiro inicia um timer de cinco minutos, o Vortex se fecha, e o tempo restante corre ao lado do notch.',
      shelf: 'Uma imagem é arrastada da mesa até o notch. O Vortex se abre na prateleira e, solta ali, a imagem vira uma miniatura.',
      clipboard: 'O histórico da área de transferência: texto, comandos e uma captura de tela. A busca por “build” encontra uma nota e as palavras da captura.',
      screentext: 'Com a tela congelada, um retângulo envolve um erro em uma captura, e o notch avisa que três linhas foram copiadas.',
      tasks: 'Um retângulo envolve uma mensagem em um chat, ela vira uma tarefa, e a busca por “ipad” a encontra.',
      keys: 'Um cartão sai do notch: “Use the key deploy-token?”, com o comando inteiro embaixo. O ponteiro clica em “Allow”, e o cartão some.',
      keyboard: 'Todas as teclas estão bloqueadas. As do desenho se acendem conforme as de verdade são limpas, e um clique reativa o teclado.',
      home: 'No editor da Home, a área de transferência e a prateleira trocam de lugar, e a prateleira diminui.',
    },
  },
  copyCommand: {
    copy: 'Copiar',
    copied: 'Copiado',
  },
  more: {
    title: 'Do jeito que você trabalha.',
    titleQuiet: 'Com ou sem notch, por atalho ou script.',
    items: [
      {
        ...en.more.items[0],
        title: 'Sem notch? Sem problema.',
        text: 'Em um Mac sem notch, ou em uma tela externa, o Vortex abre abaixo do ícone dele na barra de menus, e o timer aparece ao lado.',
      },
      {
        ...en.more.items[1],
        title: 'Atalhos à sua escolha.',
        text: 'Abra o Vortex, vá para qualquer aba ou inicie uma tarefa com os atalhos que você definir. Nenhum vem predefinido.',
      },
      {
        ...en.more.items[2],
        title: 'Nos seus scripts.',
        text: '`open -a Vortex <files>` coloca arquivos na prateleira sem abrir a janela.',
      },
      {
        ...en.more.items[3],
        title: 'Ferramentas que fazem uma coisa só.',
        text: 'Atrás do botão dos utilitários da Home: a limpeza do teclado, o Screen Text e o Stay Awake, que mantém o seu Mac acordado mesmo com a tampa fechada.',
      },
      {
        ...en.more.items[4],
        title: 'Claro e escuro.',
        text: 'O Vortex segue a aparência do seu Mac ou mantém a que você escolher.',
      },
      {
        ...en.more.items[5],
        title: 'Inglês e ucraniano.',
        text: 'O Vortex fala os dois: segue o idioma do seu Mac ou usa o que você escolher em Settings.',
      },
    ],
  },
  privacy: {
    title: 'Funciona sem internet.',
    titleQuiet: 'Seus dados ficam no seu Mac.',
    body: 'Os recursos principais não precisam de internet. Sem telemetria, sem busca de atualizações, sem contas. Um recurso que precisa de internet, como o Air Alerts, avisa antes de você adicioná-lo, e a página dele mostra onde se conecta.',
    facts: [
      { label: 'Seus dados', text: en.privacy.facts[0].text },
      { label: 'Seus segredos', text: 'suas chaves de início de sessão' },
      { label: 'Reconhecimento de texto', text: 'no seu Mac' },
      { label: 'Duas portas abertas', text: 'ambas só neste Mac: um servidor MCP para o Claude Code, com token, e um arquivo de socket para responder ao Claude Code pelo notch (Agents), que só a sua conta pode abrir' },
      { label: 'A regra', text: 'uma verificação na compilação falha se surgir código de rede fora dessas duas portas e de um único cliente' },
      { label: 'Claude Code', text: 'o Vortex executa o `claude` só para se conectar, conferir ou desfazer isso e listar seus chats abertos' },
      { label: 'Este site', text: 'sem cookies, sem analytics, sem requisições a terceiros' },
    ],
    figure: {
      ...en.privacy.figure,
      label: 'Sem telemetria, sem busca de atualizações, sem contas. O Claude Code acessa o Vortex em 127.0.0.1.',
      mac: 'Seu Mac',
      blocked: ['Telemetria', 'Atualizações', 'Contas'],
    },
  },
  openSource: {
    ...en.openSource,
    title: 'Grátis e de código aberto.',
    titleQuiet: 'GPLv3. Leia, compile e modifique. O que você compartilhar continua aberto.',
    body: (features: number) => `O Vortex é um app nativo para Mac em Swift 6 e SwiftUI, baseado em The Composable Architecture. Cada um dos ${features} recursos é um módulo com tudo o que é seu: a sua aba ou o seu botão entre os utilitários da Home, widgets, ajustes, tabelas e documentação. Apague a pasta de um recurso e as linhas que o listam, e o resto continua compilando.`,
    note: (readme: string) => `Você precisa do Xcode. [O README](${readme}) mostra como manter as permissões entre recompilações.`,
    code: 'Leia o código no GitHub',
    contribute: 'Como contribuir',
    figure: {
      ...en.openSource.figure,
      label: 'Os recursos do Vortex como módulos: um de cada vez é removido, e o resto continua compilando.',
    },
  },
  download: {
    ...en.download,
    title: 'Baixe o Vortex para Mac.',
    titleQuiet: 'Grátis. macOS\u00a014 ou posterior, com Apple\u00a0silicon.',
    button: (version: string) => `Baixar o Vortex ${version}`,
    meta: (version: string) => `Versão ${version} · um zip do GitHub Releases · Licença GPLv3`,
    firstTitle: 'Ao abrir pela primeira vez',
    steps: [
      'Descompacte o zip e abra o Vortex. O macOS vai recusar: o Vortex não é autenticado pela Apple, o que exige uma conta de desenvolvedor paga. Clique em OK, ou em Cancelar no macOS\u00a014.',
      'Abra Ajustes do Sistema › Privacidade e Segurança, role até Segurança e clique em Abrir Mesmo Assim ao lado da mensagem sobre o Vortex. No macOS\u00a014, em vez disso, você pode clicar no Vortex com a tecla Control pressionada e escolher Abrir.',
      'O Vortex se oferece para ir para Aplicativos e depois guia você pela configuração.',
    ],
    terminal: 'Ou instale pelo Terminal, sem esses passos:',
    permissionsTitle: 'Todas as permissões são opcionais',
    permissions: [
      { name: 'Notificações', use: 'o fim do timer, os alertas aéreos e os cortes de energia na Ucrânia' },
      { name: 'Acessibilidade, chamada de Controle do Dispositivo e Acesso a Dados no macOS\u00a027.0–\u206027.2', use: 'limpeza do teclado' },
      { name: 'Gravação de Tela', use: 'tarefas a partir da tela e o Screen Text' },
      { name: 'Automação, por navegador', use: 'o endereço da página de uma tarefa; o macOS pergunta na primeira vez' },
      { name: 'Colar de Outros Apps', use: 'histórico da área de transferência, só nas versões do macOS que pedem' },
    ],
    permissionsNote:
      'O Vortex guia você por elas na primeira vez que é aberto. Um recurso cuja permissão está desativada mostra um aviso amarelo: clique nele para ativar a permissão.',
    phone: {
      note: 'O Vortex funciona no Mac. Envie o link para você mesmo e baixe por lá.',
      share: 'Enviar para meu Mac',
      copied: 'Link copiado',
      shareTitle: 'Vortex — o notch do seu MacBook, trabalhando por você',
    },
  },
  faq: {
    title: 'Perguntas.',
    titleQuiet: 'Respostas diretas.',
    more: (issues: string) => `Outra dúvida? [Pergunte no GitHub](${issues}).`,
    items: (contributing: string, widgets: string) => [
      { q: 'O Vortex é grátis?', a: 'Sim. O Vortex é grátis e de código aberto, sob a licença GPLv3, sem assinatura e sem conta.' },
      {
        q: 'Funciona em um Mac sem notch, como o MacBook Neo?',
        a: 'Sim. Em um Mac sem notch, ou em uma tela externa, o Vortex abre abaixo do ícone dele na barra de menus, e o timer e outros indicadores aparecem ao lado do ícone.',
      },
      {
        q: 'Em quais Macs o Vortex funciona?',
        a: 'Macs com Apple silicon, do M1 em diante, com macOS\u00a014 Sonoma ou posterior. Macs com Intel não são compatíveis.',
      },
      {
        q: 'O Vortex coleta algum dado?',
        a: 'Não. Não há telemetria, busca de atualizações nem contas. Seus dados ficam em `~/Library/Application Support/Vortex` e seus segredos, nas suas chaves de início de sessão.',
      },
      {
        q: 'Posso desativar o que não uso?',
        a: 'Sim. Na configuração você escolhe seus recursos, com os recomendados já marcados, e depois pode adicionar ou remover qualquer um em Features, a peça de quebra-cabeça na barra lateral. Um recurso que você não adicionou não roda, e o Vortex não pede nenhuma permissão para ele. Um recurso removido guarda os dados até você apagá-los com “Erase Data…” na página dele.',
      },
      {
        q: 'Por que o macOS se recusa a abrir o Vortex?',
        a: 'O Vortex não é autenticado pela Apple, o que exige uma conta de desenvolvedor paga. Abra Ajustes do Sistema › Privacidade e Segurança e clique em Abrir Mesmo Assim ao lado da mensagem sobre o Vortex. No macOS\u00a014, você também pode clicar no Vortex em Aplicativos com a tecla Control pressionada e escolher Abrir.',
      },
      {
        q: 'Como o Claude Code usa uma chave sem vê-la?',
        a: 'Você dá um nome à chave no Vortex. O Claude Code escreve `{{name}}` onde vai o valor e envia o comando ao Vortex por meio de um servidor MCP local. O Vortex executa o comando no seu shell com o valor guardado nas Chaves do macOS e depois retira o valor da saída, então o Claude recebe o resultado, nunca a chave.',
      },
      {
        q: 'Devo guardar chaves de produção no Vortex?',
        a: 'A decisão é sua. O valor nunca chega ao Claude, e cada chave precisa do seu OK uma vez por sessão. Mas o Claude vê o que um comando retorna, um valor codificado de propósito não é detectado na saída e, enquanto um comando é executado, outros programas no seu Mac podem ver o valor.',
      },
      {
        q: 'Qual a diferença entre o Vortex e o NotchNook, o Boring Notch e outros apps estilo Dynamic Island?',
        a: 'O Vortex é pensado para o trabalho: respostas ao Claude Code direto do notch, chaves que o Claude usa sem ver, uma prateleira para builds e arquivos, tarefas e texto a partir da tela, um timer e histórico da área de transferência. Ele é de código aberto, sob a licença GPLv3. Não tem controles de música nem calendário. [Compare os três lado a lado](../notchnook-alternative/) (em inglês).',
      },
      {
        q: 'Como atualizar o Vortex?',
        a: 'Rode de novo o comando no Terminal, ou baixe a nova versão e abra: o Vortex toma o lugar da antiga em Aplicativos. Todas as versões são assinadas com o mesmo certificado, então suas permissões continuam; só os itens de chaves do Vortex pedem acesso de novo, uma vez cada. Check for Updates, em Settings › General, abre a versão mais recente.',
      },
      {
        q: 'Posso adicionar meu próprio recurso ou um widget para a Home?',
        a: `Sim. Copie \`Features/_Template\`, ou \`Features/_UtilityTemplate\` para um utilitário, renomeie a cópia e inclua o novo recurso no pacote e no registro de recursos. Um recurso pode trazer até dois widgets para a Home. O [CONTRIBUTING.md](${contributing}) explica o passo a passo, e o [guia de widgets](${widgets}) detalha cada etapa de um widget.`,
      },
    ],
  },
  footer: {
    ...en.footer,
    tagline: 'Vortex — o notch do seu MacBook, trabalhando por você.',
    nav: 'Projeto',
    releases: 'Versões',
    contributing: 'Contribuir',
    license: 'Licença GPLv3',
    tracking: 'Este site também não rastreia você. Sem cookies, sem analytics.',
    languages: 'Idiomas',
  },
  guides: {
    title: 'Guias',
    read: 'Leia o guia:',
    inEnglish: '(em inglês)',
    inUkrainian: '(em ucraniano)',
    breadcrumb: 'Trilha de navegação',
    contents: 'Nesta página',
    updated: (date: string) => `Atualizado em ${date}`,
    questions: 'Perguntas',
    film: 'Ver em ação',
  },
};
