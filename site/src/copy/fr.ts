// The page in French. The app itself speaks English and Ukrainian, so its own words stay English here.
import { en } from './en';
import type { Copy } from './types';

export const fr: Copy = {
  meta: {
    title: 'Vortex — app gratuite et open source pour l’encoche du Mac',
    description:
      'Minuteur, historique du presse-papiers, étagère à fichiers, tâches et texte de l’écran (OCR), clés pour Claude Code dans l’encoche (notch). Gratuit et open source.',
    imageAlt: `Sous l’encoche d’un MacBook, une galaxie de points blancs avec deux yeux en son centre, puis les mots «\u00a0Vortex\u00a0» et «\u00a0${en.hero.tagline}\u00a0»`,
  },
  skip: 'Aller au contenu',
  menu: {
    home: 'Accueil de Vortex',
    nav: [
      { ...en.menu.nav[0], label: 'Fonctions' },
      { ...en.menu.nav[1], label: 'Vie privée' },
      { ...en.menu.nav[2], label: 'Open source' },
      { ...en.menu.nav[3], label: 'FAQ' },
    ],
    navLabel: 'Sections',
    open: 'Menu',
    github: en.menu.github,
    download: 'Télécharger',
    language: 'Langue',
  },
  notch: {
    open: 'Ouvrir la démo de Vortex',
    close: 'Fermer la démo de Vortex',
    window: 'Démo de Vortex',
    hint: 'Survolez l’encoche',
    hintTouch: 'Touchez l’encoche',
  },
  hero: {
    about: 'App gratuite et open\u00a0source pour l’encoche du\u00a0Mac · macOS\u00a014+ · Apple\u00a0silicon',
    wordmark: en.hero.wordmark,
    tagline: 'L’encoche de votre MacBook se met au travail.',
    lead: 'Un minuteur, l’historique du presse-papiers, une étagère pour vos fichiers, des tâches et du texte tirés de l’écran, et des clés que Claude Code peut utiliser sans les voir. N’ajoutez que ce qui vous sert et disposez Home à votre façon. Un survol suffit.',
    download: 'Télécharger pour Mac',
    star: 'Mettre une étoile sur GitHub',
    note: (version: string) => `Version ${version} · Gratuit · Licence GPLv3`,
    pause: 'Mettre l’animation en pause',
    play: 'Lancer l’animation',
  },
  timer: {
    ...en.timer,
    title: (clock: string, paused: boolean) => `${clock}${paused ? ' · En pause' : ''} · Vortex`,
    titleUp: 'Temps écoulé · Vortex',
    left: (minutes: number) => (minutes < 2 ? `Il reste ${minutes} minute` : `Il reste ${minutes} minutes`),
  },
  demo: { ...en.demo, note: 'Livrer le build avant le stand-up' },
  chapter: {
    pause: 'Mettre la démo en pause',
    play: 'Lancer la démo',
  },
  open: {
    title: 'Survolez l’encoche.',
    titleQuiet: 'Vortex s’ouvre.',
    body: 'La fenêtre se déploie hors de l’encoche dès que votre pointeur l’atteint\u00a0: le minuteur en haut, le presse-papiers et vos fichiers dessous. Passez à autre chose, et elle s’y replie.',
  },
  features: {
    title: 'Seulement ce qu’il vous faut.',
    titleQuiet: 'Modifiable à tout moment.',
    text: 'Vous choisissez vos fonctionnalités lors de la configuration, puis vous pouvez en ajouter ou en retirer. **Une fonctionnalité non ajoutée ne tourne pas**, et Vortex ne demande aucune autorisation pour elle.',
    more: 'Voir comment ça marche',
    agents: {
      ...en.features.agents,
      title: 'Répondez à Claude Code depuis l’encoche.',
      body: 'Quand Claude pose une question ou a besoin de votre autorisation, une carte sort de l’encoche. Cliquez sur une réponse, et Claude se remet au travail.',
    },
    ukraine: {
      label: 'Pour l’Ukraine',
      title: 'Alertes aériennes et coupures de courant.',
      body: 'Voyez où une alerte est en cours, si votre commune est concernée, et quand le courant sera coupé puis rétabli, selon le planning. Vortex ne remplace ni les sirènes ni l’app officielle.',
    },
    timer: {
      ...en.features.timer,
      title: 'Un minuteur de concentration dans l’encoche.',
      body: 'Tournez la molette, appuyez sur «\u00a0Start\u00a0», et le compte à rebours reste dans l’encoche pendant que vous travaillez. Une fois le temps écoulé, Vortex joue un son et fait clignoter l’encoche jusqu’à ce que vous la survoliez.',
    },
    shelf: {
      ...en.features.shelf,
      title: 'Une étagère pour vos fichiers.',
      body: 'Déposez des fichiers sur l’encoche, puis faites-les glisser plus tard dans un navigateur, une messagerie ou un outil d’envoi. Indiquez à Vortex votre dossier de build, et chaque nouveau .ipa, .apk ou .aab arrive tout seul sur l’étagère.',
    },
    clipboard: {
      ...en.features.clipboard,
      title: 'L’historique du presse-papiers, en un survol.',
      body: 'Textes, liens, images et fichiers, gardés un mois ou aussi longtemps que vous voulez. Un clic copie à nouveau un élément, et la recherche trouve même les mots des captures d’écran. Ce que les gestionnaires de mots de passe marquent comme secret n’est jamais écrit sur le disque.',
    },
    screentext: {
      ...en.features.screentext,
      title: 'Copiez le texte impossible à sélectionner.',
      body: 'Une capture d’écran dans une discussion, une image de vidéo, une erreur\u00a0: appuyez sur «\u00a0Copy Text\u00a0», cadrez, et le texte est dans le presse-papiers. Un code QR donne son lien ou son texte. La lecture se fait sur votre Mac, avec Apple Vision.',
    },
    tasks: {
      ...en.features.tasks,
      title: 'Transformez tout ce qui est à l’écran en tâche.',
      body: 'Appuyez sur votre raccourci, cadrez l’essentiel, puis appuyez sur Retour. Vortex enregistre l’image avec l’app, le titre de la fenêtre et l’adresse de la page, et la recherche retrouve la tâche grâce à n’importe quel mot de l’image.',
    },
    keys: {
      ...en.features.keys,
      title: 'Des clés que Claude Code peut utiliser sans jamais les voir.',
      body: 'URL de bases de données, jetons d’API et mots de passe restent dans votre trousseau. Claude Code écrit {{name}} à la place de la valeur\u202f; Vortex exécute la commande et retire la valeur de la sortie. La première fois qu’une session utilise une clé, vous l’autorisez depuis l’encoche.',
    },
    keyboard: {
      ...en.features.keyboard,
      title: 'Verrouillez le clavier pour le nettoyer.',
      body: 'Un bouton verrouille les lettres, Esc, les touches de fonction, la luminosité et le son. La souris et le trackpad continuent de fonctionner\u00a0: un clic suffit pour réactiver le clavier. Seuls Touch ID et Caps Lock restent actifs\u00a0: macOS ne permet à aucune app de les verrouiller.',
    },
    home: {
      ...en.features.home,
      title: 'Disposez Home à votre façon.',
      body: 'Home est une grille de widgets, avec une place de plus à côté de l’encoche. Faites glisser un widget, et les autres lui font de la place. Choisissez sa taille, ajoutez ce qui vous sert, retirez le reste.',
    },
    films: {
      open: 'Le pointeur atteint l’encoche d’un MacBook, et Vortex s’ouvre dessous\u00a0: un minuteur en haut, puis le presse-papiers et l’étagère.',
      agents: 'La question de Claude sort de l’encoche sur une carte avec trois réponses, et un clic en choisit une. Puis Claude demande à exécuter une commande, et un clic sur «\u00a0Allow\u00a0» l’autorise.',
      ukraine: 'Une carte de l’Ukraine montre les raïons en alerte aérienne, puis un planning montre les coupures de courant heure par heure.',
      timer: 'Le pointeur lance un minuteur de cinq minutes, Vortex se referme, et le temps restant défile à côté de l’encoche.',
      shelf: 'Une image est glissée du bureau jusqu’à l’encoche. Vortex s’ouvre sur l’étagère, et l’image qu’on y dépose devient une vignette.',
      clipboard: 'L’historique du presse-papiers\u00a0: du texte, des commandes et une capture d’écran. La recherche «\u00a0build\u00a0» trouve une note et les mots de la capture.',
      screentext: 'Sur l’écran figé, un cadre entoure une erreur dans une capture d’écran, et l’encoche annonce trois lignes copiées.',
      tasks: 'Un cadre entoure un message dans une discussion, il devient une tâche, et la recherche «\u00a0ipad\u00a0» la retrouve.',
      keys: 'Une carte sort de l’encoche\u00a0: «\u00a0Use the key deploy-token?\u00a0», avec toute la commande en dessous. Le pointeur clique sur «\u00a0Allow\u00a0», et la carte disparaît.',
      keyboard: 'Toutes les touches sont verrouillées. Celles du dessin s’éclairent à mesure qu’on essuie les vraies, et un clic réactive le clavier.',
      home: 'Dans l’éditeur de Home, le presse-papiers et l’étagère échangent leurs places, et l’étagère rétrécit.',
    },
  },
  copyCommand: {
    copy: 'Copier',
    copied: 'Copié',
  },
  more: {
    title: 'S’adapte à votre façon de travailler.',
    titleQuiet: 'Avec ou sans encoche, par raccourci ou par script.',
    items: [
      {
        icon: 'menubar',
        title: 'Pas d’encoche\u202f? Aucun souci.',
        text: 'Sur un Mac sans encoche, ou sur un écran externe, Vortex s’ouvre sous son icône de la barre des menus, et le minuteur s’affiche à côté.',
      },
      {
        icon: 'command',
        title: 'Vos propres raccourcis.',
        text: 'Ouvrez Vortex, passez à n’importe quel onglet ou créez une tâche avec les raccourcis que vous définissez. Aucun n’est attribué par défaut.',
      },
      {
        icon: 'terminal',
        title: 'Depuis vos scripts.',
        text: '`open -a Vortex <files>` place des fichiers sur l’étagère sans ouvrir la fenêtre.',
      },
      {
        icon: 'utilities',
        title: 'Des outils pour une seule chose.',
        text: 'Derrière le bouton des utilitaires de Home\u00a0: le nettoyage du clavier, Screen Text et Stay Awake, qui garde votre Mac éveillé même capot fermé.',
      },
      { icon: 'appearance', title: 'Clair et sombre.', text: 'Vortex suit l’apparence de votre Mac, ou garde celle que vous choisissez.' },
      {
        icon: 'globe',
        title: 'Anglais et ukrainien.',
        text: 'Vortex parle les deux\u00a0: la langue de votre Mac, ou celle que vous choisissez dans «\u00a0Settings\u00a0».',
      },
    ],
  },
  privacy: {
    title: 'Fonctionne sans Internet.',
    titleQuiet: 'Vos données restent sur votre Mac.',
    body: 'Les fonctions essentielles se passent d’Internet. Ni statistiques d’utilisation, ni vérification des mises à jour, ni compte. Une fonctionnalité qui a besoin d’Internet, comme Air Alerts, le signale avant que vous l’ajoutiez, et sa page indique où elle se connecte.',
    facts: [
      { label: 'Vos données', text: en.privacy.facts[0].text },
      { label: 'Vos secrets', text: 'votre trousseau de session' },
      { label: 'Texte reconnu', text: 'sur votre Mac' },
      { label: 'Deux à l’écoute', text: 'uniquement sur ce Mac\u00a0: un serveur MCP pour Claude Code, avec jeton, et un fichier socket pour répondre à Claude Code depuis l’encoche (Agents), que seul votre compte peut ouvrir' },
      { label: 'La règle', text: 'la compilation échoue si du code réseau apparaît ailleurs que dans ces deux-là et dans un seul client' },
      { label: 'Claude Code', text: 'Vortex n’exécute `claude` que pour se connecter, le vérifier ou l’annuler, et pour lister vos discussions ouvertes' },
      { label: 'Ce site', text: 'aucun cookie, aucune mesure d’audience, aucune requête vers des tiers' },
    ],
    figure: {
      ...en.privacy.figure,
      label: 'Ni statistiques, ni vérification des mises à jour, ni compte. Claude Code joint Vortex sur 127.0.0.1.',
      mac: 'Votre Mac',
      internet: 'Internet',
      blocked: ['Statistiques', 'Mises à jour', 'Comptes'],
    },
  },
  openSource: {
    title: 'Gratuit et open source.',
    titleQuiet: 'GPLv3. Lisez le code, compilez-le, modifiez-le. Ce que vous partagez reste ouvert.',
    body: (features: number) => `Vortex est une app Mac native en Swift\u00a06 et SwiftUI, bâtie sur The Composable Architecture. Chacune de ses ${features} fonctionnalités est un module qui apporte tout ce qui lui est propre\u00a0: son onglet ou son bouton parmi les utilitaires de Home, ses widgets, ses réglages, ses tables et sa documentation. Supprimez le dossier d’une fonctionnalité et les lignes qui la déclarent\u00a0: le reste compile toujours.`,
    commands: en.openSource.commands,
    note: (readme: string) =>
      `Il vous faut Xcode. [Le README](${readme}) explique comment conserver les autorisations d’une compilation à l’autre.`,
    code: 'Lire le code sur GitHub',
    contribute: 'Comment contribuer',
    figure: {
      ...en.openSource.figure,
      label: 'Les fonctionnalités de Vortex sous forme de modules\u00a0: on en retire une à la fois, et le reste compile toujours.',
    },
  },
  download: {
    title: 'Téléchargez Vortex pour Mac.',
    titleQuiet: 'Gratuit. macOS\u00a014 ou version ultérieure, sur Apple\u00a0silicon.',
    button: (version: string) => `Télécharger Vortex ${version}`,
    meta: (version: string) => `Version ${version} · archive zip sur GitHub Releases · licence GPLv3`,
    firstTitle: 'Première ouverture',
    steps: [
      'Décompressez l’archive et ouvrez Vortex. macOS refuse de l’ouvrir\u00a0: Vortex n’est pas authentifié par Apple, ce qui exige un compte développeur payant. Cliquez sur «\u00a0Terminé\u00a0», ou sur «\u00a0Annuler\u00a0» sous macOS\u00a014.',
      'Ouvrez Réglages Système › Confidentialité et sécurité, faites défiler jusqu’à Sécurité et cliquez sur «\u00a0Ouvrir quand même\u00a0» à côté du message concernant Vortex. Sous macOS\u00a014, vous pouvez plutôt cliquer sur Vortex en maintenant la touche Contrôle enfoncée, puis choisir «\u00a0Ouvrir\u00a0».',
      'Vortex propose de se placer lui-même dans le dossier Applications, puis vous guide dans sa configuration.',
    ],
    terminal: 'Ou installez-le dans Terminal, sans ces étapes\u00a0:',
    install: en.download.install,
    permissionsTitle: 'Chaque autorisation est facultative',
    permissions: [
      { name: 'Notifications', use: 'la fin du minuteur, les alertes aériennes et les coupures de courant en Ukraine' },
      { name: 'Accessibilité, appelée Contrôle de l’appareil et accès aux données sous macOS\u00a027.0–\u206027.2', use: 'le nettoyage du clavier' },
      { name: 'Enregistrement de l’écran', use: 'les tâches tirées de l’écran, et Screen Text' },
      { name: 'Automatisation, par navigateur', use: 'l’adresse de la page d’une tâche\u202f; macOS demande votre accord la première fois' },
      { name: 'Coller depuis d’autres apps', use: 'l’historique du presse-papiers, uniquement sur les versions de macOS qui le demandent' },
    ],
    permissionsNote:
      'Vortex vous les présente au premier lancement. Une fonctionnalité dont l’autorisation est désactivée affiche un avertissement jaune\u00a0: cliquez dessus pour l’activer.',
    phone: {
      note: 'Vortex fonctionne sur Mac. Envoyez-vous le lien et téléchargez Vortex depuis votre Mac.',
      share: 'Envoyer à mon Mac',
      copied: 'Lien copié',
      shareTitle: 'Vortex — l’encoche de votre MacBook se met au travail',
    },
  },
  faq: {
    title: 'Questions.',
    titleQuiet: 'Des réponses directes.',
    more: (issues: string) => `Autre chose\u202f? [Demandez sur GitHub](${issues}).`,
    items: (contributing: string, widgets: string) => [
      { q: 'Vortex est-il gratuit\u202f?', a: 'Oui. Vortex est gratuit et open source, sous licence GPLv3, sans abonnement ni compte.' },
      {
        q: 'Vortex fonctionne-t-il sur un Mac sans encoche, comme le MacBook Neo\u202f?',
        a: 'Oui. Sur un Mac sans encoche, ou sur un écran externe, Vortex s’ouvre sous son icône de la barre des menus, et le minuteur et les autres indicateurs s’affichent à côté de l’icône.',
      },
      {
        q: 'Sur quels Mac Vortex fonctionne-t-il\u202f?',
        a: 'Sur les Mac avec Apple silicon, à partir de la puce M1, sous macOS\u00a014 Sonoma ou version ultérieure. Les Mac Intel ne sont pas pris en charge.',
      },
      {
        q: 'Vortex collecte-t-il des données\u202f?',
        a: 'Non. Il n’y a ni statistiques d’utilisation, ni vérification des mises à jour, ni compte. Vos données restent dans `~/Library/Application Support/Vortex`, et vos secrets dans votre trousseau de session.',
      },
      {
        q: 'Puis-je désactiver ce dont je n’ai pas besoin\u202f?',
        a: 'Oui. Pendant la configuration, vous choisissez vos fonctionnalités, les recommandées déjà cochées, et vous pouvez en ajouter ou en retirer plus tard dans «\u00a0Features\u00a0», la pièce de puzzle de la barre latérale. Une fonctionnalité que vous n’avez pas ajoutée ne tourne pas, et Vortex ne demande aucune autorisation pour elle. Une fonctionnalité retirée garde ses données jusqu’à ce que vous les effaciez avec «\u00a0Erase Data…\u00a0» sur sa page.',
      },
      {
        q: 'Pourquoi macOS refuse-t-il d’ouvrir Vortex\u202f?',
        a: 'Vortex n’est pas authentifié par Apple, ce qui exige un compte développeur payant. Ouvrez Réglages Système › Confidentialité et sécurité et cliquez sur «\u00a0Ouvrir quand même\u00a0» à côté du message concernant Vortex. Sous macOS\u00a014, vous pouvez aussi cliquer sur Vortex dans Applications en maintenant la touche Contrôle enfoncée, puis choisir «\u00a0Ouvrir\u00a0».',
      },
      {
        q: 'Comment Claude Code peut-il utiliser une clé sans la voir\u202f?',
        a: 'Vous donnez un nom à la clé dans Vortex. Claude Code écrit `{{name}}` à la place de la valeur et envoie la commande à Vortex via un serveur MCP local. Vortex l’exécute dans votre shell avec la valeur tirée de votre trousseau, puis retire cette valeur de la sortie\u00a0: Claude obtient le résultat, jamais la clé.',
      },
      {
        q: 'Faut-il garder des clés de production dans Vortex\u202f?',
        a: 'C’est à vous de voir. La valeur n’atteint jamais Claude, et chaque clé demande votre accord une fois par session. Mais Claude voit ce que renvoie une commande, une valeur encodée volontairement n’est pas repérée dans la sortie et, pendant qu’une commande s’exécute, les autres programmes de votre Mac peuvent voir la valeur.',
      },
      {
        q: 'En quoi Vortex diffère-t-il de NotchNook, de Boring Notch et des autres apps façon Dynamic Island\u202f?',
        a: 'Vortex est pensé pour le travail\u00a0: des réponses à Claude Code depuis l’encoche, des clés que Claude utilise sans les voir, une étagère pour les builds et les fichiers, des tâches et du texte tirés de l’écran, un minuteur et l’historique du presse-papiers. Il est open source sous licence GPLv3. Il n’a ni commandes de musique ni calendrier. [Comparez les trois côte à côte](../notchnook-alternative/) (en anglais).',
      },
      {
        q: 'Comment mettre à jour Vortex\u202f?',
        a: 'Relancez la commande dans Terminal, ou téléchargez la nouvelle version et ouvrez-la\u00a0: Vortex prend la place de l’ancienne dans Applications. Toutes les versions sont signées avec le même certificat, vos autorisations restent donc en place\u202f; seul le trousseau redemande, une fois par clé. «\u00a0Check for Updates\u00a0», dans «\u00a0Settings\u00a0» › «\u00a0General\u00a0», ouvre la dernière version.',
      },
      {
        q: 'Puis-je ajouter ma propre fonctionnalité, ou un widget pour Home\u202f?',
        a: `Oui. Copiez \`Features/_Template\`, ou \`Features/_UtilityTemplate\` pour un utilitaire, renommez-le et déclarez-le dans le package et dans le registre. Une fonctionnalité peut apporter jusqu’à deux widgets pour Home. [CONTRIBUTING.md](${contributing}) vous guide pas à pas, et son [guide des widgets](${widgets}) détaille chaque étape d’un widget.`,
      },
    ],
  },
  footer: {
    tagline: 'Vortex — l’encoche de votre MacBook se met au travail.',
    nav: 'Projet',
    github: en.footer.github,
    releases: 'Versions',
    contributing: 'Contribuer',
    license: 'Licence GPLv3',
    copyright: en.footer.copyright,
    tracking: 'Ce site ne vous piste pas non plus. Ni cookies, ni mesure d’audience.',
    languages: 'Langues',
  },
  guides: {
    title: 'Guides',
    read: 'Lire le guide\u00a0:',
    inEnglish: '(en anglais)',
    inUkrainian: '(en ukrainien)',
    breadcrumb: 'Fil d’Ariane',
    contents: 'Sur cette page',
    updated: (date: string) => `Mis à jour le ${date}`,
    questions: 'Questions',
    film: 'Voir en action',
  },
};
